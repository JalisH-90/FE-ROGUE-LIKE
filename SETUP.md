# Tactical RPG Roguelike - Guide de Configuration

## Structure du Projet

```
TacticalRPGRoguelike/
├── project.godot          # Configuration Godot
├── icon.svg               # Icône du projet
├── autoload/              # Scripts singleton (futur TurnManager, etc.)
├── resources/
│   ├── tilesets/          # TileSet resources (.tres)
│   ├── sprites/
│   │   ├── units/         # Sprites des personnages
│   │   └── tiles/         # Sprites des tuiles
│   └── data/              # Données JSON/Resources (stats, etc.)
├── scenes/
│   ├── levels/            # Scènes de niveau (TestLevel.tscn)
│   ├── units/             # Scènes d'unités (Unit.tscn)
│   └── ui/                # Interface utilisateur
└── src/
    ├── core/              # Classes de base, utilitaires
    ├── board/             # GameBoard.gd
    ├── units/             # Unit.gd et dérivés
    ├── managers/          # TurnManager, CombatManager, etc.
    ├── levels/            # Scripts de niveau
    └── ui/                # Scripts UI
```

## Étape 1 : Configuration Initiale dans Godot

### 1.1 Ouvrir le Projet
1. Ouvrir Godot 4.x
2. Cliquer sur "Import"
3. Naviguer vers `C:\Users\hadja\Documents\TacticalRPGRoguelike\`
4. Sélectionner `project.godot`
5. Cliquer sur "Import & Edit"

### 1.2 Créer un TileSet (IMPORTANT)

Le projet nécessite un TileSet pour fonctionner. Voici comment le créer :

1. **Créer une image de tuiles** (ou utiliser une existante) :
   - Taille recommandée : 16x16 pixels par tuile
   - Minimum 2 tuiles : Sol (index 0) et Mur (index 1)

2. **Créer le TileSet** :
   - Aller dans `resources/tilesets/`
   - Clic droit > "New Resource" > "TileSet"
   - Nommer : `terrain_tileset.tres`

3. **Configurer le TileSet** :
   - Double-cliquer sur le TileSet
   - "Tile Size" : 16x16
   - Cliquer sur "+" pour ajouter une TileSetAtlasSource
   - Glisser votre image de tuiles
   - Définir les tuiles :
     - (0,0) = Sol (traversable)
     - (1,0) = Mur (obstacle)
     - (0,1) = Overlay bleu (pour surbrillance)
     - (1,1) = Overlay rouge (pour zone d'attaque)

### 1.3 Assigner le TileSet à la Scène

1. Ouvrir `scenes/levels/TestLevel.tscn`
2. Sélectionner le nœud `TerrainLayer`
3. Dans l'inspecteur, assigner votre TileSet à la propriété "Tile Set"
4. Faire de même pour `OverlayLayer`

### 1.4 TileSet Temporaire (Sans Asset)

Si vous n'avez pas d'assets, vous pouvez créer un TileSet programmatiquement.
Ajoutez ceci temporairement dans `TestLevel.gd` :

```gdscript
func _create_placeholder_tileset() -> TileSet:
    var tileset := TileSet.new()
    tileset.tile_size = Vector2i(16, 16)

    # Créer une source de tuiles
    var source := TileSetAtlasSource.new()
    var image := Image.create(32, 32, false, Image.FORMAT_RGBA8)

    # Sol (vert foncé)
    for x in range(16):
        for y in range(16):
            image.set_pixel(x, y, Color(0.2, 0.4, 0.2))

    # Mur (gris)
    for x in range(16, 32):
        for y in range(16):
            image.set_pixel(x, y, Color(0.3, 0.3, 0.3))

    # Overlay bleu (semi-transparent)
    for x in range(16):
        for y in range(16, 32):
            image.set_pixel(x, y, Color(0.2, 0.5, 1.0, 0.5))

    var texture := ImageTexture.create_from_image(image)
    source.texture = texture
    source.texture_region_size = Vector2i(16, 16)

    # Créer les tuiles
    source.create_tile(Vector2i(0, 0))  # Sol
    source.create_tile(Vector2i(1, 0))  # Mur
    source.create_tile(Vector2i(0, 1))  # Overlay

    tileset.add_source(source, 0)
    return tileset
```

## Étape 2 : Comprendre l'Architecture

### GameBoard.gd

Le GameBoard est responsable de :
- **Affichage** : Via `TileMapLayer` pour le terrain et les overlays
- **Pathfinding** : Via `AStarGrid2D` pour calculer les chemins
- **Gestion des unités** : Registre des positions occupées

**Fonctions clés :**
```gdscript
# Obtenir un chemin entre deux cases
var path: Array[Vector2i] = game_board.find_path(start, end)

# Obtenir les cases accessibles depuis une position
var cells: Array[Vector2i] = game_board.get_reachable_cells(pos, distance)

# Marquer une case comme obstacle
game_board.set_cell_solid(cell, true)

# Afficher une surbrillance
game_board.highlight_cells(cells, 0)  # 0 = bleu, 1 = rouge
```

### Unit.gd

L'Unit représente un personnage (joueur ou ennemi) :
- **Stats** : HP, Attack, Defense, Movement Range
- **Déplacement** : Animation fluide case par case
- **État** : IDLE, SELECTED, MOVING, ATTACKING, DONE

**Fonctions clés :**
```gdscript
# Initialiser l'unité sur le plateau
unit.initialize(game_board, Vector2i(5, 5))

# Déplacer le long d'un chemin
unit.move_along_path(path)

# Attaquer une cible
unit.attack_target(enemy)

# Obtenir les cases accessibles
var cells = unit.get_reachable_cells()
```

## Étape 3 : Tester le Projet

1. Appuyer sur F5 ou cliquer sur "Play"
2. La scène TestLevel devrait s'afficher
3. **Contrôles :**
   - Cliquer sur une unité pour la sélectionner (cases bleues = déplacement possible)
   - Cliquer sur une case bleue pour déplacer l'unité
   - Échap pour annuler la sélection

## Prochaines Étapes

Une fois que le squelette fonctionne, voici la roadmap :

### Étape 2 : Curseur et Sélection
- Script `Cursor.gd` avec déplacement clavier/souris
- Surbrillance des cases de déplacement

### Étape 3 : Machine à États (TurnManager)
- États : PLAYER_TURN, ENEMY_TURN, WAITING
- Gestion du passage de tour

### Étape 4 : IA Ennemie
- Trouver l'unité joueur la plus proche
- Se déplacer vers elle
- Attaquer si à portée

### Étape 5 : Génération Procédurale
- Fonction `generate_map()` dans GameBoard
- Placement aléatoire d'obstacles (15%)
- Validation de connectivité

## Dépannage

### "Script not found"
- Vérifier que les chemins dans les .tscn correspondent à la structure

### "TileSet is null"
- Créer et assigner un TileSet aux TileMapLayer

### L'unité ne bouge pas
- Vérifier que `game_board.register_unit()` est appelé
- Vérifier que la case de destination n'est pas solide

### Le chemin est vide
- Vérifier que `_astar.update()` est appelé après configuration
- Vérifier que les cases de départ/arrivée ne sont pas solides
