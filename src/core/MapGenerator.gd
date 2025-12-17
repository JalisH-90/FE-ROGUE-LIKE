class_name MapGenerator
extends RefCounted
## MapGenerator.gd - Générateur de cartes procédurales
##
## Génère des cartes tactiques variées avec obstacles, terrains spéciaux,
## et placement stratégique des unités.

# =============================================================================
# ÉNUMÉRATIONS
# =============================================================================
## Types de terrains possibles
enum TerrainType {
	GROUND = 0,   # Sol normal
	WALL = 1,     # Mur/obstacle infranchissable
	FOREST = 2,   # Forêt (bonus défense)
	WATER = 3,    # Eau (infranchissable sauf volants)
	MOUNTAIN = 4, # Montagne (infranchissable sauf volants)
	FORT = 5,     # Fort (bonus défense + régénération)
	VILLAGE = 6,  # Village (peut être visité)
	CHEST = 7,    # Coffre (peut être ouvert)
	BRIDGE = 8,   # Pont (traversable)
	STAIRS = 9    # Escaliers (sortie/entrée)
}

## Templates de génération
enum MapTemplate {
	RANDOM,        # Purement aléatoire
	DUNGEON,       # Donjon avec couloirs
	OPEN_FIELD,    # Champ ouvert avec peu d'obstacles
	FOREST_PATH,   # Chemin à travers une forêt
	CASTLE,        # Intérieur de château
	CAVE,          # Grotte avec chemins tortueux
	RUINS          # Ruines avec murs détruits
}

# =============================================================================
# CONFIGURATION
# =============================================================================
## Taille de la carte
var map_width: int = 16
var map_height: int = 12

## Densité des obstacles (0.0 à 1.0)
var obstacle_density: float = 0.15

## Seed pour la génération (0 = aléatoire)
var generation_seed: int = 0

## Nombre minimum de cases entre spawn joueur et ennemi
var min_spawn_distance: int = 6

## Template utilisé
var template: MapTemplate = MapTemplate.RANDOM

# =============================================================================
# RÉSULTATS
# =============================================================================
## Grille de terrain générée
var terrain_grid: Array = []  # Array[Array[TerrainType]]

## Positions de spawn joueur
var player_spawn_positions: Array[Vector2i] = []

## Positions de spawn ennemi
var enemy_spawn_positions: Array[Vector2i] = []

## Positions des objets spéciaux (coffres, villages)
var special_positions: Dictionary = {}

# =============================================================================
# GÉNÉRATION PRINCIPALE
# =============================================================================

func generate(width: int = 16, height: int = 12, seed_value: int = 0) -> Dictionary:
	"""Génère une nouvelle carte.

	Args:
		width: Largeur de la carte
		height: Hauteur de la carte
		seed_value: Seed (0 = aléatoire)

	Returns:
		Dictionnaire avec terrain_grid, player_spawns, enemy_spawns
	"""
	map_width = width
	map_height = height

	# Initialiser le seed
	if seed_value == 0:
		generation_seed = randi()
	else:
		generation_seed = seed_value
	seed(generation_seed)

	print("[MapGenerator] Génération avec seed: %d" % generation_seed)

	# Initialiser la grille vide
	_initialize_grid()

	# Générer selon le template
	match template:
		MapTemplate.RANDOM:
			_generate_random()
		MapTemplate.DUNGEON:
			_generate_dungeon()
		MapTemplate.OPEN_FIELD:
			_generate_open_field()
		MapTemplate.FOREST_PATH:
			_generate_forest_path()
		MapTemplate.CASTLE:
			_generate_castle()
		MapTemplate.CAVE:
			_generate_cave()
		MapTemplate.RUINS:
			_generate_ruins()

	# Placer les zones de spawn
	_generate_spawn_zones()

	# Valider la connectivité
	if not _validate_connectivity():
		print("[MapGenerator] Carte invalide, régénération...")
		return generate(width, height, 0)  # Régénérer avec un nouveau seed

	return {
		"terrain": terrain_grid,
		"player_spawns": player_spawn_positions,
		"enemy_spawns": enemy_spawn_positions,
		"special": special_positions,
		"seed": generation_seed
	}


func _initialize_grid() -> void:
	"""Initialise la grille avec du sol."""
	terrain_grid.clear()
	for y in range(map_height):
		var row: Array = []
		for x in range(map_width):
			row.append(TerrainType.GROUND)
		terrain_grid.append(row)


# =============================================================================
# TEMPLATES DE GÉNÉRATION
# =============================================================================

func _generate_random() -> void:
	"""Génère une carte aléatoire avec obstacles dispersés."""
	var num_obstacles := int(map_width * map_height * obstacle_density)

	for i in range(num_obstacles):
		var x := randi_range(1, map_width - 2)
		var y := randi_range(1, map_height - 2)

		# Choisir un type d'obstacle
		var obstacle_type: TerrainType
		var roll := randf()
		if roll < 0.6:
			obstacle_type = TerrainType.WALL
		elif roll < 0.8:
			obstacle_type = TerrainType.FOREST
		else:
			obstacle_type = TerrainType.WATER

		terrain_grid[y][x] = obstacle_type

	# Ajouter quelques clusters d'obstacles
	_add_obstacle_clusters(3, 4)


func _generate_dungeon() -> void:
	"""Génère un donjon avec des couloirs et des salles."""
	# Remplir de murs
	for y in range(map_height):
		for x in range(map_width):
			terrain_grid[y][x] = TerrainType.WALL

	# Créer des salles
	var rooms: Array[Rect2i] = []
	var num_rooms := randi_range(4, 6)

	for i in range(num_rooms):
		var room_width := randi_range(3, 5)
		var room_height := randi_range(3, 4)
		var room_x := randi_range(1, map_width - room_width - 1)
		var room_y := randi_range(1, map_height - room_height - 1)

		var room := Rect2i(room_x, room_y, room_width, room_height)

		# Vérifier le chevauchement
		var overlaps := false
		for other_room in rooms:
			if room.intersects(other_room.grow(1)):
				overlaps = true
				break

		if not overlaps:
			rooms.append(room)
			_carve_room(room)

	# Connecter les salles avec des couloirs
	for i in range(rooms.size() - 1):
		_carve_corridor(rooms[i].get_center(), rooms[i + 1].get_center())

	# Ajouter des objets spéciaux
	if rooms.size() > 0:
		var chest_room := rooms[randi() % rooms.size()]
		var chest_pos := Vector2i(
			chest_room.position.x + randi_range(0, chest_room.size.x - 1),
			chest_room.position.y + randi_range(0, chest_room.size.y - 1)
		)
		special_positions["chest"] = chest_pos


func _generate_open_field() -> void:
	"""Génère un champ ouvert avec peu d'obstacles."""
	obstacle_density = 0.08

	# Quelques arbres dispersés
	var num_trees := int(map_width * map_height * 0.05)
	for i in range(num_trees):
		var x := randi_range(1, map_width - 2)
		var y := randi_range(1, map_height - 2)
		terrain_grid[y][x] = TerrainType.FOREST

	# Un ou deux rochers
	for i in range(randi_range(1, 3)):
		var x := randi_range(3, map_width - 4)
		var y := randi_range(2, map_height - 3)
		terrain_grid[y][x] = TerrainType.WALL

	# Peut-être une rivière
	if randf() < 0.5:
		_create_river()


func _generate_forest_path() -> void:
	"""Génère un chemin à travers une forêt."""
	# Remplir de forêt
	for y in range(map_height):
		for x in range(map_width):
			terrain_grid[y][x] = TerrainType.FOREST

	# Créer un chemin sinueux
	var path_y := map_height / 2
	for x in range(map_width):
		# Le chemin peut monter ou descendre
		path_y += randi_range(-1, 1)
		path_y = clampi(path_y, 1, map_height - 2)

		# Largeur du chemin (2-3 cases)
		for dy in range(-1, 2):
			var y := path_y + dy
			if y >= 0 and y < map_height:
				terrain_grid[y][x] = TerrainType.GROUND

	# Quelques clairières
	for i in range(randi_range(2, 4)):
		var cx := randi_range(3, map_width - 4)
		var cy := randi_range(2, map_height - 3)
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var x := cx + dx
				var y := cy + dy
				if x >= 0 and x < map_width and y >= 0 and y < map_height:
					terrain_grid[y][x] = TerrainType.GROUND


func _generate_castle() -> void:
	"""Génère l'intérieur d'un château."""
	# Bordures en mur
	for x in range(map_width):
		terrain_grid[0][x] = TerrainType.WALL
		terrain_grid[map_height - 1][x] = TerrainType.WALL
	for y in range(map_height):
		terrain_grid[y][0] = TerrainType.WALL
		terrain_grid[y][map_width - 1] = TerrainType.WALL

	# Piliers symétriques
	var pillar_positions: Array[Vector2i] = [
		Vector2i(4, 3), Vector2i(4, 8),
		Vector2i(11, 3), Vector2i(11, 8)
	]
	for pos in pillar_positions:
		if pos.x < map_width and pos.y < map_height:
			terrain_grid[pos.y][pos.x] = TerrainType.WALL

	# Trône ou point d'intérêt au fond
	var throne_x := map_width - 3
	var throne_y := map_height / 2
	special_positions["throne"] = Vector2i(throne_x, throne_y)

	# Entrée
	special_positions["entrance"] = Vector2i(1, map_height / 2)


func _generate_cave() -> void:
	"""Génère une grotte avec des chemins tortueux."""
	# Algorithme de cellular automata
	# Remplir aléatoirement
	for y in range(map_height):
		for x in range(map_width):
			if randf() < 0.45:
				terrain_grid[y][x] = TerrainType.WALL

	# Laisser les bords comme murs
	for x in range(map_width):
		terrain_grid[0][x] = TerrainType.WALL
		terrain_grid[map_height - 1][x] = TerrainType.WALL
	for y in range(map_height):
		terrain_grid[y][0] = TerrainType.WALL
		terrain_grid[y][map_width - 1] = TerrainType.WALL

	# Plusieurs itérations de lissage
	for iteration in range(4):
		var new_grid: Array = []
		for y in range(map_height):
			var row: Array = []
			for x in range(map_width):
				var walls := _count_adjacent_walls(x, y)
				if walls > 4:
					row.append(TerrainType.WALL)
				elif walls < 4:
					row.append(TerrainType.GROUND)
				else:
					row.append(terrain_grid[y][x])
			new_grid.append(row)
		terrain_grid = new_grid


func _generate_ruins() -> void:
	"""Génère des ruines avec des murs partiellement détruits."""
	# Structure de base (grille)
	for y in range(0, map_height, 4):
		for x in range(map_width):
			terrain_grid[y][x] = TerrainType.WALL
	for x in range(0, map_width, 4):
		for y in range(map_height):
			terrain_grid[y][x] = TerrainType.WALL

	# Détruire aléatoirement des sections
	for y in range(map_height):
		for x in range(map_width):
			if terrain_grid[y][x] == TerrainType.WALL:
				if randf() < 0.4:
					terrain_grid[y][x] = TerrainType.GROUND

	# Ajouter de la végétation
	for i in range(randi_range(3, 6)):
		var x := randi_range(1, map_width - 2)
		var y := randi_range(1, map_height - 2)
		if terrain_grid[y][x] == TerrainType.GROUND:
			terrain_grid[y][x] = TerrainType.FOREST


# =============================================================================
# UTILITAIRES DE GÉNÉRATION
# =============================================================================

func _add_obstacle_clusters(num_clusters: int, max_size: int) -> void:
	"""Ajoute des groupes d'obstacles."""
	for i in range(num_clusters):
		var cx := randi_range(2, map_width - 3)
		var cy := randi_range(2, map_height - 3)
		var size := randi_range(2, max_size)

		for j in range(size):
			var dx := randi_range(-1, 1)
			var dy := randi_range(-1, 1)
			var x := clampi(cx + dx, 1, map_width - 2)
			var y := clampi(cy + dy, 1, map_height - 2)
			terrain_grid[y][x] = TerrainType.WALL


func _carve_room(room: Rect2i) -> void:
	"""Creuse une salle dans le donjon."""
	for y in range(room.position.y, room.position.y + room.size.y):
		for x in range(room.position.x, room.position.x + room.size.x):
			if x >= 0 and x < map_width and y >= 0 and y < map_height:
				terrain_grid[y][x] = TerrainType.GROUND


func _carve_corridor(from: Vector2i, to: Vector2i) -> void:
	"""Creuse un couloir entre deux points."""
	var x := from.x
	var y := from.y

	# D'abord horizontal
	while x != to.x:
		if x >= 0 and x < map_width and y >= 0 and y < map_height:
			terrain_grid[y][x] = TerrainType.GROUND
		x += 1 if x < to.x else -1

	# Puis vertical
	while y != to.y:
		if x >= 0 and x < map_width and y >= 0 and y < map_height:
			terrain_grid[y][x] = TerrainType.GROUND
		y += 1 if y < to.y else -1


func _create_river() -> void:
	"""Crée une rivière traversant la carte."""
	var river_x := randi_range(map_width / 3, 2 * map_width / 3)

	for y in range(map_height):
		river_x += randi_range(-1, 1)
		river_x = clampi(river_x, 1, map_width - 2)
		terrain_grid[y][river_x] = TerrainType.WATER

		# Pont aléatoire
		if y == map_height / 2:
			terrain_grid[y][river_x] = TerrainType.BRIDGE


func _count_adjacent_walls(x: int, y: int) -> int:
	"""Compte les murs adjacents (pour cellular automata)."""
	var count := 0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var nx := x + dx
			var ny := y + dy
			if nx < 0 or nx >= map_width or ny < 0 or ny >= map_height:
				count += 1
			elif terrain_grid[ny][nx] == TerrainType.WALL:
				count += 1
	return count


# =============================================================================
# ZONES DE SPAWN
# =============================================================================

func _generate_spawn_zones() -> void:
	"""Génère les zones de spawn pour joueurs et ennemis."""
	player_spawn_positions.clear()
	enemy_spawn_positions.clear()

	# Joueurs à gauche
	for y in range(2, map_height - 2):
		for x in range(1, 4):
			if terrain_grid[y][x] == TerrainType.GROUND:
				player_spawn_positions.append(Vector2i(x, y))

	# Ennemis à droite
	for y in range(2, map_height - 2):
		for x in range(map_width - 4, map_width - 1):
			if terrain_grid[y][x] == TerrainType.GROUND:
				enemy_spawn_positions.append(Vector2i(x, y))

	# S'assurer d'avoir assez de spawns
	if player_spawn_positions.size() < 2:
		_ensure_spawn_area(1, map_height / 2, player_spawn_positions)
	if enemy_spawn_positions.size() < 2:
		_ensure_spawn_area(map_width - 3, map_height / 2, enemy_spawn_positions)


func _ensure_spawn_area(x: int, y: int, positions: Array[Vector2i]) -> void:
	"""S'assure qu'une zone de spawn existe."""
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var nx := x + dx
			var ny := y + dy
			if nx >= 0 and nx < map_width and ny >= 0 and ny < map_height:
				terrain_grid[ny][nx] = TerrainType.GROUND
				if not positions.has(Vector2i(nx, ny)):
					positions.append(Vector2i(nx, ny))


# =============================================================================
# VALIDATION
# =============================================================================

func _validate_connectivity() -> bool:
	"""Vérifie que les spawns joueur et ennemi sont connectés."""
	if player_spawn_positions.is_empty() or enemy_spawn_positions.is_empty():
		return false

	# Flood fill depuis le premier spawn joueur
	var start := player_spawn_positions[0]
	var reachable: Dictionary = {}
	var queue: Array[Vector2i] = [start]
	reachable[start] = true

	while not queue.is_empty():
		var current: Vector2i = queue.pop_front()

		for dir in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next: Vector2i = current + dir
			if _is_walkable(next) and not reachable.has(next):
				reachable[next] = true
				queue.append(next)

	# Vérifier que tous les spawns ennemis sont atteignables
	for enemy_spawn in enemy_spawn_positions:
		if not reachable.has(enemy_spawn):
			return false

	return true


func _is_walkable(pos: Vector2i) -> bool:
	"""Vérifie si une position est traversable."""
	if pos.x < 0 or pos.x >= map_width or pos.y < 0 or pos.y >= map_height:
		return false

	var terrain: int = terrain_grid[pos.y][pos.x]
	return terrain == TerrainType.GROUND or terrain == TerrainType.FOREST or terrain == TerrainType.BRIDGE or terrain == TerrainType.FORT


# =============================================================================
# UTILITAIRES PUBLICS
# =============================================================================

func get_terrain_at(pos: Vector2i) -> TerrainType:
	"""Retourne le type de terrain à une position."""
	if pos.x < 0 or pos.x >= map_width or pos.y < 0 or pos.y >= map_height:
		return TerrainType.WALL
	return terrain_grid[pos.y][pos.x]


func is_solid(pos: Vector2i) -> bool:
	"""Vérifie si une case est infranchissable."""
	var terrain := get_terrain_at(pos)
	return terrain == TerrainType.WALL or terrain == TerrainType.WATER or terrain == TerrainType.MOUNTAIN


func get_defense_bonus(pos: Vector2i) -> int:
	"""Retourne le bonus de défense du terrain."""
	var terrain := get_terrain_at(pos)
	match terrain:
		TerrainType.FOREST:
			return 1
		TerrainType.FORT:
			return 2
		_:
			return 0


func get_avoid_bonus(pos: Vector2i) -> int:
	"""Retourne le bonus d'esquive du terrain."""
	var terrain := get_terrain_at(pos)
	match terrain:
		TerrainType.FOREST:
			return 20
		TerrainType.FORT:
			return 30
		_:
			return 0


func get_movement_cost(pos: Vector2i) -> int:
	"""Retourne le coût de déplacement du terrain."""
	var terrain := get_terrain_at(pos)
	match terrain:
		TerrainType.FOREST:
			return 2
		TerrainType.WATER, TerrainType.WALL, TerrainType.MOUNTAIN:
			return 999  # Infranchissable
		_:
			return 1
