class_name ClassData
extends Resource
## ClassData.gd - Classes et système de promotion style Fire Emblem
##
## Définit les classes avec leurs stats de base, caps, et chemins de promotion.
## Chaque unité a une classe qui détermine ses capacités.

# =============================================================================
# ÉNUMÉRATIONS
# =============================================================================

## Type de mouvement
enum MoveType {
	INFANTRY,   # Infanterie standard
	CAVALRY,    # Cavalerie (ne peut pas traverser forêts)
	FLYING,     # Volant (ignore le terrain)
	ARMORED,    # Blindé (mouvement réduit)
}

## Catégorie d'arme principale
enum WeaponProficiency {
	NONE,
	SWORD,
	LANCE,
	AXE,
	BOW,
	TOME,
	STAFF,
	DAGGER,
	BEAST,
	DRAGON,
}

## Tier de classe
enum ClassTier {
	BASE,       # Classe de base (niveau 1-20)
	PROMOTED,   # Classe promue (niveau 1-20, stats +)
	SPECIAL,    # Classe spéciale (unique)
}

# =============================================================================
# PROPRIÉTÉS - IDENTITÉ
# =============================================================================
@export_group("Identité")
@export var class_id: String = ""
@export var class_name: String = "Soldat"
@export_multiline var description: String = ""
@export var icon: Texture2D
@export var sprite_base: Texture2D  # Sprite de base de la classe
@export var tier: ClassTier = ClassTier.BASE
@export var move_type: MoveType = MoveType.INFANTRY

# =============================================================================
# PROPRIÉTÉS - ARMES
# =============================================================================
@export_group("Maîtrise d'Armes")
@export var primary_weapon: WeaponProficiency = WeaponProficiency.SWORD
@export var secondary_weapon: WeaponProficiency = WeaponProficiency.NONE
@export var weapon_ranks: Dictionary = {}  # {"sword": "A", "lance": "B"}
## Rangs: E < D < C < B < A < S

# =============================================================================
# PROPRIÉTÉS - STATS DE BASE
# =============================================================================
@export_group("Stats de Base (Bonus de classe)")
@export var base_hp: int = 0
@export var base_str: int = 0
@export var base_mag: int = 0
@export var base_skl: int = 0
@export var base_spd: int = 0
@export var base_lck: int = 0
@export var base_def: int = 0
@export var base_res: int = 0
@export var base_mov: int = 5
@export var base_con: int = 8

# =============================================================================
# PROPRIÉTÉS - CAPS DE STATS
# =============================================================================
@export_group("Caps de Stats")
@export var cap_hp: int = 60
@export var cap_str: int = 25
@export var cap_mag: int = 25
@export var cap_skl: int = 25
@export var cap_spd: int = 25
@export var cap_lck: int = 30
@export var cap_def: int = 25
@export var cap_res: int = 25

# =============================================================================
# PROPRIÉTÉS - CROISSANCE (Modificateurs)
# =============================================================================
@export_group("Modificateurs de Croissance")
@export var growth_mod_hp: int = 0
@export var growth_mod_str: int = 0
@export var growth_mod_mag: int = 0
@export var growth_mod_skl: int = 0
@export var growth_mod_spd: int = 0
@export var growth_mod_lck: int = 0
@export var growth_mod_def: int = 0
@export var growth_mod_res: int = 0

# =============================================================================
# PROPRIÉTÉS - PROMOTION
# =============================================================================
@export_group("Promotion")
@export var can_promote: bool = true
@export var promotion_level: int = 10       # Niveau minimum pour promouvoir
@export var promotion_options: Array[String] = []  # IDs des classes promues possibles
@export var promotion_item: String = ""     # Item requis pour promouvoir (optionnel)
@export var promotion_bonus: Dictionary = {}  # Stats gagnées à la promotion
## Format: {"hp": 3, "str": 2, "def": 1, ...}

# =============================================================================
# PROPRIÉTÉS - SKILLS
# =============================================================================
@export_group("Skills de Classe")
@export var innate_skills: Array[String] = []       # Skills automatiques
@export var learnable_skills: Dictionary = {}       # {"skill_id": level_required}
@export var mastery_skill: String = ""              # Skill obtenu en maîtrisant la classe

# =============================================================================
# PROPRIÉTÉS - CAPACITÉS SPÉCIALES
# =============================================================================
@export_group("Capacités Spéciales")
@export var can_use_staves: bool = false
@export var can_steal: bool = false
@export var can_pick_locks: bool = false
@export var can_dance: bool = false
@export var can_rescue: bool = true
@export var canto: bool = false            # Peut bouger après action (cavalerie)
@export var pass_through: bool = false     # Peut traverser les ennemis

# =============================================================================
# MÉTHODES
# =============================================================================

## Retourne les stats de base de la classe.
func get_base_stats() -> Dictionary:
	return {
		"hp": base_hp,
		"str": base_str,
		"mag": base_mag,
		"skl": base_skl,
		"spd": base_spd,
		"lck": base_lck,
		"def": base_def,
		"res": base_res,
		"mov": base_mov,
		"con": base_con
	}


## Retourne les caps de stats.
func get_stat_caps() -> Dictionary:
	return {
		"hp": cap_hp,
		"str": cap_str,
		"mag": cap_mag,
		"skl": cap_skl,
		"spd": cap_spd,
		"lck": cap_lck,
		"def": cap_def,
		"res": cap_res
	}


## Retourne les modificateurs de croissance.
func get_growth_modifiers() -> Dictionary:
	return {
		"hp": growth_mod_hp,
		"str": growth_mod_str,
		"mag": growth_mod_mag,
		"skl": growth_mod_skl,
		"spd": growth_mod_spd,
		"lck": growth_mod_lck,
		"def": growth_mod_def,
		"res": growth_mod_res
	}


## Vérifie si la classe peut utiliser ce type d'arme.
func can_use_weapon_type(weapon_type: int) -> bool:
	if primary_weapon == weapon_type:
		return true
	if secondary_weapon == weapon_type:
		return true
	return false


## Retourne le rang d'arme pour un type donné.
func get_weapon_rank(weapon_type: String) -> String:
	return weapon_ranks.get(weapon_type, "E")


## Vérifie si un skill peut être appris à ce niveau.
func can_learn_skill_at_level(skill_id: String, level: int) -> bool:
	if skill_id in learnable_skills:
		return level >= learnable_skills[skill_id]
	return false


## Retourne tous les skills appris jusqu'à ce niveau.
func get_skills_at_level(level: int) -> Array[String]:
	var skills: Array[String] = []
	skills.append_array(innate_skills)

	for skill_id in learnable_skills:
		if level >= learnable_skills[skill_id]:
			skills.append(skill_id)

	return skills


## Vérifie si la classe peut être promue à ce niveau.
func can_promote_at_level(level: int) -> bool:
	return can_promote and level >= promotion_level and promotion_options.size() > 0


## Retourne les bonus de stats à la promotion.
func get_promotion_stats() -> Dictionary:
	return promotion_bonus


## Retourne le coût de déplacement pour un type de terrain.
func get_terrain_cost(terrain_type: int) -> int:
	# Base cost
	var cost := 1

	match move_type:
		MoveType.FLYING:
			# Les volants ignorent le terrain
			return 1
		MoveType.CAVALRY:
			# Cavalerie: forêt coûte plus cher
			if terrain_type == 2:  # FOREST
				return 3
		MoveType.ARMORED:
			# Blindé: tout coûte un peu plus
			cost += 1

	return cost


## Retourne le nom du type de mouvement.
func get_move_type_name() -> String:
	match move_type:
		MoveType.INFANTRY:
			return "Infanterie"
		MoveType.CAVALRY:
			return "Cavalerie"
		MoveType.FLYING:
			return "Volant"
		MoveType.ARMORED:
			return "Blindé"
		_:
			return "Inconnu"


# =============================================================================
# CRÉATION RAPIDE
# =============================================================================

## Crée rapidement une classe de base.
static func create_base_class(p_name: String, p_weapon: WeaponProficiency,
							   p_move: MoveType, base_stats: Dictionary) -> ClassData:
	var cls := ClassData.new()
	cls.class_id = p_name.to_lower().replace(" ", "_")
	cls.class_name = p_name
	cls.tier = ClassTier.BASE
	cls.primary_weapon = p_weapon
	cls.move_type = p_move

	if "hp" in base_stats: cls.base_hp = base_stats.hp
	if "str" in base_stats: cls.base_str = base_stats.str
	if "mag" in base_stats: cls.base_mag = base_stats.mag
	if "skl" in base_stats: cls.base_skl = base_stats.skl
	if "spd" in base_stats: cls.base_spd = base_stats.spd
	if "def" in base_stats: cls.base_def = base_stats.def
	if "res" in base_stats: cls.base_res = base_stats.res
	if "mov" in base_stats: cls.base_mov = base_stats.mov

	return cls
