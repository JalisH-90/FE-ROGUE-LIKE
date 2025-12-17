class_name SkillData
extends Resource
## SkillData.gd - Compétences actives et passives style FEH
##
## Les skills peuvent être:
## - Actifs (nécessitent activation)
## - Passifs (toujours actifs)
## - Déclenchés (s'activent sous conditions)

# =============================================================================
# ÉNUMÉRATIONS
# =============================================================================

## Type de compétence
enum SkillType {
	WEAPON,      # Compétence d'arme (Effet spécial de l'arme)
	ASSIST,      # Compétence d'assistance (Heal, Rally, Reposition...)
	SPECIAL,     # Compétence spéciale (Astra, Luna, Moonbow...)
	PASSIVE_A,   # Passif A (Stats, Death Blow, Fury...)
	PASSIVE_B,   # Passif B (Desperation, Vantage, Breaker...)
	PASSIVE_C,   # Passif C (Hone, Spur, Threaten...)
	SACRED_SEAL  # Sceau sacré (slot additionnel)
}

## Moment de déclenchement
enum TriggerType {
	ALWAYS,           # Toujours actif
	ON_INITIATE,      # Quand l'unité initie le combat
	ON_DEFEND,        # Quand l'unité se défend
	ON_PLAYER_PHASE,  # Pendant la phase joueur
	ON_ENEMY_PHASE,   # Pendant la phase ennemie
	BELOW_HP_THRESHOLD,  # Quand HP < X%
	ABOVE_HP_THRESHOLD,  # Quand HP >= X%
	ON_SPECIAL_TRIGGER,  # Quand la spéciale se déclenche
	START_OF_TURN,    # Début du tour
	END_OF_TURN,      # Fin du tour
	ON_KILL,          # Après avoir tué un ennemi
	ON_ASSIST,        # Après avoir utilisé Assist
	ADJACENT_ALLY,    # Si allié adjacent
	NO_ADJACENT,      # Si aucun allié adjacent
}

## Type d'effet
enum EffectType {
	STAT_MODIFIER,    # Modifie les stats
	DAMAGE_MODIFIER,  # Modifie les dégâts
	HEALING,          # Soins
	MOVEMENT,         # Modifie le mouvement (Reposition, Swap...)
	SPECIAL_CHARGE,   # Modifie la charge spéciale
	FOLLOW_UP,        # Garantit/empêche la double attaque
	COUNTER,          # Modifie la contre-attaque
	EFFECTIVENESS,    # Ajoute de l'efficacité
	DAMAGE_REDUCTION, # Réduit les dégâts reçus
	TRUE_DAMAGE,      # Dégâts vrais (ignore défense)
	DEBUFF,           # Applique un debuff
	BUFF,             # Applique un buff
	STATUS,           # Applique un statut (Gravity, Panic...)
	WARP,             # Téléportation
	SPECIAL_EFFECT,   # Effet spécial unique
}

# =============================================================================
# PROPRIÉTÉS - IDENTITÉ
# =============================================================================
@export_group("Identité")
@export var skill_id: String = ""
@export var skill_name: String = "Skill"
@export_multiline var description: String = ""
@export var icon: Texture2D
@export var skill_type: SkillType = SkillType.PASSIVE_A
@export var sp_cost: int = 100  # Coût en SP pour apprendre
@export var rarity: int = 3    # 1-5 étoiles

# =============================================================================
# PROPRIÉTÉS - DÉCLENCHEMENT
# =============================================================================
@export_group("Déclenchement")
@export var trigger: TriggerType = TriggerType.ALWAYS
@export var hp_threshold: int = 75  # Pour BELOW/ABOVE_HP_THRESHOLD
@export var cooldown: int = 0       # Tours de recharge (pour Specials)
@export var initial_cooldown: int = 0  # Cooldown initial

# =============================================================================
# PROPRIÉTÉS - EFFETS
# =============================================================================
@export_group("Effets")
@export var effects: Array[Dictionary] = []
## Format des effets:
## {
##   "type": EffectType,
##   "stat": "atk/spd/def/res/hp/all",
##   "value": int,
##   "percent": bool (si true, value est un %)
##   "condition": String (optionnel)
## }

# =============================================================================
# PROPRIÉTÉS - RESTRICTIONS
# =============================================================================
@export_group("Restrictions")
@export var weapon_type_restriction: Array[int] = []  # Types d'armes autorisés (vide = tous)
@export var move_type_restriction: Array[int] = []    # Types de mouvement autorisés
@export var exclusive_to: String = ""  # ID d'unité exclusive (ex: "Marth")
@export var cannot_inherit: bool = false  # Ne peut pas être hérité

# =============================================================================
# MÉTHODES - VÉRIFICATION
# =============================================================================

func can_trigger(context: Dictionary) -> bool:
	"""Vérifie si le skill peut se déclencher dans ce contexte.

	Args:
		context: {
			"unit": Unit,
			"is_initiating": bool,
			"is_player_phase": bool,
			"current_hp_percent": float,
			"adjacent_allies": int,
			"target": Unit (optionnel)
		}
	"""
	match trigger:
		TriggerType.ALWAYS:
			return true
		TriggerType.ON_INITIATE:
			return context.get("is_initiating", false)
		TriggerType.ON_DEFEND:
			return not context.get("is_initiating", true)
		TriggerType.ON_PLAYER_PHASE:
			return context.get("is_player_phase", false)
		TriggerType.ON_ENEMY_PHASE:
			return not context.get("is_player_phase", true)
		TriggerType.BELOW_HP_THRESHOLD:
			return context.get("current_hp_percent", 100) < hp_threshold
		TriggerType.ABOVE_HP_THRESHOLD:
			return context.get("current_hp_percent", 0) >= hp_threshold
		TriggerType.ADJACENT_ALLY:
			return context.get("adjacent_allies", 0) > 0
		TriggerType.NO_ADJACENT:
			return context.get("adjacent_allies", 0) == 0
		_:
			return true


func can_equip(unit_data: Dictionary) -> bool:
	"""Vérifie si une unité peut équiper ce skill.

	Args:
		unit_data: {
			"weapon_type": int,
			"move_type": int,
			"unit_id": String
		}
	"""
	# Vérifier exclusivité
	if exclusive_to != "" and unit_data.get("unit_id", "") != exclusive_to:
		return false

	# Vérifier restriction d'arme
	if weapon_type_restriction.size() > 0:
		if unit_data.get("weapon_type", -1) not in weapon_type_restriction:
			return false

	# Vérifier restriction de mouvement
	if move_type_restriction.size() > 0:
		if unit_data.get("move_type", -1) not in move_type_restriction:
			return false

	return true


func get_stat_modifiers(context: Dictionary) -> Dictionary:
	"""Retourne les modificateurs de stats si le skill est actif.

	Returns:
		{"atk": int, "spd": int, "def": int, "res": int, "hp": int}
	"""
	var mods := {"atk": 0, "spd": 0, "def": 0, "res": 0, "hp": 0}

	if not can_trigger(context):
		return mods

	for effect in effects:
		if effect.get("type") == EffectType.STAT_MODIFIER:
			var stat: String = effect.get("stat", "")
			var value: int = effect.get("value", 0)

			if stat == "all":
				for key in mods:
					mods[key] += value
			elif stat in mods:
				mods[stat] += value

	return mods


func get_damage_modifier(context: Dictionary) -> int:
	"""Retourne le modificateur de dégâts."""
	if not can_trigger(context):
		return 0

	var total := 0
	for effect in effects:
		if effect.get("type") == EffectType.DAMAGE_MODIFIER:
			total += effect.get("value", 0)
	return total


func get_damage_reduction(context: Dictionary) -> float:
	"""Retourne le pourcentage de réduction de dégâts (0.0 - 1.0)."""
	if not can_trigger(context):
		return 0.0

	var total := 0.0
	for effect in effects:
		if effect.get("type") == EffectType.DAMAGE_REDUCTION:
			var value: float = effect.get("value", 0) / 100.0
			# Les réductions se multiplient (comme dans FEH)
			total = 1.0 - (1.0 - total) * (1.0 - value)
	return total


# =============================================================================
# MÉTHODES - CRÉATION RAPIDE
# =============================================================================

static func create_stat_skill(p_name: String, p_type: SkillType, stats: Dictionary,
							   p_trigger: TriggerType = TriggerType.ALWAYS) -> SkillData:
	"""Crée rapidement un skill de modification de stats."""
	var skill := SkillData.new()
	skill.skill_name = p_name
	skill.skill_type = p_type
	skill.trigger = p_trigger

	for stat in stats:
		skill.effects.append({
			"type": EffectType.STAT_MODIFIER,
			"stat": stat,
			"value": stats[stat]
		})

	return skill
