class_name EnemyAI
extends RefCounted
## EnemyAI.gd - Intelligence artificielle avancée pour les ennemis
##
## Implémente plusieurs comportements IA :
## - Évaluation des menaces
## - Positionnement stratégique
## - Ciblage intelligent
## - Comportements spéciaux par type d'unité

# =============================================================================
# ÉNUMÉRATIONS
# =============================================================================
## Comportements IA disponibles
enum Behavior {
	AGGRESSIVE,    # Attaque toujours le plus proche
	DEFENSIVE,     # Reste à distance, attaque si opportun
	HUNTER,        # Cible les unités faibles
	SUPPORT,       # Reste près des alliés, soigne/buff
	BOSS,          # Comportement de boss (reste en place, attaque à portée)
	RANGED,        # Maintient la distance, attaque de loin
	BERSERKER,     # Attaque l'ennemi le plus dangereux
	TACTICAL       # Utilise le terrain, flanque
}

## Priorités de ciblage
enum TargetPriority {
	CLOSEST,       # Le plus proche
	WEAKEST,       # Le plus faible (HP bas)
	STRONGEST,     # Le plus fort (menace haute)
	HEALER,        # Priorité aux soigneurs
	MAGE,          # Priorité aux mages
	MOST_DAMAGE    # Celui à qui on peut faire le plus de dégâts
}

# =============================================================================
# CONFIGURATION
# =============================================================================
## Comportement par défaut
var default_behavior: Behavior = Behavior.AGGRESSIVE

## Référence au GameBoard
var game_board: GameBoard

## Référence au TurnManager pour accès aux unités
var player_units: Array[Unit] = []
var enemy_units: Array[Unit] = []

# =============================================================================
# STRUCTURE DE DÉCISION
# =============================================================================
class AIDecision:
	var unit: Unit
	var action: String = "wait"  # "move", "attack", "wait", "skill"
	var move_target: Vector2i = Vector2i.ZERO
	var attack_target: Unit = null
	var score: float = 0.0

	func _to_string() -> String:
		return "[AI] %s: %s (score: %.1f)" % [unit.unit_name if unit else "?", action, score]

# =============================================================================
# ÉVALUATION DE MENACE
# =============================================================================

func calculate_threat_level(enemy: Unit, target: Unit) -> float:
	"""Calcule le niveau de menace d'une unité cible.

	Args:
		enemy: L'unité IA qui évalue
		target: L'unité cible à évaluer

	Returns:
		Score de menace (plus élevé = plus dangereux)
	"""
	var threat := 0.0

	# Dégâts potentiels
	if target.equipped_weapon:
		var potential_damage := target.strength + target.equipped_weapon.might - enemy.defense
		threat += maxi(0, potential_damage) * 2

	# Vitesse (chance de double)
	if target.speed - enemy.speed >= 4:
		threat += 15  # Peut doubler

	# HP restants de l'IA (vulnérabilité)
	var hp_percent := float(enemy.current_hp) / float(enemy.max_hp)
	if hp_percent < 0.5:
		threat *= 1.5
	if hp_percent < 0.25:
		threat *= 2.0

	# Proximité
	var distance := enemy.get_distance_to(target.grid_position)
	threat += (10 - mini(distance, 10)) * 1.5

	# Triangle des armes
	if enemy.equipped_weapon and target.equipped_weapon:
		var triangle := CombatCalculator.get_weapon_triangle(
			enemy.equipped_weapon.weapon_type,
			target.equipped_weapon.weapon_type
		)
		if triangle < 0:  # Désavantage
			threat += 10

	# Type d'unité (mages sont dangereux pour les unités faibles en Res)
	if target.magic > target.strength and enemy.resistance < 5:
		threat += 10

	return threat


func calculate_target_value(attacker: Unit, target: Unit) -> float:
	"""Calcule la valeur d'attaquer une cible.

	Args:
		attacker: L'unité qui attaque
		target: La cible potentielle

	Returns:
		Score de valeur (plus élevé = meilleure cible)
	"""
	var value := 0.0

	# Dégâts qu'on peut infliger
	var forecast := attacker.get_combat_forecast(target)
	value += forecast.attacker_damage * 3

	# Chance de tuer
	var can_kill := forecast.attacker_damage >= target.current_hp
	if can_kill:
		value += 50

	# Faible HP = prioritaire
	var target_hp_percent := float(target.current_hp) / float(target.max_hp)
	if target_hp_percent < 0.5:
		value += 20
	if target_hp_percent < 0.25:
		value += 30

	# Triangle des armes favorable
	if attacker.equipped_weapon and target.equipped_weapon:
		var triangle := CombatCalculator.get_weapon_triangle(
			attacker.equipped_weapon.weapon_type,
			target.equipped_weapon.weapon_type
		)
		if triangle > 0:
			value += 15

	# Pénalité si on risque de mourir en contre-attaque
	if forecast.defender_can_counter:
		if forecast.defender_damage >= attacker.current_hp:
			value -= 100  # Très mauvaise idée
		elif forecast.defender_damage > attacker.current_hp / 2:
			value -= 30

	# Bonus si la cible ne peut pas riposter
	if not forecast.defender_can_counter:
		value += 25

	return value


func evaluate_position(unit: Unit, pos: Vector2i) -> float:
	"""Évalue la qualité d'une position.

	Args:
		unit: L'unité à positionner
		pos: Position à évaluer

	Returns:
		Score de position (plus élevé = meilleure position)
	"""
	var score := 0.0

	# Bonus de terrain (défense, esquive) - intégration avec GameBoard
	if game_board:
		var def_bonus := game_board.get_defense_bonus(pos)
		var avoid_bonus := game_board.get_avoid_bonus(pos)
		score += def_bonus * 5  # +5 par point de défense
		score += avoid_bonus * 0.3  # +0.3 par % d'esquive

		# Pénalité pour terrain difficile (forêt = coût 2)
		var move_cost := game_board.get_movement_cost(pos)
		if move_cost > 1:
			score -= (move_cost - 1) * 2

		# Bonus pour terrain de soin (fort)
		if game_board.is_terrain_healing(pos):
			var hp_percent := float(unit.current_hp) / float(unit.max_hp)
			if hp_percent < 0.7:
				score += 15  # Bonus important si blessé

	# Distance aux ennemis
	var min_enemy_dist := 999
	var can_attack_someone := false

	for player in player_units:
		if player.current_hp <= 0:
			continue

		var dist := _manhattan_distance(pos, player.grid_position)
		min_enemy_dist = mini(min_enemy_dist, dist)

		# Vérifier si on peut attaquer depuis cette position
		if unit.equipped_weapon:
			if dist >= unit.attack_range_min and dist <= unit.attack_range_max:
				can_attack_someone = true

	# Score basé sur le comportement
	var behavior := _get_unit_behavior(unit)

	match behavior:
		Behavior.AGGRESSIVE, Behavior.BERSERKER:
			# Veut être proche pour attaquer
			score -= min_enemy_dist * 2
			if can_attack_someone:
				score += 30

		Behavior.RANGED:
			# Veut maintenir une distance de 2
			if min_enemy_dist == 2:
				score += 20
			elif min_enemy_dist < 2:
				score -= 20
			if can_attack_someone:
				score += 25

		Behavior.DEFENSIVE:
			# Préfère rester à distance modérée
			if min_enemy_dist >= 3 and min_enemy_dist <= 5:
				score += 15

		Behavior.BOSS:
			# Ne bouge pas beaucoup, préfère sa position initiale
			score -= _manhattan_distance(pos, unit.grid_position) * 5

		Behavior.TACTICAL:
			# Cherche à flanquer (être adjacent à un allié qui attaque le même ennemi)
			for ally in enemy_units:
				if ally == unit or ally.current_hp <= 0:
					continue
				var ally_dist := _manhattan_distance(pos, ally.grid_position)
				if ally_dist == 1 or ally_dist == 2:
					score += 5  # Bonus pour rester groupé

	# Pénalité pour les positions trop exposées
	var enemies_in_range := 0
	for player in player_units:
		if player.current_hp <= 0:
			continue
		var dist := _manhattan_distance(pos, player.grid_position)
		if dist <= player.movement_range + player.attack_range_max:
			enemies_in_range += 1

	if enemies_in_range > 2:
		score -= enemies_in_range * 10

	return score


# =============================================================================
# DÉCISIONS IA
# =============================================================================

func decide_action(unit: Unit) -> AIDecision:
	"""Détermine la meilleure action pour une unité.

	Args:
		unit: L'unité IA qui doit agir

	Returns:
		AIDecision avec l'action recommandée
	"""
	var decision: AIDecision = AIDecision.new()
	decision.unit = unit

	var behavior := _get_unit_behavior(unit)

	# Récupérer les positions accessibles
	var reachable := unit.get_reachable_cells()

	# Évaluer toutes les options
	var best_score := -999999.0
	var best_move: Vector2i = unit.grid_position
	var best_target: Unit = null
	var best_action := "wait"

	for pos in reachable:
		# Score de la position
		var pos_score := evaluate_position(unit, pos)

		# Vérifier les cibles attaquables depuis cette position
		for player in player_units:
			if player.current_hp <= 0:
				continue

			var dist := _manhattan_distance(pos, player.grid_position)
			if unit.equipped_weapon and dist >= unit.attack_range_min and dist <= unit.attack_range_max:
				# On peut attaquer depuis cette position
				var attack_value := calculate_target_value(unit, player)
				var total_score := pos_score + attack_value

				if total_score > best_score:
					best_score = total_score
					best_move = pos
					best_target = player
					best_action = "attack"

		# Si pas d'attaque possible, évaluer juste le mouvement
		if best_action != "attack" or pos_score > best_score:
			if best_action == "wait" and pos_score > best_score:
				best_score = pos_score
				best_move = pos
				best_action = "move"

	# Finaliser la décision
	decision.move_target = best_move
	decision.attack_target = best_target
	decision.action = best_action
	decision.score = best_score

	# Si le meilleur move est la position actuelle et pas d'attaque, wait
	if best_move == unit.grid_position and best_target == null:
		decision.action = "wait"

	print(decision)
	return decision


func get_best_target(unit: Unit, priority: TargetPriority = TargetPriority.CLOSEST) -> Unit:
	"""Trouve la meilleure cible selon la priorité.

	Args:
		unit: L'unité qui cherche une cible
		priority: Type de priorité

	Returns:
		La meilleure cible ou null
	"""
	var best_target: Unit = null
	var best_value := -999999.0

	for player in player_units:
		if player.current_hp <= 0:
			continue

		var value := 0.0
		var dist := unit.get_distance_to(player.grid_position)

		match priority:
			TargetPriority.CLOSEST:
				value = -dist

			TargetPriority.WEAKEST:
				value = -player.current_hp

			TargetPriority.STRONGEST:
				value = calculate_threat_level(unit, player)

			TargetPriority.HEALER:
				if player.base_stats and player.base_stats.unit_class == UnitStats.UnitClass.HEALER:
					value = 100
				value -= dist

			TargetPriority.MAGE:
				if player.base_stats and player.base_stats.unit_class == UnitStats.UnitClass.MAGE:
					value = 100
				value -= dist

			TargetPriority.MOST_DAMAGE:
				var forecast := unit.get_combat_forecast(player)
				value = forecast.attacker_damage

		if value > best_value:
			best_value = value
			best_target = player

	return best_target


func find_path_to_target(unit: Unit, target: Unit) -> Array[Vector2i]:
	"""Trouve le meilleur chemin vers une cible.

	Args:
		unit: L'unité qui se déplace
		target: La cible

	Returns:
		Chemin limité par le mouvement de l'unité
	"""
	if not game_board:
		return []

	var full_path := game_board.find_path(unit.grid_position, target.grid_position)

	if full_path.is_empty():
		return []

	# Limiter au mouvement de l'unité
	var limited_path: Array[Vector2i] = []
	for i in range(mini(full_path.size(), unit.movement_range + 1)):
		var cell: Vector2i = full_path[i]
		if i == 0 or game_board.is_cell_walkable(cell):
			limited_path.append(cell)
		else:
			break

	return limited_path


func find_attack_position(unit: Unit, target: Unit) -> Vector2i:
	"""Trouve la meilleure position pour attaquer une cible.

	Args:
		unit: L'unité qui attaque
		target: La cible

	Returns:
		Position d'attaque ou position actuelle si impossible
	"""
	var reachable := unit.get_reachable_cells()
	var best_pos := unit.grid_position
	var best_score := -999999.0

	for pos in reachable:
		var dist := _manhattan_distance(pos, target.grid_position)

		# Vérifier si on peut attaquer depuis cette position
		if not unit.equipped_weapon:
			continue

		if dist < unit.attack_range_min or dist > unit.attack_range_max:
			continue

		# Évaluer cette position
		var score := evaluate_position(unit, pos)

		# Bonus pour être à portée optimale
		if dist == unit.attack_range_max:
			score += 10  # Préférer la distance max pour éviter les contre-attaques

		if score > best_score:
			best_score = score
			best_pos = pos

	return best_pos


# =============================================================================
# COMPORTEMENTS SPÉCIAUX
# =============================================================================

func _get_unit_behavior(unit: Unit) -> Behavior:
	"""Détermine le comportement d'une unité selon son type."""
	if unit.is_boss:
		return Behavior.BOSS

	if unit.equipped_weapon:
		# Unités à distance
		if unit.equipped_weapon.weapon_type == WeaponData.WeaponType.BOW:
			return Behavior.RANGED
		if unit.equipped_weapon.weapon_type == WeaponData.WeaponType.MAGIC:
			if unit.magic > unit.strength:
				return Behavior.RANGED

		# Unités de mêlée
		if unit.equipped_weapon.weapon_type == WeaponData.WeaponType.AXE:
			return Behavior.BERSERKER

	if unit.base_stats:
		match unit.base_stats.unit_class:
			UnitStats.UnitClass.HEALER:
				return Behavior.SUPPORT
			UnitStats.UnitClass.CAVALRY:
				return Behavior.AGGRESSIVE
			UnitStats.UnitClass.ARMORED:
				return Behavior.DEFENSIVE
			UnitStats.UnitClass.FLYING:
				return Behavior.TACTICAL

	return default_behavior


func should_retreat(unit: Unit) -> bool:
	"""Détermine si l'unité devrait se replier.

	Args:
		unit: L'unité à évaluer

	Returns:
		true si l'unité devrait fuir
	"""
	var hp_percent := float(unit.current_hp) / float(unit.max_hp)

	# Boss ne fuit jamais
	if unit.is_boss:
		return false

	# HP critique
	if hp_percent < 0.25:
		# Calculer les menaces proches
		for player in player_units:
			if player.current_hp <= 0:
				continue
			var dist := unit.get_distance_to(player.grid_position)
			if dist <= player.movement_range + player.attack_range_max:
				return true

	return false


func find_retreat_position(unit: Unit) -> Vector2i:
	"""Trouve une position de repli.

	Args:
		unit: L'unité qui fuit

	Returns:
		Position de repli
	"""
	var reachable := unit.get_reachable_cells()
	var best_pos := unit.grid_position
	var max_safety := -999999.0

	for pos in reachable:
		var safety := 0.0

		# Calculer la distance minimale aux ennemis
		for player in player_units:
			if player.current_hp <= 0:
				continue
			var dist := _manhattan_distance(pos, player.grid_position)
			safety += dist

		# Bonus pour être près des alliés
		for ally in enemy_units:
			if ally == unit or ally.current_hp <= 0:
				continue
			var dist := _manhattan_distance(pos, ally.grid_position)
			if dist <= 3:
				safety += 5

		if safety > max_safety:
			max_safety = safety
			best_pos = pos

	return best_pos


# =============================================================================
# UTILITAIRES
# =============================================================================

func _manhattan_distance(a: Vector2i, b: Vector2i) -> int:
	"""Calcule la distance de Manhattan entre deux points."""
	return absi(a.x - b.x) + absi(a.y - b.y)


func update_unit_lists(players: Array[Unit], enemies: Array[Unit]) -> void:
	"""Met à jour les listes d'unités.

	Args:
		players: Liste des unités joueur
		enemies: Liste des unités ennemies
	"""
	player_units = players
	enemy_units = enemies
