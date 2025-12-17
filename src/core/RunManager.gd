class_name RunManager
extends RefCounted
## RunManager.gd - Gestionnaire de run roguelike
##
## Gère une session de jeu complète avec progression de niveaux,
## difficulté croissante et récompenses.

# =============================================================================
# SIGNAUX
# =============================================================================
signal run_started
signal level_completed(level_number: int, rewards: Dictionary)
signal level_started(level_number: int)
signal run_ended(victory: bool, final_stats: Dictionary)
signal player_unit_died(unit_name: String)
signal gold_changed(new_amount: int)
signal item_acquired(item: Resource)

# =============================================================================
# CONSTANTES
# =============================================================================
const MAX_LEVELS := 10
const BASE_ENEMY_COUNT := 3
const ENEMIES_PER_LEVEL := 1
const BOSS_EVERY_N_LEVELS := 3

# =============================================================================
# ÉTAT DU RUN
# =============================================================================
## Niveau actuel (1 à MAX_LEVELS)
var current_level: int = 0

## Run actif?
var run_active: bool = false

## Seed de la run (pour reproductibilité)
var run_seed: int = 0

## Or accumulé
var gold: int = 0

## Objets collectés pendant la run
var collected_items: Array[Resource] = []

## Unités joueur survivantes
var player_roster: Array[Dictionary] = []

## Unités mortes (permadeath)
var dead_units: Array[String] = []

# =============================================================================
# STATISTIQUES DE RUN
# =============================================================================
var run_stats := {
	"enemies_killed": 0,
	"total_damage_dealt": 0,
	"total_damage_taken": 0,
	"critical_hits": 0,
	"turns_played": 0,
	"exp_gained": 0,
	"gold_earned": 0,
	"items_found": 0,
	"levels_completed": 0,
	"bosses_killed": 0
}

# =============================================================================
# CONFIGURATION DE DIFFICULTÉ
# =============================================================================
var difficulty_settings := {
	"easy": {
		"enemy_hp_multiplier": 0.8,
		"enemy_damage_multiplier": 0.8,
		"gold_multiplier": 1.2,
		"exp_multiplier": 1.2
	},
	"normal": {
		"enemy_hp_multiplier": 1.0,
		"enemy_damage_multiplier": 1.0,
		"gold_multiplier": 1.0,
		"exp_multiplier": 1.0
	},
	"hard": {
		"enemy_hp_multiplier": 1.3,
		"enemy_damage_multiplier": 1.2,
		"gold_multiplier": 0.8,
		"exp_multiplier": 0.9
	}
}

var current_difficulty: String = "normal"

# =============================================================================
# GESTION DU RUN
# =============================================================================

func start_new_run(seed_value: int = 0, difficulty: String = "normal") -> void:
	"""Démarre une nouvelle run.

	Args:
		seed_value: Seed pour la génération (0 = aléatoire)
		difficulty: Niveau de difficulté
	"""
	run_active = true
	current_level = 0
	gold = 100  # Or de départ
	run_seed = seed_value if seed_value > 0 else randi()
	current_difficulty = difficulty
	collected_items.clear()
	dead_units.clear()

	# Réinitialiser les stats
	for key in run_stats:
		run_stats[key] = 0

	# Créer l'équipe de départ
	_create_starting_roster()

	seed(run_seed)
	run_started.emit()
	print("[RunManager] Nouvelle run démarrée - Seed: %d, Difficulté: %s" % [run_seed, difficulty])


func _create_starting_roster() -> void:
	"""Crée l'équipe de départ."""
	player_roster.clear()

	# Héros principal (toujours présent)
	player_roster.append({
		"name": "Roland",
		"class": "hero",
		"level": 1,
		"exp": 0,
		"current_hp": -1,  # -1 = utiliser max_hp
		"weapons": ["iron_sword"],
		"stats_resource": "res://resources/data/unit_stats/hero_stats.tres"
	})

	# Mage de support
	player_roster.append({
		"name": "Lilina",
		"class": "mage",
		"level": 1,
		"exp": 0,
		"current_hp": -1,
		"weapons": ["fire_tome"],
		"stats_resource": "res://resources/data/unit_stats/mage_stats.tres"
	})


func advance_to_next_level() -> bool:
	"""Passe au niveau suivant.

	Returns:
		true si un nouveau niveau est disponible
	"""
	current_level += 1
	run_stats.levels_completed = current_level - 1

	if current_level > MAX_LEVELS:
		# Run terminée avec succès!
		end_run(true)
		return false

	level_started.emit(current_level)
	print("[RunManager] Niveau %d démarré" % current_level)
	return true


func complete_level(battle_rewards: Dictionary) -> void:
	"""Termine le niveau actuel et applique les récompenses.

	Args:
		battle_rewards: Récompenses de la bataille
	"""
	# Appliquer les multiplicateurs de difficulté
	var settings: Dictionary = difficulty_settings[current_difficulty]

	# Or
	var gold_reward: int = battle_rewards.get("gold", 0)
	gold_reward = int(gold_reward * settings.gold_multiplier)
	add_gold(gold_reward)

	# EXP
	var exp_reward: int = battle_rewards.get("exp", 0)
	exp_reward = int(exp_reward * settings.exp_multiplier)

	# Mettre à jour les stats
	run_stats.enemies_killed += battle_rewards.get("enemies_killed", 0)
	run_stats.total_damage_dealt += battle_rewards.get("damage_dealt", 0)
	run_stats.total_damage_taken += battle_rewards.get("damage_taken", 0)
	run_stats.critical_hits += battle_rewards.get("critical_hits", 0)
	run_stats.turns_played += battle_rewards.get("turns_played", 0)
	run_stats.exp_gained += exp_reward
	run_stats.gold_earned += gold_reward

	# Objets trouvés
	var items: Array = battle_rewards.get("items", [])
	for item in items:
		collected_items.append(item)
		run_stats.items_found += 1
		item_acquired.emit(item)

	# Boss tué?
	if battle_rewards.get("boss_killed", false):
		run_stats.bosses_killed += 1

	level_completed.emit(current_level, {
		"gold": gold_reward,
		"exp": exp_reward,
		"items": items
	})


func end_run(victory: bool) -> void:
	"""Termine la run.

	Args:
		victory: true si le joueur a gagné
	"""
	run_active = false

	var final_stats := run_stats.duplicate()
	final_stats["victory"] = victory
	final_stats["final_level"] = current_level
	final_stats["final_gold"] = gold
	final_stats["units_lost"] = dead_units.size()
	final_stats["score"] = _calculate_final_score(victory)

	run_ended.emit(victory, final_stats)
	print("[RunManager] Run terminée - Victoire: %s, Score: %d" % [victory, final_stats.score])


func _calculate_final_score(victory: bool) -> int:
	"""Calcule le score final de la run."""
	var score := 0

	# Points de base par niveau complété
	score += run_stats.levels_completed * 500

	# Bonus victoire
	if victory:
		score += 2000

	# Points par ennemi tué
	score += run_stats.enemies_killed * 50

	# Bonus pour les boss
	score += run_stats.bosses_killed * 500

	# Bonus d'efficacité (peu de tours)
	var avg_turns: float = float(run_stats.turns_played) / maxi(run_stats.levels_completed, 1)
	if avg_turns < 10:
		score += 300
	elif avg_turns < 15:
		score += 150

	# Pénalité pour les unités perdues
	score -= dead_units.size() * 200

	# Bonus pour l'or restant
	score += gold / 10

	return maxi(0, score)


# =============================================================================
# GESTION DE L'OR
# =============================================================================

func add_gold(amount: int) -> void:
	"""Ajoute de l'or.

	Args:
		amount: Montant à ajouter
	"""
	gold += amount
	gold_changed.emit(gold)


func spend_gold(amount: int) -> bool:
	"""Dépense de l'or.

	Args:
		amount: Montant à dépenser

	Returns:
		true si la dépense a réussi
	"""
	if gold >= amount:
		gold -= amount
		gold_changed.emit(gold)
		return true
	return false


func can_afford(amount: int) -> bool:
	"""Vérifie si on peut se permettre une dépense."""
	return gold >= amount


# =============================================================================
# GESTION DES UNITÉS
# =============================================================================

func on_unit_died(unit_data: Dictionary) -> void:
	"""Appelé quand une unité joueur meurt.

	Args:
		unit_data: Données de l'unité morte
	"""
	var unit_name: String = unit_data.get("name", "Inconnu")
	dead_units.append(unit_name)

	# Retirer du roster
	for i in range(player_roster.size()):
		if player_roster[i].name == unit_name:
			player_roster.remove_at(i)
			break

	player_unit_died.emit(unit_name)
	print("[RunManager] Unité perdue: %s (Permadeath)" % unit_name)

	# Vérifier si toutes les unités sont mortes
	if player_roster.is_empty():
		end_run(false)


func update_unit_after_battle(unit_name: String, new_hp: int, new_exp: int, new_level: int) -> void:
	"""Met à jour les données d'une unité après une bataille.

	Args:
		unit_name: Nom de l'unité
		new_hp: HP actuels
		new_exp: EXP actuels
		new_level: Niveau actuel
	"""
	for i in range(player_roster.size()):
		if player_roster[i].name == unit_name:
			player_roster[i].current_hp = new_hp
			player_roster[i].exp = new_exp
			player_roster[i].level = new_level
			break


func add_weapon_to_unit(unit_name: String, weapon_id: String) -> bool:
	"""Ajoute une arme à une unité.

	Args:
		unit_name: Nom de l'unité
		weapon_id: ID de l'arme

	Returns:
		true si ajouté avec succès
	"""
	for i in range(player_roster.size()):
		if player_roster[i].name == unit_name:
			var weapons: Array = player_roster[i].weapons
			if weapons.size() < 5:  # Max 5 armes
				weapons.append(weapon_id)
				return true
	return false


func recruit_unit(unit_data: Dictionary) -> bool:
	"""Recrute une nouvelle unité.

	Args:
		unit_data: Données de l'unité

	Returns:
		true si recruté avec succès
	"""
	if player_roster.size() >= 6:  # Max 6 unités
		return false

	player_roster.append(unit_data)
	return true


# =============================================================================
# GÉNÉRATION DE NIVEAU
# =============================================================================

func get_level_config() -> Dictionary:
	"""Retourne la configuration du niveau actuel.

	Returns:
		Dictionnaire avec les paramètres du niveau
	"""
	var settings: Dictionary = difficulty_settings[current_difficulty]

	# Nombre d'ennemis basé sur le niveau
	var enemy_count := BASE_ENEMY_COUNT + (current_level - 1) * ENEMIES_PER_LEVEL
	enemy_count = mini(enemy_count, 8)  # Max 8 ennemis

	# Boss tous les N niveaux
	var has_boss := (current_level % BOSS_EVERY_N_LEVELS == 0)

	# Types d'ennemis disponibles selon le niveau
	var enemy_types := _get_available_enemy_types()

	# Template de carte
	var map_template := _get_map_template()

	return {
		"level_number": current_level,
		"enemy_count": enemy_count,
		"has_boss": has_boss,
		"enemy_types": enemy_types,
		"map_template": map_template,
		"hp_multiplier": settings.enemy_hp_multiplier,
		"damage_multiplier": settings.enemy_damage_multiplier,
		"gold_reward": _calculate_gold_reward(),
		"seed": run_seed + current_level
	}


func _get_available_enemy_types() -> Array[String]:
	"""Retourne les types d'ennemis disponibles pour ce niveau."""
	var types: Array[String] = ["goblin"]  # Toujours des gobelins

	if current_level >= 2:
		types.append("archer")

	if current_level >= 3:
		types.append("cavalier")

	if current_level >= 4:
		types.append("knight")

	if current_level >= 5:
		types.append("mage")

	if current_level >= 6:
		types.append("thief")

	if current_level >= 7:
		types.append("pegasus")

	return types


func _get_map_template() -> int:
	"""Retourne le template de carte pour ce niveau."""
	# Alterner entre différents templates
	var templates := [
		MapGenerator.MapTemplate.RANDOM,
		MapGenerator.MapTemplate.OPEN_FIELD,
		MapGenerator.MapTemplate.FOREST_PATH,
		MapGenerator.MapTemplate.RUINS,
		MapGenerator.MapTemplate.DUNGEON,
		MapGenerator.MapTemplate.CAVE,
		MapGenerator.MapTemplate.CASTLE
	]

	# Utiliser le seed + niveau pour choisir
	seed(run_seed + current_level * 100)
	var index := randi() % templates.size()

	# Le dernier niveau est toujours un château (boss final)
	if current_level == MAX_LEVELS:
		return MapGenerator.MapTemplate.CASTLE

	return templates[index]


func _calculate_gold_reward() -> int:
	"""Calcule la récompense en or pour ce niveau."""
	var base_gold := 50 + current_level * 25

	# Bonus pour les niveaux avec boss
	if current_level % BOSS_EVERY_N_LEVELS == 0:
		base_gold += 100

	return base_gold


# =============================================================================
# BOUTIQUE ENTRE NIVEAUX
# =============================================================================

func get_shop_items() -> Array[Dictionary]:
	"""Retourne les objets disponibles à la boutique.

	Returns:
		Array d'objets avec prix
	"""
	var items: Array[Dictionary] = []

	# Armes de base toujours disponibles
	items.append({
		"type": "weapon",
		"id": "iron_sword",
		"name": "Épée de Fer",
		"price": 50
	})
	items.append({
		"type": "weapon",
		"id": "iron_lance",
		"name": "Lance de Fer",
		"price": 50
	})
	items.append({
		"type": "weapon",
		"id": "iron_axe",
		"name": "Hache de Fer",
		"price": 50
	})
	items.append({
		"type": "weapon",
		"id": "iron_bow",
		"name": "Arc de Fer",
		"price": 60
	})
	items.append({
		"type": "weapon",
		"id": "fire_tome",
		"name": "Tome de Feu",
		"price": 70
	})

	# Armes avancées selon le niveau
	if current_level >= 3:
		items.append({
			"type": "weapon",
			"id": "steel_sword",
			"name": "Épée d'Acier",
			"price": 120
		})
		items.append({
			"type": "weapon",
			"id": "steel_lance",
			"name": "Lance d'Acier",
			"price": 120
		})

	if current_level >= 5:
		items.append({
			"type": "weapon",
			"id": "killer_sword",
			"name": "Lame Tueuse",
			"price": 200
		})
		items.append({
			"type": "weapon",
			"id": "javelin",
			"name": "Javelot",
			"price": 150
		})

	# Objets de soin
	items.append({
		"type": "consumable",
		"id": "vulnerary",
		"name": "Vulnéraire",
		"description": "Restaure 10 HP",
		"price": 30
	})

	if current_level >= 4:
		items.append({
			"type": "consumable",
			"id": "elixir",
			"name": "Élixir",
			"description": "Restaure tous les HP",
			"price": 100
		})

	return items


func purchase_item(item_id: String, price: int) -> bool:
	"""Achète un objet à la boutique.

	Args:
		item_id: ID de l'objet
		price: Prix

	Returns:
		true si l'achat a réussi
	"""
	if not spend_gold(price):
		return false

	print("[RunManager] Objet acheté: %s pour %d or" % [item_id, price])
	return true


# =============================================================================
# SAUVEGARDE / CHARGEMENT
# =============================================================================

func to_save_data() -> Dictionary:
	"""Convertit l'état en données de sauvegarde."""
	return {
		"run_active": run_active,
		"current_level": current_level,
		"run_seed": run_seed,
		"gold": gold,
		"current_difficulty": current_difficulty,
		"player_roster": player_roster.duplicate(true),
		"dead_units": dead_units.duplicate(),
		"collected_items": [],  # TODO: sérialiser les items
		"run_stats": run_stats.duplicate()
	}


func from_save_data(data: Dictionary) -> void:
	"""Charge l'état depuis des données de sauvegarde."""
	run_active = data.get("run_active", false)
	current_level = data.get("current_level", 0)
	run_seed = data.get("run_seed", 0)
	gold = data.get("gold", 0)
	current_difficulty = data.get("current_difficulty", "normal")
	player_roster = data.get("player_roster", [])
	dead_units = data.get("dead_units", [])
	run_stats = data.get("run_stats", run_stats)
