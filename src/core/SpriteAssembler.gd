class_name SpriteAssembler
extends Node2D
## SpriteAssembler.gd - Assemble les parties d'un sprite (tête, corps, cape)
##
## Utilise une spritesheet avec des parties séparées pour créer un personnage complet.
## Template pour roy_blazing_lion.png et sprites similaires.

# =============================================================================
# CONFIGURATION DES RÉGIONS DE SPRITE
# =============================================================================
## Définition des régions pour chaque partie du sprite
## Format: Rect2(x, y, largeur, hauteur)

# Têtes (3 expressions en haut)
const HEAD_NORMAL := Rect2(5, 5, 50, 50)      # Tête expression normale
const HEAD_HAPPY := Rect2(65, 5, 50, 50)      # Tête expression heureuse
const HEAD_ANGRY := Rect2(125, 5, 50, 50)     # Tête expression fâchée

# Corps/Armure
const BODY_FRONT := Rect2(5, 170, 55, 60)     # Corps vu de face
const BODY_ARMOR := Rect2(130, 55, 45, 50)    # Armure seule

# Cape
const CAPE_LEFT := Rect2(5, 240, 75, 80)      # Cape côté gauche
const CAPE_RIGHT := Rect2(95, 240, 75, 80)    # Cape côté droit
const CAPE_BACK := Rect2(185, 240, 75, 80)    # Cape dos

# Accessoires
const HAND_LEFT := Rect2(5, 60, 25, 25)       # Main gauche
const HAND_RIGHT := Rect2(35, 60, 25, 25)     # Main droite
const FOOT := Rect2(65, 60, 20, 20)           # Pied

# =============================================================================
# VARIABLES
# =============================================================================
var _sprite_sheet: Texture2D
var _head_sprite: Sprite2D
var _body_sprite: Sprite2D
var _cape_sprite: Sprite2D
var _current_expression: int = 0  # 0=normal, 1=happy, 2=angry

# =============================================================================
# MÉTHODES PUBLIQUES
# =============================================================================

func setup(sprite_sheet: Texture2D, scale_factor: float = 1.0) -> void:
	"""Configure l'assembleur avec une spritesheet.

	Args:
		sprite_sheet: La texture contenant toutes les parties
		scale_factor: Facteur d'échelle pour le personnage
	"""
	_sprite_sheet = sprite_sheet

	if not _sprite_sheet:
		push_error("[SpriteAssembler] Pas de spritesheet fournie!")
		return

	# Créer les sprites pour chaque partie
	_create_cape(scale_factor)
	_create_body(scale_factor)
	_create_head(scale_factor)

	print("[SpriteAssembler] Personnage assemblé avec échelle %.2f" % scale_factor)


func set_expression(expression: int) -> void:
	"""Change l'expression du visage.

	Args:
		expression: 0=normal, 1=happy, 2=angry
	"""
	_current_expression = clampi(expression, 0, 2)

	if _head_sprite:
		var head_region: Rect2
		match _current_expression:
			0: head_region = HEAD_NORMAL
			1: head_region = HEAD_HAPPY
			2: head_region = HEAD_ANGRY

		var atlas: AtlasTexture = _head_sprite.texture as AtlasTexture
		if atlas:
			atlas.region = head_region


func set_team_color(is_player: bool) -> void:
	"""Applique une teinte selon l'équipe.

	Args:
		is_player: true pour joueur (teinte bleue), false pour ennemi (teinte rouge)
	"""
	# On pourrait appliquer un shader ou moduler la couleur
	# Pour l'instant, on garde les couleurs originales
	pass

# =============================================================================
# MÉTHODES PRIVÉES - CRÉATION DES PARTIES
# =============================================================================

func _create_head(scale_factor: float) -> void:
	"""Crée le sprite de la tête."""
	_head_sprite = Sprite2D.new()
	_head_sprite.name = "Head"

	var atlas := AtlasTexture.new()
	atlas.atlas = _sprite_sheet
	atlas.region = HEAD_NORMAL

	_head_sprite.texture = atlas
	_head_sprite.centered = true
	_head_sprite.z_index = 2  # Au-dessus du corps
	_head_sprite.scale = Vector2(scale_factor, scale_factor)
	_head_sprite.position = Vector2(0, -20 * scale_factor)  # Au-dessus du corps

	add_child(_head_sprite)


func _create_body(scale_factor: float) -> void:
	"""Crée le sprite du corps."""
	_body_sprite = Sprite2D.new()
	_body_sprite.name = "Body"

	var atlas := AtlasTexture.new()
	atlas.atlas = _sprite_sheet
	atlas.region = BODY_FRONT

	_body_sprite.texture = atlas
	_body_sprite.centered = true
	_body_sprite.z_index = 1  # Au milieu
	_body_sprite.scale = Vector2(scale_factor, scale_factor)
	_body_sprite.position = Vector2(0, 10 * scale_factor)  # Centre

	add_child(_body_sprite)


func _create_cape(scale_factor: float) -> void:
	"""Crée le sprite de la cape."""
	_cape_sprite = Sprite2D.new()
	_cape_sprite.name = "Cape"

	var atlas := AtlasTexture.new()
	atlas.atlas = _sprite_sheet
	atlas.region = CAPE_LEFT

	_cape_sprite.texture = atlas
	_cape_sprite.centered = true
	_cape_sprite.z_index = 0  # Derrière tout
	_cape_sprite.scale = Vector2(scale_factor, scale_factor)
	_cape_sprite.position = Vector2(0, 20 * scale_factor)  # Derrière le corps

	add_child(_cape_sprite)

# =============================================================================
# MÉTHODE STATIQUE - CRÉATION SIMPLIFIÉE
# =============================================================================

static func create_character(sprite_sheet: Texture2D, scale: float = 0.5) -> SpriteAssembler:
	"""Crée un personnage assemblé prêt à l'emploi.

	Args:
		sprite_sheet: La spritesheet du personnage
		scale: Échelle du personnage (0.5 = moitié de la taille originale)

	Returns:
		Un SpriteAssembler configuré
	"""
	var assembler := SpriteAssembler.new()
	assembler.setup(sprite_sheet, scale)
	return assembler
