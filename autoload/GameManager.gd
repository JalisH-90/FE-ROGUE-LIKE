extends Node
## GameManager.gd - Gestionnaire global du jeu (Autoload/Singleton)
##
## Orchestre le flux du jeu: menu, niveaux, boutique, etc.
## Doit être ajouté comme Autoload dans Project Settings.

# =============================================================================
# SIGNAUX
# =============================================================================
signal game_state_changed(new_state: GameState)
signal scene_transition_started
signal scene_transition_finished

# =============================================================================
# ÉNUMÉRATIONS
# =============================================================================
enum GameState {
	MAIN_MENU,
	LOADING,
	BATTLE,
	SHOP,
	LEVEL_COMPLETE,
	GAME_OVER,
	VICTORY
}

# =============================================================================
# CHEMINS DES SCÈNES
# =============================================================================
const SCENE_MAIN_MENU := "res://scenes/ui/MainMenu.tscn"
const SCENE_BATTLE := "res://scenes/levels/TestLevel.tscn"
const SCENE_SHOP := "res://scenes/ui/Shop.tscn"
const SCENE_GAME_OVER := "res://scenes/ui/GameOverScreen.tscn"
const SCENE_LEVEL_COMPLETE := "res://scenes/ui/LevelCompleteScreen.tscn"
const SCENE_PAUSE_MENU := "res://scenes/ui/PauseMenu.tscn"

# =============================================================================
# ÉTAT
# =============================================================================
## État actuel du jeu
var current_state: GameState = GameState.MAIN_MENU

## Gestionnaire de run
var run_manager: RunManager

## Statistiques de la bataille en cours
var battle_stats := {
	"enemies_killed": 0,
	"damage_dealt": 0,
	"damage_taken": 0,
	"critical_hits": 0,
	"turns_played": 0,
	"exp_gained": 0
}

## Référence à la scène actuelle
var current_scene: Node = null

# =============================================================================
# MÉTHODES GODOT
# =============================================================================

func _ready() -> void:
	"""Initialisation du GameManager."""
	run_manager = RunManager.new()

	# Connecter les signaux du run manager
	run_manager.run_ended.connect(_on_run_ended)
	run_manager.level_completed.connect(_on_level_completed)

	print("[GameManager] Initialisé")


func _input(event: InputEvent) -> void:
	"""Gestion des entrées globales."""
	# Pause (à implémenter)
	if event.is_action_pressed("cancel") and current_state == GameState.BATTLE:
		# TODO: Ouvrir menu pause
		pass


# =============================================================================
# GESTION DES ÉTATS
# =============================================================================

func change_state(new_state: GameState) -> void:
	"""Change l'état du jeu.

	Args:
		new_state: Nouvel état
	"""
	if current_state == new_state:
		return

	print("[GameManager] État: %s -> %s" % [GameState.keys()[current_state], GameState.keys()[new_state]])
	current_state = new_state
	game_state_changed.emit(new_state)


# =============================================================================
# NAVIGATION
# =============================================================================

func go_to_main_menu() -> void:
	"""Retourne au menu principal."""
	change_state(GameState.MAIN_MENU)
	_change_scene(SCENE_MAIN_MENU)


func start_new_game(difficulty: String = "normal") -> void:
	"""Démarre une nouvelle partie.

	Args:
		difficulty: Niveau de difficulté
	"""
	run_manager.start_new_run(0, difficulty)
	_start_next_level()


func continue_game() -> void:
	"""Continue une partie sauvegardée."""
	if load_game():
		_start_next_level()
	else:
		push_error("[GameManager] Impossible de charger la sauvegarde")
		go_to_main_menu()


func _start_next_level() -> void:
	"""Lance le niveau suivant."""
	if run_manager.advance_to_next_level():
		_reset_battle_stats()
		change_state(GameState.BATTLE)
		_change_scene(SCENE_BATTLE)
	else:
		# Run terminée
		change_state(GameState.VICTORY)


func _change_scene(scene_path: String) -> void:
	"""Change de scène avec transition.

	Args:
		scene_path: Chemin de la nouvelle scène
	"""
	scene_transition_started.emit()

	# Charger la nouvelle scène
	var new_scene: PackedScene = load(scene_path)
	if not new_scene:
		push_error("[GameManager] Impossible de charger: %s" % scene_path)
		return

	# Remplacer la scène
	get_tree().change_scene_to_packed(new_scene)

	# Attendre un frame pour que la scène soit prête
	await get_tree().process_frame

	# Mettre à jour la référence
	current_scene = get_tree().current_scene

	# Connecter les signaux selon le type de scène
	_connect_scene_signals()

	scene_transition_finished.emit()


func _connect_scene_signals() -> void:
	"""Connecte les signaux de la scène courante."""
	if not current_scene:
		return

	# Menu principal
	if current_scene.has_signal("new_game_pressed"):
		current_scene.new_game_pressed.connect(func(): start_new_game("normal"))
	if current_scene.has_signal("quit_pressed"):
		current_scene.quit_pressed.connect(func(): get_tree().quit())

	# Écran de fin
	if current_scene.has_signal("retry_pressed"):
		current_scene.retry_pressed.connect(func(): start_new_game(run_manager.current_difficulty))
	if current_scene.has_signal("return_to_menu_pressed"):
		current_scene.return_to_menu_pressed.connect(go_to_main_menu)
	if current_scene.has_signal("next_level_pressed"):
		current_scene.next_level_pressed.connect(_start_next_level)

	# Boutique
	if current_scene.has_signal("continue_pressed"):
		current_scene.continue_pressed.connect(_start_next_level)
	if current_scene.has_signal("shop_closed"):
		current_scene.shop_closed.connect(go_to_main_menu)


# =============================================================================
# GESTION DE BATAILLE
# =============================================================================

func _reset_battle_stats() -> void:
	"""Réinitialise les statistiques de bataille."""
	for key in battle_stats:
		battle_stats[key] = 0


func record_kill() -> void:
	"""Enregistre un ennemi tué."""
	battle_stats.enemies_killed += 1


func record_damage(amount: int, is_player_damage: bool) -> void:
	"""Enregistre des dégâts.

	Args:
		amount: Montant de dégâts
		is_player_damage: true si c'est le joueur qui subit
	"""
	if is_player_damage:
		battle_stats.damage_taken += amount
	else:
		battle_stats.damage_dealt += amount


func record_critical() -> void:
	"""Enregistre un coup critique."""
	battle_stats.critical_hits += 1


func record_turn() -> void:
	"""Enregistre un tour passé."""
	battle_stats.turns_played += 1


func record_exp(amount: int) -> void:
	"""Enregistre de l'expérience gagnée."""
	battle_stats.exp_gained += amount


func on_battle_victory() -> void:
	"""Appelé quand une bataille est gagnée."""
	# Calculer les récompenses
	var level_config: Dictionary = run_manager.get_level_config()
	var gold_reward: int = level_config.get("gold_reward", 50)
	gold_reward += battle_stats.enemies_killed * 10

	battle_stats["gold"] = gold_reward

	# Compléter le niveau
	run_manager.complete_level(battle_stats)

	change_state(GameState.LEVEL_COMPLETE)


func on_battle_defeat() -> void:
	"""Appelé quand une bataille est perdue."""
	run_manager.end_run(false)
	change_state(GameState.GAME_OVER)


func on_player_unit_died(unit_name: String, unit_data: Dictionary) -> void:
	"""Appelé quand une unité joueur meurt.

	Args:
		unit_name: Nom de l'unité
		unit_data: Données de l'unité
	"""
	run_manager.on_unit_died(unit_data)


# =============================================================================
# CALLBACKS
# =============================================================================

func _on_run_ended(victory: bool, final_stats: Dictionary) -> void:
	"""Appelé quand la run se termine."""
	if victory:
		change_state(GameState.VICTORY)
	else:
		change_state(GameState.GAME_OVER)

	# TODO: Afficher l'écran approprié avec les stats
	print("[GameManager] Run terminée - Score final: %d" % final_stats.score)


func _on_level_completed(level_number: int, rewards: Dictionary) -> void:
	"""Appelé quand un niveau est complété."""
	print("[GameManager] Niveau %d complété - Or: %d, EXP: %d" % [
		level_number, rewards.gold, rewards.exp
	])


func go_to_shop() -> void:
	"""Va à la boutique entre les niveaux."""
	change_state(GameState.SHOP)
	_change_scene(SCENE_SHOP)


func show_level_complete_screen() -> void:
	"""Affiche l'écran de niveau terminé."""
	change_state(GameState.LEVEL_COMPLETE)
	# L'écran sera affiché par le niveau lui-même ou via un overlay


# =============================================================================
# UTILITAIRES
# =============================================================================

func get_current_level_config() -> Dictionary:
	"""Retourne la configuration du niveau actuel."""
	return run_manager.get_level_config()


func get_player_roster() -> Array:
	"""Retourne les unités joueur."""
	return run_manager.player_roster


func get_gold() -> int:
	"""Retourne l'or actuel."""
	return run_manager.gold


func get_run_stats() -> Dictionary:
	"""Retourne les statistiques de la run."""
	return run_manager.run_stats


func is_run_active() -> bool:
	"""Vérifie si une run est active."""
	return run_manager.run_active


# =============================================================================
# SAUVEGARDE / CHARGEMENT
# =============================================================================

func save_game() -> void:
	"""Sauvegarde la partie."""
	var save_data := {
		"run": run_manager.to_save_data(),
		"battle_stats": battle_stats,
		"timestamp": Time.get_unix_time_from_system()
	}

	var file := FileAccess.open("user://save.dat", FileAccess.WRITE)
	if file:
		file.store_var(save_data)
		file.close()
		print("[GameManager] Partie sauvegardée")


func load_game() -> bool:
	"""Charge une partie sauvegardée.

	Returns:
		true si le chargement a réussi
	"""
	if not FileAccess.file_exists("user://save.dat"):
		return false

	var file := FileAccess.open("user://save.dat", FileAccess.READ)
	if not file:
		return false

	var save_data: Dictionary = file.get_var()
	file.close()

	if not save_data or not save_data.has("run"):
		return false

	run_manager.from_save_data(save_data.run)
	battle_stats = save_data.get("battle_stats", battle_stats)

	print("[GameManager] Partie chargée")
	return true


func has_save_file() -> bool:
	"""Vérifie si un fichier de sauvegarde existe."""
	return FileAccess.file_exists("user://save.dat")


func delete_save() -> void:
	"""Supprime le fichier de sauvegarde."""
	if FileAccess.file_exists("user://save.dat"):
		DirAccess.remove_absolute("user://save.dat")
		print("[GameManager] Sauvegarde supprimée")
