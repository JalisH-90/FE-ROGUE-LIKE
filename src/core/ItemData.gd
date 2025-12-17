class_name ItemData
extends Resource
## ItemData.gd - Ressource pour les objets consommables
##
## Définit les propriétés des objets utilisables en combat :
## - Potions de soin
## - Antidotes
## - Clés
## - Objets de boost temporaire

# =============================================================================
# ÉNUMÉRATIONS
# =============================================================================
## Types d'effets des objets
enum EffectType {
	HEAL_HP,        # Soigne les HP
	HEAL_PERCENT,   # Soigne un % des HP max
	FULL_HEAL,      # Soigne complètement
	CURE_STATUS,    # Soigne les statuts
	BOOST_STAT,     # Boost temporaire de stat
	PERMANENT_STAT, # Boost permanent de stat
	UNLOCK,         # Ouvre coffres/portes
	DAMAGE,         # Inflige des dégâts (bombe)
	WARP,           # Téléportation
	RESCUE          # Sauvetage allié
}

## Types d'objets pour le tri
enum ItemCategory {
	HEALING,    # Objets de soin
	STATUS,     # Objets contre les statuts
	BOOST,      # Objets de boost
	KEY,        # Clés
	OFFENSIVE,  # Objets offensifs
	UTILITY,    # Objets utilitaires
	TREASURE    # Trésors (à vendre)
}

# =============================================================================
# PROPRIÉTÉS DE BASE
# =============================================================================
## Nom de l'objet
@export var item_name: String = "Objet"

## Description de l'objet
@export_multiline var description: String = ""

## Catégorie de l'objet
@export var category: ItemCategory = ItemCategory.HEALING

## Prix d'achat
@export var buy_price: int = 100

## Prix de vente (généralement la moitié)
@export var sell_price: int = 50

## Icône de l'objet (optionnel)
@export var icon: Texture2D = null

# =============================================================================
# EFFET PRINCIPAL
# =============================================================================
## Type d'effet de l'objet
@export var effect_type: EffectType = EffectType.HEAL_HP

## Valeur de l'effet (dégâts soignés, % de boost, etc.)
@export var effect_value: int = 20

## Stat affectée (pour les boosts)
@export var affected_stat: String = ""

## Durée du boost en tours (0 = permanent ou instantané)
@export var effect_duration: int = 0

# =============================================================================
# UTILISATION
# =============================================================================
## Nombre d'utilisations maximum
@export var max_uses: int = 3

## Utilisations restantes
@export var current_uses: int = 3

## Peut être utilisé sur soi-même
@export var can_target_self: bool = true

## Peut être utilisé sur un allié
@export var can_target_ally: bool = false

## Portée d'utilisation (0 = soi-même uniquement)
@export var use_range: int = 0

# =============================================================================
# RESTRICTIONS
# =============================================================================
## Classes pouvant utiliser cet objet (vide = toutes)
@export var allowed_classes: Array[String] = []

## Niveau minimum requis
@export var required_level: int = 1

# =============================================================================
# MÉTHODES
# =============================================================================

func use() -> bool:
	"""Utilise l'objet (réduit les utilisations).

	Returns:
		true si l'objet peut encore être utilisé après
	"""
	if current_uses <= 0:
		return false

	current_uses -= 1
	return current_uses > 0


func is_broken() -> bool:
	"""Vérifie si l'objet est épuisé."""
	return current_uses <= 0


func get_uses_display() -> String:
	"""Retourne l'affichage des utilisations."""
	if max_uses <= 0:
		return ""
	return "%d/%d" % [current_uses, max_uses]


func can_be_used_by(unit) -> bool:
	"""Vérifie si une unité peut utiliser cet objet.

	Args:
		unit: L'unité qui veut utiliser l'objet

	Returns:
		true si l'unité peut utiliser l'objet
	"""
	if current_uses <= 0:
		return false

	if unit.level < required_level:
		return false

	if not allowed_classes.is_empty():
		var unit_class := ""
		if unit.base_stats:
			unit_class = UnitStats.UnitClass.keys()[unit.base_stats.unit_class]
		if not allowed_classes.has(unit_class):
			return false

	return true


func apply_effect(user, target = null) -> Dictionary:
	"""Applique l'effet de l'objet.

	Args:
		user: L'unité qui utilise l'objet
		target: La cible (si différente de l'utilisateur)

	Returns:
		Dictionnaire avec les résultats de l'effet
	"""
	var result := {
		"success": false,
		"message": "",
		"value": 0
	}

	var actual_target = target if target else user

	match effect_type:
		EffectType.HEAL_HP:
			result = _apply_heal_hp(actual_target)

		EffectType.HEAL_PERCENT:
			result = _apply_heal_percent(actual_target)

		EffectType.FULL_HEAL:
			result = _apply_full_heal(actual_target)

		EffectType.CURE_STATUS:
			result = _apply_cure_status(actual_target)

		EffectType.BOOST_STAT:
			result = _apply_boost_stat(actual_target)

		EffectType.PERMANENT_STAT:
			result = _apply_permanent_stat(actual_target)

		EffectType.DAMAGE:
			result = _apply_damage(actual_target)

		_:
			result.message = "Effet non implémenté"

	if result.success:
		use()

	return result


func _apply_heal_hp(target) -> Dictionary:
	"""Applique un soin en HP fixes."""
	var result := {"success": false, "message": "", "value": 0}

	var old_hp: int = target.current_hp
	var heal_amount: int = mini(effect_value, target.max_hp - target.current_hp)

	if heal_amount <= 0:
		result.message = "%s est déjà au maximum de HP" % target.unit_name
		return result

	target.current_hp = mini(target.current_hp + effect_value, target.max_hp)
	var healed: int = target.current_hp - old_hp

	if target.has_method("update_health_bar"):
		target.update_health_bar()

	result.success = true
	result.value = healed
	result.message = "%s récupère %d HP" % [target.unit_name, healed]

	return result


func _apply_heal_percent(target) -> Dictionary:
	"""Applique un soin en % des HP max."""
	var result := {"success": false, "message": "", "value": 0}

	var old_hp: int = target.current_hp
	var heal_amount: int = int(target.max_hp * effect_value / 100.0)

	if target.current_hp >= target.max_hp:
		result.message = "%s est déjà au maximum de HP" % target.unit_name
		return result

	target.current_hp = mini(target.current_hp + heal_amount, target.max_hp)
	var healed: int = target.current_hp - old_hp

	if target.has_method("update_health_bar"):
		target.update_health_bar()

	result.success = true
	result.value = healed
	result.message = "%s récupère %d HP (%d%%)" % [target.unit_name, healed, effect_value]

	return result


func _apply_full_heal(target) -> Dictionary:
	"""Soigne complètement la cible."""
	var result := {"success": false, "message": "", "value": 0}

	var old_hp: int = target.current_hp

	if target.current_hp >= target.max_hp:
		result.message = "%s est déjà au maximum de HP" % target.unit_name
		return result

	target.current_hp = target.max_hp
	var healed: int = target.current_hp - old_hp

	if target.has_method("update_health_bar"):
		target.update_health_bar()

	result.success = true
	result.value = healed
	result.message = "%s est complètement soigné (+%d HP)" % [target.unit_name, healed]

	return result


func _apply_cure_status(target) -> Dictionary:
	"""Soigne les effets de statut."""
	var result := {"success": false, "message": "", "value": 0}

	# Vérifier si la cible a un StatusEffectManager
	if target.has_method("clear_negative_status"):
		target.clear_negative_status()
		result.success = true
		result.message = "%s est guéri des altérations" % target.unit_name
	else:
		result.message = "Pas d'altération à soigner"

	return result


func _apply_boost_stat(target) -> Dictionary:
	"""Applique un boost temporaire de stat."""
	var result := {"success": false, "message": "", "value": 0}

	if affected_stat.is_empty():
		result.message = "Stat non spécifiée"
		return result

	# Stocker le boost dans les métadonnées de l'unité
	var boost_key := "boost_%s" % affected_stat
	var current_boost: int = target.get_meta(boost_key, 0)
	target.set_meta(boost_key, current_boost + effect_value)

	# Stocker la durée
	var duration_key := "boost_%s_duration" % affected_stat
	target.set_meta(duration_key, effect_duration)

	result.success = true
	result.value = effect_value
	result.message = "%s gagne +%d %s pour %d tours" % [
		target.unit_name, effect_value, affected_stat, effect_duration
	]

	return result


func _apply_permanent_stat(target) -> Dictionary:
	"""Applique un boost permanent de stat."""
	var result := {"success": false, "message": "", "value": 0}

	if affected_stat.is_empty():
		result.message = "Stat non spécifiée"
		return result

	# Modifier la stat de base
	match affected_stat.to_lower():
		"hp", "max_hp":
			target.max_hp += effect_value
			target.current_hp += effect_value
		"str", "strength":
			target.strength += effect_value
		"mag", "magic":
			target.magic += effect_value
		"skl", "skill":
			target.skill += effect_value
		"spd", "speed":
			target.speed += effect_value
		"lck", "luck":
			target.luck += effect_value
		"def", "defense":
			target.defense += effect_value
		"res", "resistance":
			target.resistance += effect_value
		_:
			result.message = "Stat inconnue: %s" % affected_stat
			return result

	if target.has_method("update_health_bar"):
		target.update_health_bar()

	result.success = true
	result.value = effect_value
	result.message = "%s gagne +%d %s de façon permanente!" % [
		target.unit_name, effect_value, affected_stat
	]

	return result


func _apply_damage(target) -> Dictionary:
	"""Inflige des dégâts à la cible."""
	var result := {"success": false, "message": "", "value": 0}

	var old_hp: int = target.current_hp
	target.current_hp = maxi(0, target.current_hp - effect_value)
	var damage: int = old_hp - target.current_hp

	if target.has_method("update_health_bar"):
		target.update_health_bar()

	result.success = true
	result.value = damage
	result.message = "%s subit %d dégâts" % [target.unit_name, damage]

	# Vérifier si la cible meurt
	if target.current_hp <= 0 and target.has_method("die"):
		target.die()
		result.message += " et meurt!"

	return result


func get_effect_description() -> String:
	"""Retourne une description de l'effet."""
	match effect_type:
		EffectType.HEAL_HP:
			return "Soigne %d HP" % effect_value
		EffectType.HEAL_PERCENT:
			return "Soigne %d%% des HP max" % effect_value
		EffectType.FULL_HEAL:
			return "Restaure tous les HP"
		EffectType.CURE_STATUS:
			return "Soigne les altérations"
		EffectType.BOOST_STAT:
			return "+%d %s (%d tours)" % [effect_value, affected_stat, effect_duration]
		EffectType.PERMANENT_STAT:
			return "+%d %s (permanent)" % [effect_value, affected_stat]
		EffectType.UNLOCK:
			return "Ouvre coffres et portes"
		EffectType.DAMAGE:
			return "Inflige %d dégâts" % effect_value
		_:
			return "Effet inconnu"


func duplicate_item() -> ItemData:
	"""Crée une copie de l'objet."""
	var copy := ItemData.new()
	copy.item_name = item_name
	copy.description = description
	copy.category = category
	copy.buy_price = buy_price
	copy.sell_price = sell_price
	copy.icon = icon
	copy.effect_type = effect_type
	copy.effect_value = effect_value
	copy.affected_stat = affected_stat
	copy.effect_duration = effect_duration
	copy.max_uses = max_uses
	copy.current_uses = current_uses
	copy.can_target_self = can_target_self
	copy.can_target_ally = can_target_ally
	copy.use_range = use_range
	copy.allowed_classes = allowed_classes.duplicate()
	copy.required_level = required_level
	return copy
