class_name EquipmentData
extends Resource
## EquipmentData.gd - Équipements et Accessoires
##
## Accessoires, Sceaux Sacrés, et autres équipements
## qui ne sont pas des armes mais modifient les stats.

# =============================================================================
# ÉNUMÉRATIONS
# =============================================================================

## Slot d'équipement
enum EquipSlot {
	ACCESSORY,    # Accessoire principal
	SACRED_SEAL,  # Sceau sacré (FEH)
	BOOTS,        # Bottes (mouvement)
	RING,         # Anneau
	CHARM,        # Charme
}

## Type d'effet
enum EffectType {
	STAT_BOOST,       # Boost de stats simple
	CONDITIONAL,      # Boost conditionnel
	SKILL_GRANT,      # Donne une compétence
	SPECIAL_EFFECT,   # Effet spécial unique
}

# =============================================================================
# PROPRIÉTÉS - IDENTITÉ
# =============================================================================
@export_group("Identité")
@export var equipment_id: String = ""
@export var equipment_name: String = "Accessoire"
@export_multiline var description: String = ""
@export var icon: Texture2D
@export var slot: EquipSlot = EquipSlot.ACCESSORY
@export var rarity: int = 1  # 1-5

# =============================================================================
# PROPRIÉTÉS - STATS
# =============================================================================
@export_group("Modificateurs de Stats")
@export var hp_mod: int = 0
@export var atk_mod: int = 0
@export var spd_mod: int = 0
@export var def_mod: int = 0
@export var res_mod: int = 0
@export var mov_mod: int = 0
@export var hit_mod: int = 0
@export var crit_mod: int = 0
@export var avo_mod: int = 0

# =============================================================================
# PROPRIÉTÉS - EFFETS CONDITIONNELS
# =============================================================================
@export_group("Effets Conditionnels")
@export var conditional_stats: Array[Dictionary] = []
## Format:
## {
##   "condition": "hp_below_50",  # ou "initiating", "defending", "adjacent_ally"
##   "stat": "atk",
##   "value": 5
## }

# =============================================================================
# PROPRIÉTÉS - SKILL GRANTED
# =============================================================================
@export_group("Compétences")
@export var granted_skill_id: String = ""  # ID du skill donné par cet équipement

# =============================================================================
# PROPRIÉTÉS - EFFETS SPÉCIAUX
# =============================================================================
@export_group("Effets Spéciaux")
@export var special_effects: Array[String] = []
## Effets possibles:
## "nullify_effectiveness" - Annule les bonus d'efficacité
## "adaptive_damage" - Cible la défense la plus basse
## "special_acceleration" - -1 cooldown spécial
## "guard" - +1 cooldown spécial ennemi
## "null_follow_up" - Annule les effets de double automatique
## "close_counter" - Contre-attaque au corps à corps
## "distant_counter" - Contre-attaque à distance
## "breath_effect" - Cible res au lieu de def (mages ennemis)

# =============================================================================
# PROPRIÉTÉS - ÉCONOMIE
# =============================================================================
@export_group("Économie")
@export var base_price: int = 50
@export var sell_price: int = 25
@export var can_be_forged: bool = true
@export var forge_cost: int = 100

# =============================================================================
# PROPRIÉTÉS - AMÉLIORATION (Forging)
# =============================================================================
@export_group("Amélioration")
@export var max_forge_level: int = 5
@export var stat_per_forge: Dictionary = {}  # {"atk": 1, "spd": 1}

# =============================================================================
# VARIABLES D'INSTANCE
# =============================================================================
var current_forge_level: int = 0

# =============================================================================
# MÉTHODES
# =============================================================================

func get_stat_modifiers(context: Dictionary = {}) -> Dictionary:
	"""Retourne les modificateurs de stats totaux.

	Args:
		context: Contexte pour les stats conditionnelles
	"""
	var mods := {
		"hp": hp_mod,
		"atk": atk_mod,
		"spd": spd_mod,
		"def": def_mod,
		"res": res_mod,
		"mov": mov_mod,
		"hit": hit_mod,
		"crit": crit_mod,
		"avo": avo_mod
	}

	# Ajouter les bonus de forge
	for stat in stat_per_forge:
		if stat in mods:
			mods[stat] += stat_per_forge[stat] * current_forge_level

	# Ajouter les stats conditionnelles
	for conditional in conditional_stats:
		if _check_condition(conditional.get("condition", ""), context):
			var stat: String = conditional.get("stat", "")
			if stat in mods:
				mods[stat] += conditional.get("value", 0)

	return mods


func _check_condition(condition: String, context: Dictionary) -> bool:
	"""Vérifie si une condition est remplie."""
	match condition:
		"hp_below_50":
			return context.get("hp_percent", 100) < 50
		"hp_below_75":
			return context.get("hp_percent", 100) < 75
		"hp_full":
			return context.get("hp_percent", 0) >= 100
		"initiating":
			return context.get("is_initiating", false)
		"defending":
			return not context.get("is_initiating", true)
		"adjacent_ally":
			return context.get("adjacent_allies", 0) > 0
		"no_adjacent":
			return context.get("adjacent_allies", 0) == 0
		"first_combat":
			return context.get("combat_count", 0) == 0
		_:
			return true


func has_effect(effect_name: String) -> bool:
	"""Vérifie si l'équipement a un effet spécial."""
	return effect_name in special_effects


func forge() -> bool:
	"""Améliore l'équipement d'un niveau.

	Returns:
		true si l'amélioration a réussi
	"""
	if current_forge_level >= max_forge_level:
		return false

	current_forge_level += 1
	return true


func get_forge_cost() -> int:
	"""Retourne le coût pour la prochaine amélioration."""
	return forge_cost * (current_forge_level + 1)


func get_total_value() -> int:
	"""Retourne la valeur totale (base + forges)."""
	return base_price + (forge_cost * current_forge_level)


func get_display_name() -> String:
	"""Retourne le nom avec le niveau de forge."""
	if current_forge_level > 0:
		return "%s +%d" % [equipment_name, current_forge_level]
	return equipment_name


func create_copy() -> EquipmentData:
	"""Crée une copie de cet équipement."""
	var copy := EquipmentData.new()

	copy.equipment_id = equipment_id
	copy.equipment_name = equipment_name
	copy.description = description
	copy.icon = icon
	copy.slot = slot
	copy.rarity = rarity

	copy.hp_mod = hp_mod
	copy.atk_mod = atk_mod
	copy.spd_mod = spd_mod
	copy.def_mod = def_mod
	copy.res_mod = res_mod
	copy.mov_mod = mov_mod
	copy.hit_mod = hit_mod
	copy.crit_mod = crit_mod
	copy.avo_mod = avo_mod

	copy.conditional_stats = conditional_stats.duplicate(true)
	copy.granted_skill_id = granted_skill_id
	copy.special_effects = special_effects.duplicate()

	copy.base_price = base_price
	copy.sell_price = sell_price
	copy.can_be_forged = can_be_forged
	copy.forge_cost = forge_cost
	copy.max_forge_level = max_forge_level
	copy.stat_per_forge = stat_per_forge.duplicate()

	copy.current_forge_level = current_forge_level

	return copy


# =============================================================================
# CRÉATION RAPIDE
# =============================================================================

static func create_simple_accessory(p_name: String, stats: Dictionary) -> EquipmentData:
	"""Crée rapidement un accessoire simple."""
	var equip := EquipmentData.new()
	equip.equipment_id = p_name.to_lower().replace(" ", "_")
	equip.equipment_name = p_name
	equip.slot = EquipSlot.ACCESSORY

	if "hp" in stats: equip.hp_mod = stats.hp
	if "atk" in stats: equip.atk_mod = stats.atk
	if "spd" in stats: equip.spd_mod = stats.spd
	if "def" in stats: equip.def_mod = stats.def
	if "res" in stats: equip.res_mod = stats.res
	if "mov" in stats: equip.mov_mod = stats.mov

	return equip


static func create_sacred_seal(p_name: String, skill_id: String) -> EquipmentData:
	"""Crée un sceau sacré qui donne une compétence."""
	var equip := EquipmentData.new()
	equip.equipment_id = p_name.to_lower().replace(" ", "_")
	equip.equipment_name = p_name
	equip.slot = EquipSlot.SACRED_SEAL
	equip.granted_skill_id = skill_id

	return equip
