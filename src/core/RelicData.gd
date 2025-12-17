class_name RelicData
extends Resource
## RelicData.gd - Reliques et Artefacts Roguelike
##
## Les reliques sont des objets puissants trouvés pendant la run.
## Elles peuvent affecter une unité ou toute l'équipe.
## Inspiré de Slay the Spire / Hades / FTL.

# =============================================================================
# ÉNUMÉRATIONS
# =============================================================================

## Type de relique
enum RelicType {
	COMBAT,       # Améliore le combat
	UTILITY,      # Effets utilitaires
	ECONOMY,      # Or et récompenses
	SURVIVAL,     # Survie et soins
	CURSED,       # Puissant mais avec un malus
	BOSS,         # Drop de boss uniquement
	SYNERGY,      # Fonctionne avec d'autres reliques
}

## Portée de l'effet
enum RelicScope {
	SINGLE_UNIT,  # Affecte une seule unité
	ALL_ALLIES,   # Affecte toute l'équipe
	GLOBAL,       # Effet global (or, exp, etc.)
}

## Rareté
enum RelicRarity {
	COMMON,       # Fréquent, effets modestes
	UNCOMMON,     # Moins fréquent, bons effets
	RARE,         # Rare, effets puissants
	LEGENDARY,    # Très rare, effets game-changing
	BOSS,         # Uniquement des boss
	CURSED,       # Toujours disponible, mais coûteux
}

# =============================================================================
# PROPRIÉTÉS - IDENTITÉ
# =============================================================================
@export_group("Identité")
@export var relic_id: String = ""
@export var relic_name: String = "Relique"
@export_multiline var description: String = ""
@export_multiline var lore: String = ""  # Texte de flavor
@export var icon: Texture2D
@export var relic_type: RelicType = RelicType.COMBAT
@export var scope: RelicScope = RelicScope.SINGLE_UNIT
@export var rarity: RelicRarity = RelicRarity.COMMON

# =============================================================================
# PROPRIÉTÉS - ACQUISITION
# =============================================================================
@export_group("Acquisition")
@export var base_price: int = 100       # Prix en boutique
@export var can_be_found: bool = true   # Peut être trouvé aléatoirement
@export var can_be_bought: bool = true  # Peut être acheté
@export var boss_drop_only: bool = false  # Uniquement en drop de boss
@export var unique: bool = false        # Ne peut avoir qu'une seule instance
@export var min_level: int = 1          # Niveau minimum pour trouver

# =============================================================================
# PROPRIÉTÉS - MODIFICATEURS DE STATS (pour SINGLE_UNIT ou ALL_ALLIES)
# =============================================================================
@export_group("Modificateurs de Stats")
@export var hp_mod: int = 0
@export var hp_percent_mod: float = 0.0
@export var atk_mod: int = 0
@export var spd_mod: int = 0
@export var def_mod: int = 0
@export var res_mod: int = 0
@export var mov_mod: int = 0

# =============================================================================
# PROPRIÉTÉS - MODIFICATEURS DE COMBAT
# =============================================================================
@export_group("Modificateurs de Combat")
@export var hit_mod: int = 0
@export var crit_mod: int = 0
@export var avo_mod: int = 0
@export var damage_mod: int = 0
@export var damage_reduction: float = 0.0  # % de réduction

# =============================================================================
# PROPRIÉTÉS - MODIFICATEURS ROGUELIKE
# =============================================================================
@export_group("Modificateurs Roguelike")
@export var exp_multiplier: float = 1.0
@export var gold_multiplier: float = 1.0
@export var heal_multiplier: float = 1.0
@export var start_of_battle_heal: int = 0   # Soins au début de chaque combat
@export var end_of_battle_heal: int = 0     # Soins à la fin de chaque combat
@export var gold_per_kill: int = 0          # Or par ennemi tué
@export var exp_per_kill: int = 0           # EXP bonus par ennemi tué

# =============================================================================
# PROPRIÉTÉS - EFFETS SPÉCIAUX
# =============================================================================
@export_group("Effets Spéciaux")
@export var special_effects: Array[String] = []
## Effets possibles:
## "revive_once" - Ressuscite une unité morte (une fois par run)
## "free_reroll" - Un reroll gratuit par boutique
## "extra_shop_slot" - +1 slot en boutique
## "enemy_gold_drop" - Ennemis drop de l'or
## "double_first_hit" - Premier coup x2
## "heal_on_crit" - Soins sur coup critique
## "shield_on_kill" - Bouclier temporaire après kill
## "random_buff_start" - Buff aléatoire au début du combat
## "see_enemy_range" - Voir la portée des ennemis
## "extra_move_after_kill" - +1 mouvement après kill
## "special_cooldown_reduction" - -1 cooldown spécial
## "prevent_counterattack" - Empêche la contre-attaque (1 fois/combat)
## "thorns" - Renvoie X% des dégâts
## "lifesteal" - Vole X% des dégâts en HP

@export var effect_value: float = 0.0  # Valeur pour les effets qui en ont besoin

# =============================================================================
# PROPRIÉTÉS - MALUS (pour reliques CURSED)
# =============================================================================
@export_group("Malus (Reliques Maudites)")
@export var curse_effects: Array[String] = []
## Malus possibles:
## "reduced_healing" - -50% soins reçus
## "no_crit" - Ne peut plus faire de critiques
## "fragile" - +25% dégâts reçus
## "slow" - -1 mouvement
## "gold_leak" - Perd de l'or chaque niveau
## "no_double" - Ne peut plus doubler
## "enemy_first" - Ennemis attaquent toujours en premier

@export var curse_value: float = 0.0

# =============================================================================
# PROPRIÉTÉS - SYNERGIE
# =============================================================================
@export_group("Synergies")
@export var synergy_with: Array[String] = []  # IDs de reliques avec synergie
@export var synergy_bonus: Dictionary = {}    # Bonus quand synergie active
## Format: {"stat": value} ou {"effect": "effect_name"}

# =============================================================================
# MÉTHODES
# =============================================================================

func get_stat_modifiers() -> Dictionary:
	"""Retourne les modificateurs de stats."""
	return {
		"hp": hp_mod,
		"hp_percent": hp_percent_mod,
		"atk": atk_mod,
		"spd": spd_mod,
		"def": def_mod,
		"res": res_mod,
		"mov": mov_mod
	}


func get_combat_modifiers() -> Dictionary:
	"""Retourne les modificateurs de combat."""
	return {
		"hit": hit_mod,
		"crit": crit_mod,
		"avo": avo_mod,
		"damage": damage_mod,
		"damage_reduction": damage_reduction
	}


func has_effect(effect_name: String) -> bool:
	"""Vérifie si la relique a un effet spécial."""
	return effect_name in special_effects


func has_curse(curse_name: String) -> bool:
	"""Vérifie si la relique a un malus."""
	return curse_name in curse_effects


func is_cursed() -> bool:
	"""Vérifie si c'est une relique maudite."""
	return rarity == RelicRarity.CURSED or curse_effects.size() > 0


func get_synergy_bonus(owned_relics: Array[String]) -> Dictionary:
	"""Calcule le bonus de synergie avec les autres reliques possédées."""
	var bonus := {}

	for relic_id in synergy_with:
		if relic_id in owned_relics:
			for key in synergy_bonus:
				if key not in bonus:
					bonus[key] = synergy_bonus[key]
				elif synergy_bonus[key] is int or synergy_bonus[key] is float:
					bonus[key] += synergy_bonus[key]

	return bonus


func get_rarity_color() -> Color:
	"""Retourne la couleur de rareté."""
	match rarity:
		RelicRarity.COMMON:
			return Color(0.6, 0.6, 0.6)
		RelicRarity.UNCOMMON:
			return Color(0.3, 0.7, 0.3)
		RelicRarity.RARE:
			return Color(0.3, 0.5, 1.0)
		RelicRarity.LEGENDARY:
			return Color(1.0, 0.7, 0.1)
		RelicRarity.BOSS:
			return Color(0.9, 0.2, 0.5)
		RelicRarity.CURSED:
			return Color(0.5, 0.1, 0.5)
		_:
			return Color.WHITE


func get_display_price(level: int = 1) -> int:
	"""Calcule le prix d'affichage selon le niveau."""
	var price := base_price

	# Prix augmente avec le niveau
	price += (level - 1) * int(base_price * 0.1)

	# Reliques maudites sont gratuites ou donnent de l'or
	if is_cursed():
		price = -abs(price) / 2  # Donne de l'or au lieu d'en coûter

	return price


# =============================================================================
# CRÉATION RAPIDE
# =============================================================================

static func create_stat_relic(p_name: String, p_rarity: RelicRarity,
							   stats: Dictionary, p_scope: RelicScope = RelicScope.SINGLE_UNIT) -> RelicData:
	"""Crée rapidement une relique de stats."""
	var relic := RelicData.new()
	relic.relic_id = p_name.to_lower().replace(" ", "_")
	relic.relic_name = p_name
	relic.rarity = p_rarity
	relic.scope = p_scope

	if "hp" in stats: relic.hp_mod = stats.hp
	if "atk" in stats: relic.atk_mod = stats.atk
	if "spd" in stats: relic.spd_mod = stats.spd
	if "def" in stats: relic.def_mod = stats.def
	if "res" in stats: relic.res_mod = stats.res
	if "mov" in stats: relic.mov_mod = stats.mov

	# Prix basé sur la rareté
	match p_rarity:
		RelicRarity.COMMON: relic.base_price = 50
		RelicRarity.UNCOMMON: relic.base_price = 100
		RelicRarity.RARE: relic.base_price = 200
		RelicRarity.LEGENDARY: relic.base_price = 400

	return relic


static func create_effect_relic(p_name: String, p_rarity: RelicRarity,
								 effects: Array[String], p_desc: String = "") -> RelicData:
	"""Crée rapidement une relique à effet spécial."""
	var relic := RelicData.new()
	relic.relic_id = p_name.to_lower().replace(" ", "_")
	relic.relic_name = p_name
	relic.rarity = p_rarity
	relic.description = p_desc
	relic.special_effects = effects
	relic.relic_type = RelicType.UTILITY

	return relic
