class_name StatusEffect
extends RefCounted
## StatusEffect.gd - Système d'effets de statut
##
## Gère les buffs, debuffs et conditions spéciales (poison, burn, etc.)

# =============================================================================
# SIGNAUX
# =============================================================================
signal effect_applied(effect: StatusEffect)
signal effect_removed(effect: StatusEffect)
signal effect_triggered(effect: StatusEffect, value: int)
signal effect_expired(effect: StatusEffect)

# =============================================================================
# ÉNUMÉRATIONS
# =============================================================================
## Types d'effets de statut
enum EffectType {
	# Dégâts sur la durée
	POISON,        # Dégâts fixes chaque tour
	BURN,          # Dégâts + réduit Force
	BLEED,         # Dégâts augmentant chaque tour

	# Contrôle
	STUN,          # Ne peut pas agir
	SLEEP,         # Ne peut pas agir, se réveille si attaqué
	FREEZE,        # Ne peut pas bouger
	CHARM,         # Attaque ses alliés
	SILENCE,       # Ne peut pas utiliser la magie

	# Debuffs de stats
	WEAKNESS,      # -Str
	SLOW,          # -Spd
	CURSE,         # -Lck et -Hit
	ARMOR_BREAK,   # -Def
	MAGIC_BREAK,   # -Res

	# Buffs de stats
	STRENGTH_UP,   # +Str
	SPEED_UP,      # +Spd
	DEFENSE_UP,    # +Def
	RESISTANCE_UP, # +Res
	LUCK_UP,       # +Lck

	# Spéciaux
	REGEN,         # Soigne chaque tour
	SHIELD,        # Absorbe les dégâts
	COUNTER,       # Contre-attaque automatique
	MIRACLE,       # Survit avec 1 HP une fois
	INVISIBILITY   # Ne peut pas être ciblé
}

## Quand l'effet se déclenche
enum TriggerTime {
	START_OF_TURN,   # Début du tour
	END_OF_TURN,     # Fin du tour
	ON_ATTACK,       # Quand l'unité attaque
	ON_DEFEND,       # Quand l'unité est attaquée
	ON_DAMAGE,       # Quand l'unité subit des dégâts
	ON_MOVE,         # Quand l'unité se déplace
	CONSTANT         # Toujours actif
}

# =============================================================================
# PROPRIÉTÉS
# =============================================================================
## Type de l'effet
var effect_type: EffectType = EffectType.POISON

## Nom affiché
var display_name: String = "Effet"

## Description
var description: String = ""

## Durée en tours (-1 = permanent jusqu'à guérison)
var duration: int = 3

## Tours restants
var turns_remaining: int = 3

## Puissance de l'effet (dégâts, bonus de stat, etc.)
var power: int = 5

## Quand l'effet se déclenche
var trigger_time: TriggerTime = TriggerTime.START_OF_TURN

## Peut être cumulé ?
var stackable: bool = false

## Nombre de stacks actuels
var stacks: int = 1

## Icône de l'effet (optionnel)
var icon: Texture2D = null

## Source de l'effet (unité qui l'a infligé)
var source: Unit = null

# =============================================================================
# CRÉATION D'EFFETS PRÉDÉFINIS
# =============================================================================

static func create_poison(damage: int = 5, turns: int = 3) -> StatusEffect:
	"""Crée un effet de poison."""
	var effect := StatusEffect.new()
	effect.effect_type = EffectType.POISON
	effect.display_name = "Poison"
	effect.description = "Subit %d dégâts à chaque début de tour." % damage
	effect.power = damage
	effect.duration = turns
	effect.turns_remaining = turns
	effect.trigger_time = TriggerTime.START_OF_TURN
	return effect


static func create_burn(damage: int = 4, str_penalty: int = 3, turns: int = 3) -> StatusEffect:
	"""Crée un effet de brûlure."""
	var effect := StatusEffect.new()
	effect.effect_type = EffectType.BURN
	effect.display_name = "Brûlure"
	effect.description = "Subit %d dégâts et -%d Str à chaque tour." % [damage, str_penalty]
	effect.power = damage
	effect.duration = turns
	effect.turns_remaining = turns
	effect.trigger_time = TriggerTime.START_OF_TURN
	return effect


static func create_bleed(base_damage: int = 2, turns: int = 4) -> StatusEffect:
	"""Crée un effet de saignement (dégâts croissants)."""
	var effect := StatusEffect.new()
	effect.effect_type = EffectType.BLEED
	effect.display_name = "Saignement"
	effect.description = "Subit des dégâts croissants (+%d/tour)." % base_damage
	effect.power = base_damage
	effect.duration = turns
	effect.turns_remaining = turns
	effect.trigger_time = TriggerTime.START_OF_TURN
	effect.stackable = true
	return effect


static func create_stun(turns: int = 1) -> StatusEffect:
	"""Crée un effet d'étourdissement."""
	var effect := StatusEffect.new()
	effect.effect_type = EffectType.STUN
	effect.display_name = "Étourdi"
	effect.description = "Ne peut pas agir pendant %d tour(s)." % turns
	effect.duration = turns
	effect.turns_remaining = turns
	effect.trigger_time = TriggerTime.CONSTANT
	return effect


static func create_freeze(turns: int = 2) -> StatusEffect:
	"""Crée un effet de gel (ne peut pas bouger)."""
	var effect := StatusEffect.new()
	effect.effect_type = EffectType.FREEZE
	effect.display_name = "Gelé"
	effect.description = "Ne peut pas se déplacer pendant %d tour(s)." % turns
	effect.duration = turns
	effect.turns_remaining = turns
	effect.trigger_time = TriggerTime.CONSTANT
	return effect


static func create_silence(turns: int = 2) -> StatusEffect:
	"""Crée un effet de silence (ne peut pas lancer de magie)."""
	var effect := StatusEffect.new()
	effect.effect_type = EffectType.SILENCE
	effect.display_name = "Silence"
	effect.description = "Ne peut pas utiliser la magie pendant %d tour(s)." % turns
	effect.duration = turns
	effect.turns_remaining = turns
	effect.trigger_time = TriggerTime.CONSTANT
	return effect


static func create_weakness(str_penalty: int = 4, turns: int = 3) -> StatusEffect:
	"""Crée un debuff de Force."""
	var effect := StatusEffect.new()
	effect.effect_type = EffectType.WEAKNESS
	effect.display_name = "Affaibli"
	effect.description = "-%d Force pendant %d tour(s)." % [str_penalty, turns]
	effect.power = str_penalty
	effect.duration = turns
	effect.turns_remaining = turns
	effect.trigger_time = TriggerTime.CONSTANT
	return effect


static func create_slow(spd_penalty: int = 5, turns: int = 3) -> StatusEffect:
	"""Crée un debuff de Vitesse."""
	var effect := StatusEffect.new()
	effect.effect_type = EffectType.SLOW
	effect.display_name = "Ralenti"
	effect.description = "-%d Vitesse pendant %d tour(s)." % [spd_penalty, turns]
	effect.power = spd_penalty
	effect.duration = turns
	effect.turns_remaining = turns
	effect.trigger_time = TriggerTime.CONSTANT
	return effect


static func create_strength_up(bonus: int = 4, turns: int = 3) -> StatusEffect:
	"""Crée un buff de Force."""
	var effect := StatusEffect.new()
	effect.effect_type = EffectType.STRENGTH_UP
	effect.display_name = "Force +"
	effect.description = "+%d Force pendant %d tour(s)." % [bonus, turns]
	effect.power = bonus
	effect.duration = turns
	effect.turns_remaining = turns
	effect.trigger_time = TriggerTime.CONSTANT
	return effect


static func create_speed_up(bonus: int = 4, turns: int = 3) -> StatusEffect:
	"""Crée un buff de Vitesse."""
	var effect := StatusEffect.new()
	effect.effect_type = EffectType.SPEED_UP
	effect.display_name = "Vitesse +"
	effect.description = "+%d Vitesse pendant %d tour(s)." % [bonus, turns]
	effect.power = bonus
	effect.duration = turns
	effect.turns_remaining = turns
	effect.trigger_time = TriggerTime.CONSTANT
	return effect


static func create_defense_up(bonus: int = 4, turns: int = 3) -> StatusEffect:
	"""Crée un buff de Défense."""
	var effect := StatusEffect.new()
	effect.effect_type = EffectType.DEFENSE_UP
	effect.display_name = "Défense +"
	effect.description = "+%d Défense pendant %d tour(s)." % [bonus, turns]
	effect.power = bonus
	effect.duration = turns
	effect.turns_remaining = turns
	effect.trigger_time = TriggerTime.CONSTANT
	return effect


static func create_regen(heal: int = 5, turns: int = 3) -> StatusEffect:
	"""Crée un effet de régénération."""
	var effect := StatusEffect.new()
	effect.effect_type = EffectType.REGEN
	effect.display_name = "Régénération"
	effect.description = "Récupère %d HP à chaque début de tour." % heal
	effect.power = heal
	effect.duration = turns
	effect.turns_remaining = turns
	effect.trigger_time = TriggerTime.START_OF_TURN
	return effect


static func create_shield(absorb: int = 10) -> StatusEffect:
	"""Crée un effet de bouclier."""
	var effect := StatusEffect.new()
	effect.effect_type = EffectType.SHIELD
	effect.display_name = "Bouclier"
	effect.description = "Absorbe les %d prochains dégâts." % absorb
	effect.power = absorb
	effect.duration = -1  # Dure jusqu'à absorption complète
	effect.turns_remaining = -1
	effect.trigger_time = TriggerTime.ON_DAMAGE
	return effect


static func create_miracle() -> StatusEffect:
	"""Crée un effet Miracle (survit avec 1 HP une fois)."""
	var effect := StatusEffect.new()
	effect.effect_type = EffectType.MIRACLE
	effect.display_name = "Miracle"
	effect.description = "Survit au prochain coup fatal avec 1 HP."
	effect.duration = -1  # Dure jusqu'au déclenchement
	effect.turns_remaining = -1
	effect.trigger_time = TriggerTime.ON_DAMAGE
	return effect


# =============================================================================
# MÉTHODES
# =============================================================================

func tick() -> void:
	"""Fait passer un tour et vérifie l'expiration."""
	if duration < 0:
		return  # Effet permanent

	turns_remaining -= 1
	if turns_remaining <= 0:
		effect_expired.emit(self)


func is_expired() -> bool:
	"""Vérifie si l'effet a expiré."""
	return duration >= 0 and turns_remaining <= 0


func is_debuff() -> bool:
	"""Vérifie si c'est un debuff."""
	return effect_type in [
		EffectType.POISON, EffectType.BURN, EffectType.BLEED,
		EffectType.STUN, EffectType.SLEEP, EffectType.FREEZE,
		EffectType.CHARM, EffectType.SILENCE,
		EffectType.WEAKNESS, EffectType.SLOW, EffectType.CURSE,
		EffectType.ARMOR_BREAK, EffectType.MAGIC_BREAK
	]


func is_buff() -> bool:
	"""Vérifie si c'est un buff."""
	return effect_type in [
		EffectType.STRENGTH_UP, EffectType.SPEED_UP,
		EffectType.DEFENSE_UP, EffectType.RESISTANCE_UP, EffectType.LUCK_UP,
		EffectType.REGEN, EffectType.SHIELD, EffectType.COUNTER,
		EffectType.MIRACLE, EffectType.INVISIBILITY
	]


func prevents_action() -> bool:
	"""Vérifie si l'effet empêche d'agir."""
	return effect_type in [EffectType.STUN, EffectType.SLEEP, EffectType.CHARM]


func prevents_movement() -> bool:
	"""Vérifie si l'effet empêche le mouvement."""
	return effect_type in [EffectType.STUN, EffectType.SLEEP, EffectType.FREEZE]


func prevents_magic() -> bool:
	"""Vérifie si l'effet empêche la magie."""
	return effect_type == EffectType.SILENCE


func get_stat_modifier(stat_name: String) -> int:
	"""Retourne le modificateur de stat de cet effet.

	Args:
		stat_name: Nom de la stat ("strength", "speed", etc.)

	Returns:
		Valeur du modificateur (peut être négatif)
	"""
	match effect_type:
		EffectType.WEAKNESS:
			if stat_name == "strength":
				return -power
		EffectType.SLOW:
			if stat_name == "speed":
				return -power
		EffectType.CURSE:
			if stat_name in ["luck", "hit"]:
				return -power
		EffectType.ARMOR_BREAK:
			if stat_name == "defense":
				return -power
		EffectType.MAGIC_BREAK:
			if stat_name == "resistance":
				return -power
		EffectType.BURN:
			if stat_name == "strength":
				return -3  # Bonus fixe pour burn
		EffectType.STRENGTH_UP:
			if stat_name == "strength":
				return power
		EffectType.SPEED_UP:
			if stat_name == "speed":
				return power
		EffectType.DEFENSE_UP:
			if stat_name == "defense":
				return power
		EffectType.RESISTANCE_UP:
			if stat_name == "resistance":
				return power
		EffectType.LUCK_UP:
			if stat_name == "luck":
				return power

	return 0


func add_stack() -> void:
	"""Ajoute un stack si l'effet est stackable."""
	if stackable:
		stacks += 1


func get_total_power() -> int:
	"""Retourne la puissance totale (avec stacks)."""
	return power * stacks


func copy() -> StatusEffect:
	"""Crée une copie de cet effet."""
	var new_effect := StatusEffect.new()
	new_effect.effect_type = effect_type
	new_effect.display_name = display_name
	new_effect.description = description
	new_effect.duration = duration
	new_effect.turns_remaining = turns_remaining
	new_effect.power = power
	new_effect.trigger_time = trigger_time
	new_effect.stackable = stackable
	new_effect.stacks = stacks
	new_effect.source = source
	return new_effect
