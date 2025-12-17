class_name GameBoard
extends Node2D
## GameBoard.gd - Gère la grille de jeu, le pathfinding et les obstacles
##
## Ce script est le coeur du système de déplacement. Il utilise:
## - TileMapLayer pour l'affichage visuel de la grille
## - AStarGrid2D pour le calcul des chemins (pathfinding)

# =============================================================================
# SIGNAUX
# =============================================================================
## Émis quand une case est cliquée
signal cell_clicked(cell: Vector2i)
## Émis quand le survol d'une case change
signal cell_hovered(cell: Vector2i)

# =============================================================================
# CONSTANTES
# =============================================================================
## Taille d'une case en pixels (32x32 pour des sprites plus détaillés)
const CELL_SIZE: Vector2i = Vector2i(32, 32)

## IDs des tuiles dans le TileSet (correspondant au MapGenerator.TerrainType)
enum TileType {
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

# =============================================================================
# VARIABLES EXPORTÉES
# =============================================================================
## Dimensions de la grille en nombre de cases
@export var grid_size: Vector2i = Vector2i(16, 12)

# =============================================================================
# RÉFÉRENCES AUX NOEUDS
# =============================================================================
## Référence au TileMapLayer pour le terrain
@onready var terrain_layer: TileMapLayer = $TerrainLayer
## Référence au TileMapLayer pour la surbrillance (overlay)
@onready var overlay_layer: TileMapLayer = $OverlayLayer

# =============================================================================
# VARIABLES INTERNES
# =============================================================================
## Instance de AStarGrid2D pour le pathfinding
var _astar: AStarGrid2D
## Dictionnaire des unités présentes sur le plateau {Vector2i: Unit}
var _units: Dictionary = {}
## Grille de terrain stockant le type de chaque case
var _terrain_grid: Array = []
## Référence au MapGenerator pour les bonus de terrain
var _map_generator: MapGenerator = null

# =============================================================================
# MÉTHODES GODOT
# =============================================================================

func _ready() -> void:
	"""Initialisation du plateau de jeu."""
	# Créer et assigner le TileSet programmatiquement
	_create_tileset()
	_setup_astar()
	# Initialiser la grille avec du sol par défaut
	_initialize_default_terrain()


func _input(event: InputEvent) -> void:
	"""Gestion des entrées pour détecter les clics sur la grille."""
	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var cell := get_cell_at_position(get_global_mouse_position())
			if is_within_bounds(cell):
				cell_clicked.emit(cell)

	elif event is InputEventMouseMotion:
		var cell := get_cell_at_position(get_global_mouse_position())
		if is_within_bounds(cell):
			cell_hovered.emit(cell)

# =============================================================================
# CRÉATION DU TILESET
# =============================================================================

func _create_tileset() -> void:
	"""Crée un TileSet programmatiquement pour le terrain et l'overlay."""
	var tileset := TileSet.new()
	tileset.tile_size = CELL_SIZE

	# Créer une image pour contenir toutes les tuiles (10 terrains + 4 overlays)
	# Ligne 0-2: Terrains (10 types sur 2 lignes + 4 overlay)
	var image: Image = Image.create(80, 32, false, Image.FORMAT_RGBA8)

	# === TUILES DE TERRAIN (ligne 0) ===

	# Sol (0,0) - Vert foncé avec bordure
	_draw_tile(image, 0, 0, Color(0.18, 0.32, 0.18), Color(0.12, 0.22, 0.12))

	# Mur (1,0) - Gris avec bordure foncée
	_draw_tile(image, 1, 0, Color(0.35, 0.35, 0.4), Color(0.2, 0.2, 0.25))

	# Forêt (2,0) - Vert plus foncé avec motif
	_draw_forest_tile(image, 2, 0)

	# Eau (3,0) - Bleu animé
	_draw_tile(image, 3, 0, Color(0.2, 0.4, 0.7), Color(0.15, 0.3, 0.55))

	# Montagne (4,0) - Marron/gris rocheux
	_draw_mountain_tile(image, 4, 0)

	# === TUILES DE TERRAIN (suite) ===

	# Fort (0,1) - Pierre avec drapeau
	_draw_fort_tile(image, 0, 1)

	# Village (1,1) - Maison simple
	_draw_village_tile(image, 1, 1)

	# Coffre (2,1) - Coffre au trésor
	_draw_chest_tile(image, 2, 1)

	# Pont (3,1) - Bois sur eau
	_draw_bridge_tile(image, 3, 1)

	# Escaliers (4,1) - Escaliers vers le bas
	_draw_stairs_tile(image, 4, 1)

	# Créer la texture
	var texture: ImageTexture = ImageTexture.create_from_image(image)

	# Créer la source atlas pour le terrain
	var terrain_source := TileSetAtlasSource.new()
	terrain_source.texture = texture
	terrain_source.texture_region_size = CELL_SIZE

	# Créer les tuiles de terrain (5x2 = 10 tuiles)
	for x in range(5):
		for y in range(2):
			terrain_source.create_tile(Vector2i(x, y))

	tileset.add_source(terrain_source, 0)

	# === Créer un atlas séparé pour les overlays (style FEH) ===
	var overlay_image: Image = Image.create(128, 32, false, Image.FORMAT_RGBA8)

	# Overlay bleu (0,0) - Déplacement possible (style FEH)
	_draw_feh_overlay_tile(overlay_image, 0, 0, Color(0.2, 0.6, 1.0, 0.5), Color(0.3, 0.7, 1.0, 0.8))

	# Overlay rouge (1,0) - Zone d'attaque (style FEH)
	_draw_feh_overlay_tile(overlay_image, 1, 0, Color(1.0, 0.25, 0.25, 0.5), Color(1.0, 0.4, 0.4, 0.8))

	# Overlay vert (2,0) - Case sélectionnée
	_draw_feh_overlay_tile(overlay_image, 2, 0, Color(0.2, 1.0, 0.4, 0.6), Color(0.4, 1.0, 0.5, 0.9))

	# Overlay jaune (3,0) - Curseur / Cible
	_draw_feh_overlay_tile(overlay_image, 3, 0, Color(1.0, 0.85, 0.2, 0.5), Color(1.0, 0.9, 0.3, 0.9))

	var overlay_texture: ImageTexture = ImageTexture.create_from_image(overlay_image)
	var overlay_source := TileSetAtlasSource.new()
	overlay_source.texture = overlay_texture
	overlay_source.texture_region_size = CELL_SIZE

	for x in range(4):
		overlay_source.create_tile(Vector2i(x, 0))

	tileset.add_source(overlay_source, 1)

	# Assigner aux layers
	if terrain_layer:
		terrain_layer.tile_set = tileset
	if overlay_layer:
		overlay_layer.tile_set = tileset

	print("[GameBoard] TileSet créé programmatiquement avec %d types de terrain" % TileType.size())


func _draw_tile(image: Image, tile_x: int, tile_y: int, fill_color: Color, border_color: Color) -> void:
	"""Dessine une tuile avec une couleur de remplissage et une bordure."""
	var start_x: int = tile_x * CELL_SIZE.x
	var start_y: int = tile_y * CELL_SIZE.y

	for x in range(CELL_SIZE.x):
		for y in range(CELL_SIZE.y):
			var px: int = start_x + x
			var py: int = start_y + y

			# Bordure de 1 pixel
			if x == 0 or y == 0 or x == CELL_SIZE.x - 1 or y == CELL_SIZE.y - 1:
				image.set_pixel(px, py, border_color)
			else:
				image.set_pixel(px, py, fill_color)


func _draw_overlay_tile(image: Image, tile_x: int, tile_y: int, color: Color) -> void:
	"""Dessine une tuile d'overlay semi-transparente avec bordure."""
	var start_x: int = tile_x * CELL_SIZE.x
	var start_y: int = tile_y * CELL_SIZE.y
	var border_color := Color(color.r, color.g, color.b, minf(color.a + 0.3, 1.0))

	for x in range(CELL_SIZE.x):
		for y in range(CELL_SIZE.y):
			var px: int = start_x + x
			var py: int = start_y + y

			# Bordure de 1 pixel plus visible
			if x == 0 or y == 0 or x == CELL_SIZE.x - 1 or y == CELL_SIZE.y - 1:
				image.set_pixel(px, py, border_color)
			else:
				image.set_pixel(px, py, color)


func _draw_feh_overlay_tile(image: Image, tile_x: int, tile_y: int, fill_color: Color, border_color: Color) -> void:
	"""Dessine une tuile d'overlay style Fire Emblem Heroes avec dégradé et bordure épaisse."""
	var start_x: int = tile_x * CELL_SIZE.x
	var start_y: int = tile_y * CELL_SIZE.y
	var inner_border := 2  # Bordure plus épaisse

	for x in range(CELL_SIZE.x):
		for y in range(CELL_SIZE.y):
			var px: int = start_x + x
			var py: int = start_y + y

			# Distance du bord
			var dist_from_edge := mini(mini(x, CELL_SIZE.x - 1 - x), mini(y, CELL_SIZE.y - 1 - y))

			if dist_from_edge < inner_border:
				# Bordure épaisse avec effet glow
				var alpha_mult := 1.0 - (float(dist_from_edge) / float(inner_border)) * 0.3
				var glow_color := Color(border_color.r, border_color.g, border_color.b, border_color.a * alpha_mult)
				image.set_pixel(px, py, glow_color)
			else:
				# Intérieur avec léger dégradé diagonal (effet FEH)
				var gradient := (float(x + y) / float(CELL_SIZE.x + CELL_SIZE.y)) * 0.15
				var final_color := Color(
					fill_color.r + gradient * 0.1,
					fill_color.g + gradient * 0.1,
					fill_color.b + gradient * 0.1,
					fill_color.a
				)
				image.set_pixel(px, py, final_color)


func _draw_forest_tile(image: Image, tile_x: int, tile_y: int) -> void:
	"""Dessine une tuile de forêt avec des arbres stylisés."""
	var start_x: int = tile_x * CELL_SIZE.x
	var start_y: int = tile_y * CELL_SIZE.y
	var ground_color := Color(0.15, 0.28, 0.15)
	var tree_color := Color(0.1, 0.4, 0.15)
	var tree_dark := Color(0.08, 0.3, 0.1)

	for x in range(CELL_SIZE.x):
		for y in range(CELL_SIZE.y):
			var px: int = start_x + x
			var py: int = start_y + y
			# Motif d'arbre simple
			if (x >= 4 and x <= 11 and y >= 2 and y <= 9):
				if (x + y) % 3 == 0:
					image.set_pixel(px, py, tree_dark)
				else:
					image.set_pixel(px, py, tree_color)
			else:
				image.set_pixel(px, py, ground_color)


func _draw_mountain_tile(image: Image, tile_x: int, tile_y: int) -> void:
	"""Dessine une tuile de montagne."""
	var start_x: int = tile_x * CELL_SIZE.x
	var start_y: int = tile_y * CELL_SIZE.y
	var rock_color := Color(0.4, 0.35, 0.3)
	var rock_light := Color(0.5, 0.45, 0.4)
	var rock_dark := Color(0.3, 0.25, 0.2)

	for x in range(CELL_SIZE.x):
		for y in range(CELL_SIZE.y):
			var px: int = start_x + x
			var py: int = start_y + y
			# Triangle de montagne
			var center_x: float = CELL_SIZE.x / 2
			var dist_from_center: float = abs(x - center_x)
			var mountain_width: float = (CELL_SIZE.y - y) / 2 + 2
			if dist_from_center <= mountain_width and y >= 3:
				if x < center_x:
					image.set_pixel(px, py, rock_light)
				else:
					image.set_pixel(px, py, rock_dark)
			else:
				image.set_pixel(px, py, rock_color)


func _draw_fort_tile(image: Image, tile_x: int, tile_y: int) -> void:
	"""Dessine une tuile de fort défensif."""
	var start_x: int = tile_x * CELL_SIZE.x
	var start_y: int = tile_y * CELL_SIZE.y
	var stone_color := Color(0.45, 0.42, 0.38)
	var stone_dark := Color(0.35, 0.32, 0.28)
	var ground := Color(0.18, 0.32, 0.18)

	for x in range(CELL_SIZE.x):
		for y in range(CELL_SIZE.y):
			var px: int = start_x + x
			var py: int = start_y + y
			# Murs de fort crénelés
			if y <= 4 or (y <= 6 and (x <= 3 or x >= 12)):
				if (x + y) % 4 == 0:
					image.set_pixel(px, py, stone_dark)
				else:
					image.set_pixel(px, py, stone_color)
			else:
				image.set_pixel(px, py, ground)


func _draw_village_tile(image: Image, tile_x: int, tile_y: int) -> void:
	"""Dessine une tuile de village avec une maison."""
	var start_x: int = tile_x * CELL_SIZE.x
	var start_y: int = tile_y * CELL_SIZE.y
	var ground := Color(0.22, 0.35, 0.2)
	var wall := Color(0.6, 0.5, 0.35)
	var roof := Color(0.5, 0.25, 0.15)

	for x in range(CELL_SIZE.x):
		for y in range(CELL_SIZE.y):
			var px: int = start_x + x
			var py: int = start_y + y
			# Toit triangulaire
			if y >= 2 and y <= 6 and x >= 3 and x <= 12:
				var roof_y: int = 6 - abs(x - 8)
				if y <= roof_y:
					image.set_pixel(px, py, roof)
				elif y >= 7 and y <= 13:
					image.set_pixel(px, py, wall)
				else:
					image.set_pixel(px, py, ground)
			elif y >= 7 and y <= 13 and x >= 4 and x <= 11:
				image.set_pixel(px, py, wall)
			else:
				image.set_pixel(px, py, ground)


func _draw_chest_tile(image: Image, tile_x: int, tile_y: int) -> void:
	"""Dessine une tuile avec un coffre."""
	var start_x: int = tile_x * CELL_SIZE.x
	var start_y: int = tile_y * CELL_SIZE.y
	var ground := Color(0.18, 0.32, 0.18)
	var chest_wood := Color(0.5, 0.35, 0.2)
	var chest_metal := Color(0.7, 0.6, 0.2)

	for x in range(CELL_SIZE.x):
		for y in range(CELL_SIZE.y):
			var px: int = start_x + x
			var py: int = start_y + y
			# Coffre au centre
			if x >= 4 and x <= 11 and y >= 5 and y <= 11:
				if y == 5 or y == 11 or x == 4 or x == 11:
					image.set_pixel(px, py, chest_metal)
				elif x == 7 or x == 8:
					image.set_pixel(px, py, chest_metal)
				else:
					image.set_pixel(px, py, chest_wood)
			else:
				image.set_pixel(px, py, ground)


func _draw_bridge_tile(image: Image, tile_x: int, tile_y: int) -> void:
	"""Dessine une tuile de pont sur l'eau."""
	var start_x: int = tile_x * CELL_SIZE.x
	var start_y: int = tile_y * CELL_SIZE.y
	var water := Color(0.2, 0.4, 0.7)
	var wood := Color(0.45, 0.32, 0.18)
	var wood_dark := Color(0.35, 0.22, 0.12)

	for x in range(CELL_SIZE.x):
		for y in range(CELL_SIZE.y):
			var px: int = start_x + x
			var py: int = start_y + y
			# Planches horizontales
			if y >= 4 and y <= 11:
				if y % 2 == 0:
					image.set_pixel(px, py, wood)
				else:
					image.set_pixel(px, py, wood_dark)
			else:
				image.set_pixel(px, py, water)


func _draw_stairs_tile(image: Image, tile_x: int, tile_y: int) -> void:
	"""Dessine une tuile d'escaliers."""
	var start_x: int = tile_x * CELL_SIZE.x
	var start_y: int = tile_y * CELL_SIZE.y
	var stone := Color(0.4, 0.38, 0.35)
	var stone_dark := Color(0.25, 0.23, 0.2)

	for x in range(CELL_SIZE.x):
		for y in range(CELL_SIZE.y):
			var px: int = start_x + x
			var py: int = start_y + y
			# Marches d'escalier
			var step := y / 3
			if x >= step * 2 and x <= 15 - step * 2:
				if y % 3 == 2:
					image.set_pixel(px, py, stone_dark)
				else:
					image.set_pixel(px, py, stone)
			else:
				image.set_pixel(px, py, stone_dark)


# =============================================================================
# CONFIGURATION AStar
# =============================================================================

func _setup_astar() -> void:
	"""Configure le AStarGrid2D pour le pathfinding."""
	_astar = AStarGrid2D.new()

	# Définir la région de la grille
	_astar.region = Rect2i(Vector2i.ZERO, grid_size)

	# Définir la taille des cellules
	_astar.cell_size = Vector2(CELL_SIZE)

	# Mode de déplacement : 4 directions (pas de diagonales pour un tactical)
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER

	# Heuristique Manhattan pour grille carrée sans diagonales
	_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	_astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN

	# Mettre à jour la grille
	_astar.update()

	print("[GameBoard] AStarGrid2D configuré: ", grid_size)


func _initialize_default_terrain() -> void:
	"""Remplit la grille avec du sol par défaut."""
	if not terrain_layer:
		push_warning("[GameBoard] TerrainLayer non trouvé!")
		return

	# Remplir toute la grille avec des tuiles de sol
	for x in range(grid_size.x):
		for y in range(grid_size.y):
			# Source ID 0 = notre tileset, coords (0,0) = première tuile
			terrain_layer.set_cell(Vector2i(x, y), 0, Vector2i(0, 0))

	print("[GameBoard] Terrain initialisé: %d x %d cases" % [grid_size.x, grid_size.y])

# =============================================================================
# GESTION DES OBSTACLES
# =============================================================================

func set_cell_solid(cell: Vector2i, is_solid: bool) -> void:
	"""Définit si une case est traversable ou non.

	Args:
		cell: Coordonnées de la case
		is_solid: true = obstacle, false = traversable
	"""
	if not is_within_bounds(cell):
		return

	_astar.set_point_solid(cell, is_solid)

	# Mettre à jour visuellement (optionnel)
	if terrain_layer and is_solid:
		# Utiliser une tuile de mur (coords (1,0) par exemple)
		terrain_layer.set_cell(cell, 0, Vector2i(1, 0))
	elif terrain_layer:
		terrain_layer.set_cell(cell, 0, Vector2i(0, 0))


func is_cell_solid(cell: Vector2i) -> bool:
	"""Vérifie si une case est un obstacle.

	Args:
		cell: Coordonnées de la case

	Returns:
		true si la case est un obstacle ou hors limites
	"""
	if not is_within_bounds(cell):
		return true
	return _astar.is_point_solid(cell)


func is_cell_walkable(cell: Vector2i) -> bool:
	"""Vérifie si une case est traversable (pas d'obstacle ni d'unité).

	Args:
		cell: Coordonnées de la case

	Returns:
		true si la case est libre et traversable
	"""
	if is_cell_solid(cell):
		return false
	if _units.has(cell):
		return false
	return true

# =============================================================================
# PATHFINDING
# =============================================================================

func find_path(start: Vector2i, end: Vector2i) -> Array[Vector2i]:
	"""Calcule le chemin le plus court entre deux cases.

	Utilise l'algorithme A* pour trouver le chemin optimal
	en évitant les obstacles.

	Args:
		start: Case de départ
		end: Case d'arrivée

	Returns:
		Array de Vector2i représentant le chemin (vide si impossible)
	"""
	# Vérifier que les cases sont valides
	if not is_within_bounds(start) or not is_within_bounds(end):
		push_warning("[GameBoard] find_path: Coordonnées hors limites")
		return []

	# Vérifier que la destination est accessible
	if is_cell_solid(end):
		push_warning("[GameBoard] find_path: Destination est un obstacle")
		return []

	# Calculer le chemin avec AStar
	var path: PackedVector2Array = _astar.get_id_path(start, end)

	# Convertir en Array[Vector2i]
	var result: Array[Vector2i] = []
	for point in path:
		result.append(Vector2i(point))

	return result


func get_reachable_cells(from: Vector2i, max_distance: int) -> Array[Vector2i]:
	"""Retourne toutes les cases atteignables depuis une position.

	Utilise un flood fill limité par la distance de mouvement.
	Utile pour afficher les cases où une unité peut se déplacer.

	Args:
		from: Case de départ
		max_distance: Distance maximale de mouvement

	Returns:
		Array des cases atteignables
	"""
	var reachable: Array[Vector2i] = []
	var visited: Dictionary = {}
	var queue: Array = [[from, 0]]  # [position, distance]

	visited[from] = true

	while queue.size() > 0:
		var current = queue.pop_front()
		var pos: Vector2i = current[0]
		var dist: int = current[1]

		if dist <= max_distance:
			reachable.append(pos)

			# Explorer les 4 directions
			for neighbor in get_neighbors(pos):
				if not visited.has(neighbor) and is_cell_walkable(neighbor):
					visited[neighbor] = true
					queue.append([neighbor, dist + 1])

	return reachable


func get_neighbors(cell: Vector2i) -> Array[Vector2i]:
	"""Retourne les 4 cases adjacentes (haut, bas, gauche, droite).

	Args:
		cell: Case centrale

	Returns:
		Array des cases voisines valides
	"""
	var neighbors: Array[Vector2i] = []
	var directions: Array[Vector2i] = [
		Vector2i.UP,    # (0, -1)
		Vector2i.DOWN,  # (0, 1)
		Vector2i.LEFT,  # (-1, 0)
		Vector2i.RIGHT  # (1, 0)
	]

	for dir in directions:
		var neighbor := cell + dir
		if is_within_bounds(neighbor):
			neighbors.append(neighbor)

	return neighbors

# =============================================================================
# GESTION DES UNITÉS
# =============================================================================

func register_unit(unit: Node2D, cell: Vector2i) -> void:
	"""Enregistre une unité sur le plateau.

	Args:
		unit: L'unité à enregistrer
		cell: Sa position sur la grille
	"""
	_units[cell] = unit
	print("[GameBoard] Unité enregistrée en ", cell)


func unregister_unit(cell: Vector2i) -> void:
	"""Retire une unité du plateau.

	Args:
		cell: Position de l'unité à retirer
	"""
	if _units.has(cell):
		_units.erase(cell)
		print("[GameBoard] Unité retirée de ", cell)


func move_unit(from: Vector2i, to: Vector2i) -> void:
	"""Déplace une unité d'une case à une autre dans le registre.

	Args:
		from: Position actuelle
		to: Nouvelle position
	"""
	if _units.has(from):
		var unit: Unit = _units[from]
		_units.erase(from)
		_units[to] = unit


func get_unit_at(cell: Vector2i) -> Node2D:
	"""Retourne l'unité présente sur une case.

	Args:
		cell: Position à vérifier

	Returns:
		L'unité si présente, null sinon
	"""
	return _units.get(cell, null)

# =============================================================================
# UTILITAIRES DE CONVERSION
# =============================================================================

func grid_to_world(cell: Vector2i) -> Vector2:
	"""Convertit des coordonnées de grille en position monde.

	Args:
		cell: Coordonnées de grille

	Returns:
		Position en pixels (centre de la case)
	"""
	return Vector2(cell * CELL_SIZE) + Vector2(CELL_SIZE) / 2.0


func world_to_grid(world_pos: Vector2) -> Vector2i:
	"""Convertit une position monde en coordonnées de grille.

	Args:
		world_pos: Position en pixels

	Returns:
		Coordonnées de grille
	"""
	return Vector2i(world_pos / Vector2(CELL_SIZE))


func get_cell_at_position(world_pos: Vector2) -> Vector2i:
	"""Alias pour world_to_grid, plus explicite."""
	return world_to_grid(world_pos)


func is_within_bounds(cell: Vector2i) -> bool:
	"""Vérifie si une case est dans les limites de la grille.

	Args:
		cell: Coordonnées à vérifier

	Returns:
		true si dans les limites
	"""
	return cell.x >= 0 and cell.x < grid_size.x and cell.y >= 0 and cell.y < grid_size.y

# =============================================================================
# OVERLAY / SURBRILLANCE
# =============================================================================

func highlight_cells(cells: Array[Vector2i], color_index: int = 0) -> void:
	"""Affiche une surbrillance sur les cases spécifiées.

	Args:
		cells: Cases à mettre en surbrillance
		color_index: Index de la tuile de surbrillance (0=bleu, 1=rouge, 2=vert, 3=jaune)
	"""
	clear_highlight()

	if not overlay_layer:
		return

	for cell in cells:
		# Source ID 1 = overlays (séparé du terrain)
		overlay_layer.set_cell(cell, 1, Vector2i(color_index, 0))


func highlight_cells_additive(cells: Array[Vector2i], color_index: int = 0) -> void:
	"""Ajoute une surbrillance sans effacer les précédentes.

	Args:
		cells: Cases à mettre en surbrillance
		color_index: Index de la tuile de surbrillance
	"""
	if not overlay_layer:
		return

	for cell in cells:
		overlay_layer.set_cell(cell, 1, Vector2i(color_index, 0))


func show_unit_range_preview(unit: Unit) -> void:
	"""Affiche la preview de mouvement ET d'attaque d'une unité (style FEH).

	Mouvement en bleu, attaque en rouge autour.

	Args:
		unit: L'unité dont on veut voir la portée
	"""
	if not unit:
		return

	clear_highlight()

	# Calculer les cases de mouvement
	var movement_cells := get_reachable_cells(unit.grid_position, unit.movement_range)

	# Calculer les cases d'attaque (autour des cases de mouvement + position actuelle)
	var attack_cells: Array[Vector2i] = []
	var all_positions := movement_cells.duplicate()
	all_positions.append(unit.grid_position)

	for move_cell in all_positions:
		var attack_range := _get_attack_cells_from(move_cell, unit.attack_range_min, unit.attack_range_max)
		for attack_cell in attack_range:
			if attack_cell not in movement_cells and attack_cell not in attack_cells:
				if attack_cell != unit.grid_position:
					attack_cells.append(attack_cell)

	# Afficher d'abord les cases d'attaque (rouge) puis les cases de mouvement (bleu)
	# pour que le mouvement soit au-dessus
	for cell in attack_cells:
		overlay_layer.set_cell(cell, 1, Vector2i(1, 0))  # Rouge

	for cell in movement_cells:
		overlay_layer.set_cell(cell, 1, Vector2i(0, 0))  # Bleu

	# Marquer la position de l'unité en vert
	overlay_layer.set_cell(unit.grid_position, 1, Vector2i(2, 0))


func _get_attack_cells_from(origin: Vector2i, range_min: int, range_max: int) -> Array[Vector2i]:
	"""Retourne les cases attaquables depuis une position.

	Args:
		origin: Position de départ
		range_min: Portée minimum
		range_max: Portée maximum

	Returns:
		Array des cases dans la portée d'attaque
	"""
	var cells: Array[Vector2i] = []

	for dx in range(-range_max, range_max + 1):
		for dy in range(-range_max, range_max + 1):
			var dist := absi(dx) + absi(dy)
			if dist >= range_min and dist <= range_max:
				var cell := origin + Vector2i(dx, dy)
				if is_within_bounds(cell):
					cells.append(cell)

	return cells


func show_attack_targets(unit: Unit) -> void:
	"""Affiche uniquement les cases où l'unité peut attaquer des ennemis.

	Args:
		unit: L'unité qui attaque
	"""
	clear_highlight()

	var attackable := unit.get_attackable_cells()
	for cell in attackable:
		var target := get_unit_at(cell)
		if target and target.team != unit.team:
			overlay_layer.set_cell(cell, 1, Vector2i(1, 0))  # Rouge pour cibles
		else:
			overlay_layer.set_cell(cell, 1, Vector2i(3, 0))  # Jaune pour portée vide


func clear_highlight() -> void:
	"""Efface toutes les surbrillances."""
	if overlay_layer:
		overlay_layer.clear()

# =============================================================================
# INTÉGRATION MAPGENERATOR
# =============================================================================

func apply_generated_map(map_data: Dictionary) -> void:
	"""Applique une carte générée par MapGenerator.

	Args:
		map_data: Dictionnaire contenant 'terrain', 'player_spawns', 'enemy_spawns', 'special'
	"""
	if not map_data.has("terrain"):
		push_error("[GameBoard] map_data invalide: pas de terrain")
		return

	_terrain_grid = map_data.terrain
	_map_generator = MapGenerator.new()

	# Appliquer le terrain
	for y in range(_terrain_grid.size()):
		for x in range(_terrain_grid[y].size()):
			var terrain_type: int = _terrain_grid[y][x]
			_set_terrain_at(Vector2i(x, y), terrain_type)

	print("[GameBoard] Carte générée appliquée (%d x %d)" % [grid_size.x, grid_size.y])


func generate_map(template: int = 0, seed_value: int = 0) -> Dictionary:
	"""Génère une nouvelle carte avec le MapGenerator.

	Args:
		template: Type de carte (MapGenerator.MapTemplate)
		seed_value: Seed de génération (0 = aléatoire)

	Returns:
		Dictionnaire avec les spawns et données de la carte
	"""
	_map_generator = MapGenerator.new()
	_map_generator.template = template

	var map_data := _map_generator.generate(grid_size.x, grid_size.y, seed_value)
	apply_generated_map(map_data)

	return map_data


func _set_terrain_at(cell: Vector2i, terrain_type: int) -> void:
	"""Définit le type de terrain à une position et met à jour les visuels.

	Args:
		cell: Position de la case
		terrain_type: Type de terrain (TileType enum)
	"""
	if not is_within_bounds(cell):
		return

	# Mettre à jour la grille interne
	if _terrain_grid.size() > cell.y and _terrain_grid[cell.y].size() > cell.x:
		_terrain_grid[cell.y][cell.x] = terrain_type

	# Convertir le terrain_type en coordonnées de tuile
	var tile_coords := _terrain_type_to_tile_coords(terrain_type)

	# Mettre à jour visuellement
	if terrain_layer:
		terrain_layer.set_cell(cell, 0, tile_coords)

	# Mettre à jour le pathfinding
	var is_solid := _is_terrain_solid(terrain_type)
	_astar.set_point_solid(cell, is_solid)


func _terrain_type_to_tile_coords(terrain_type: int) -> Vector2i:
	"""Convertit un type de terrain en coordonnées de tuile dans l'atlas.

	Les terrains sont organisés sur 2 lignes:
	Ligne 0: GROUND(0), WALL(1), FOREST(2), WATER(3), MOUNTAIN(4)
	Ligne 1: FORT(5), VILLAGE(6), CHEST(7), BRIDGE(8), STAIRS(9)
	"""
	match terrain_type:
		TileType.GROUND:
			return Vector2i(0, 0)
		TileType.WALL:
			return Vector2i(1, 0)
		TileType.FOREST:
			return Vector2i(2, 0)
		TileType.WATER:
			return Vector2i(3, 0)
		TileType.MOUNTAIN:
			return Vector2i(4, 0)
		TileType.FORT:
			return Vector2i(0, 1)
		TileType.VILLAGE:
			return Vector2i(1, 1)
		TileType.CHEST:
			return Vector2i(2, 1)
		TileType.BRIDGE:
			return Vector2i(3, 1)
		TileType.STAIRS:
			return Vector2i(4, 1)
		_:
			return Vector2i(0, 0)  # Par défaut: sol


func _is_terrain_solid(terrain_type: int) -> bool:
	"""Vérifie si un type de terrain est infranchissable."""
	match terrain_type:
		TileType.WALL, TileType.WATER, TileType.MOUNTAIN:
			return true
		_:
			return false


func get_terrain_at(cell: Vector2i) -> int:
	"""Retourne le type de terrain à une position.

	Args:
		cell: Position à vérifier

	Returns:
		Type de terrain (TileType enum)
	"""
	if not is_within_bounds(cell):
		return TileType.WALL

	if _terrain_grid.size() > cell.y and _terrain_grid[cell.y].size() > cell.x:
		return _terrain_grid[cell.y][cell.x]

	return TileType.GROUND


func get_defense_bonus(cell: Vector2i) -> int:
	"""Retourne le bonus de défense du terrain à une position.

	Args:
		cell: Position à vérifier

	Returns:
		Bonus de défense (0-2)
	"""
	var terrain := get_terrain_at(cell)
	match terrain:
		TileType.FOREST:
			return 1
		TileType.FORT:
			return 2
		_:
			return 0


func get_avoid_bonus(cell: Vector2i) -> int:
	"""Retourne le bonus d'esquive du terrain à une position.

	Args:
		cell: Position à vérifier

	Returns:
		Bonus d'esquive en pourcentage
	"""
	var terrain := get_terrain_at(cell)
	match terrain:
		TileType.FOREST:
			return 20
		TileType.FORT:
			return 30
		_:
			return 0


func get_movement_cost(cell: Vector2i) -> int:
	"""Retourne le coût de déplacement pour traverser une case.

	Args:
		cell: Position à vérifier

	Returns:
		Coût de mouvement (1 = normal, 2 = difficile, 999 = infranchissable)
	"""
	var terrain := get_terrain_at(cell)
	match terrain:
		TileType.FOREST:
			return 2
		TileType.WALL, TileType.WATER, TileType.MOUNTAIN:
			return 999
		_:
			return 1


func is_terrain_healing(cell: Vector2i) -> bool:
	"""Vérifie si le terrain permet la régénération de HP.

	Args:
		cell: Position à vérifier

	Returns:
		true si le terrain soigne (Fort)
	"""
	return get_terrain_at(cell) == TileType.FORT


func get_terrain_name(cell: Vector2i) -> String:
	"""Retourne le nom du terrain pour l'affichage.

	Args:
		cell: Position à vérifier

	Returns:
		Nom du terrain en français
	"""
	var terrain := get_terrain_at(cell)
	match terrain:
		TileType.GROUND:
			return "Sol"
		TileType.WALL:
			return "Mur"
		TileType.FOREST:
			return "Forêt"
		TileType.WATER:
			return "Eau"
		TileType.MOUNTAIN:
			return "Montagne"
		TileType.FORT:
			return "Fort"
		TileType.VILLAGE:
			return "Village"
		TileType.CHEST:
			return "Coffre"
		TileType.BRIDGE:
			return "Pont"
		TileType.STAIRS:
			return "Escaliers"
		_:
			return "Inconnu"
