class_name StatusEffectManager
extends RefCounted
## StatusEffectManager.gd - Gestionnaire des effets de statut pour une unité
##
## Gère l'application, le tick et la suppression des effets.

# =============================================================================
# SIGNAUX
# =============================================================================
signal effect_added(effect: StatusEffect)
signal effect_removed(effect: StatusEffect)
signal damage_over_time(damage: int, effect_name: String)
signal healing_over_time(heal: int, effect_name: String)
signal stat_changed(stat_name: String, value: int)

# =============================================================================
# VARIABLES
# =============================================================================
## Liste des effets actifs
var active_effects: Array[StatusEffect] = []

## Référence à l'unité propriétaire
var owner_unit: Unit = null

# =============================================================================
# MÉTHODES PRINCIPALES
# =============================================================================

func initialize(unit: Unit) -> void:
	"""Initialise le gestionnaire pour une unité.

	Args:
		unit: L'unité propriétaire
	"""
	owner_unit = unit


func add_effect(effect: StatusEffect) -> bool:
	"""Ajoute un effet de statut.

	Args:
		effect: L'effet à ajouter

	Returns:
		true si l'effet a été ajouté
	"""
	# Vérifier si un effet du même type existe déjà
	var existing := get_effect_of_type(effect.effect_type)

	if existing:
		if effect.stackable:
			existing.add_stack()
			return true
		else:
			# Rafraîchir la durée si le nouveau est plus long
			if effect.turns_remaining > existing.turns_remaining:
				existing.turns_remaining = effect.turns_remaining
			return false

	active_effects.append(effect)
	effect.effect_expired.connect(_on_effect_expired)
	effect_added.emit(effect)

	print("[StatusEffect] %s appliqué à %s" % [effect.display_name, owner_unit.unit_name if owner_unit else "?"])
	return true


func remove_effect(effect: StatusEffect) -> void:
	"""Retire un effet de statut.

	Args:
		effect: L'effet à retirer
	"""
	if effect in active_effects:
		active_effects.erase(effect)
		effect_removed.emit(effect)
		print("[StatusEffect] %s retiré de %s" % [effect.display_name, owner_unit.unit_name if owner_unit else "?"])


func remove_effect_of_type(effect_type: StatusEffect.EffectType) -> void:
	"""Retire tous les effets d'un type spécifique.

	Args:
		effect_type: Type d'effet à retirer
	"""
	var to_remove: Array[StatusEffect] = []
	for effect in active_effects:
		if effect.effect_type == effect_type:
			to_remove.append(effect)

	for effect in to_remove:
		remove_effect(effect)


func clear_debuffs() -> void:
	"""Retire tous les debuffs."""
	var to_remove: Array[StatusEffect] = []
	for effect in active_effects:
		if effect.is_debuff():
			to_remove.append(effect)

	for effect in to_remove:
		remove_effect(effect)


func clear_buffs() -> void:
	"""Retire tous les buffs."""
	var to_remove: Array[StatusEffect] = []
	for effect in active_effects:
		if effect.is_buff():
			to_remove.append(effect)

	for effect in to_remove:
		remove_effect(effect)


func clear_all() -> void:
	"""Retire tous les effets."""
	var to_remove := active_effects.duplicate()
	for effect in to_remove:
		remove_effect(effect)


# =============================================================================
# GESTION DES TOURS
# =============================================================================

func process_start_of_turn() -> Dictionary:
	"""Traite les effets au début du tour.

	Returns:
		Dictionnaire avec les résultats (damage, heal, etc.)
	"""
	var results := {
		"damage": 0,
		"heal": 0,
		"effects": []
	}

	for effect in active_effects:
		if effect.trigger_time != StatusEffect.TriggerTime.START_OF_TURN:
			continue

		var effect_result := _process_effect(effect)
		results.effects.append(effect.display_name)

		if effect_result.has("damage"):
			results.damage += effect_result.damage
			damage_over_time.emit(effect_result.damage, effect.display_name)

		if effect_result.has("heal"):
			results.heal += effect_result.heal
			healing_over_time.emit(effect_result.heal, effect.display_name)

	return results


func process_end_of_turn() -> void:
	"""Traite les effets à la fin du tour (tick de durée)."""
	var expired: Array[StatusEffect] = []

	for effect in active_effects:
		if effect.trigger_time == StatusEffect.TriggerTime.END_OF_TURN:
			_process_effect(effect)

		# Tick la durée
		effect.tick()

		if effect.is_expired():
			expired.append(effect)

	# Retirer les effets expirés
	for effect in expired:
		remove_effect(effect)


func _process_effect(effect: StatusEffect) -> Dictionary:
	"""Traite un effet individuel.

	Args:
		effect: L'effet à traiter

	Returns:
		Dictionnaire avec les résultats
	"""
	var result := {}

	match effect.effect_type:
		StatusEffect.EffectType.POISON:
			result["damage"] = effect.power
			effect.effect_triggered.emit(effect, effect.power)

		StatusEffect.EffectType.BURN:
			result["damage"] = effect.power
			effect.effect_triggered.emit(effect, effect.power)

		StatusEffect.EffectType.BLEED:
			# Dégâts = base * stacks
			var damage := effect.get_total_power()
			result["damage"] = damage
			effect.effect_triggered.emit(effect, damage)

		StatusEffect.EffectType.REGEN:
			result["heal"] = effect.power
			effect.effect_triggered.emit(effect, effect.power)

	return result


# =============================================================================
# ÉVÉNEMENTS DE COMBAT
# =============================================================================

func process_on_damage(incoming_damage: int) -> int:
	"""Traite les effets déclenchés par des dégâts.

	Args:
		incoming_damage: Dégâts entrants

	Returns:
		Dégâts modifiés après effets
	"""
	var modified_damage := incoming_damage

	for effect in active_effects:
		if effect.trigger_time != StatusEffect.TriggerTime.ON_DAMAGE:
			continue

		match effect.effect_type:
			StatusEffect.EffectType.SHIELD:
				# Absorber les dégâts
				var absorbed := mini(effect.power, modified_damage)
				effect.power -= absorbed
				modified_damage -= absorbed
				effect.effect_triggered.emit(effect, absorbed)

				if effect.power <= 0:
					remove_effect(effect)

			StatusEffect.EffectType.MIRACLE:
				# Si les dégâts tueraient l'unité
				if owner_unit and modified_damage >= owner_unit.current_hp:
					modified_damage = owner_unit.current_hp - 1
					effect.effect_triggered.emit(effect, 1)
					remove_effect(effect)
					print("[StatusEffect] Miracle déclenché!")

	return modified_damage


func process_on_attack(target: Unit) -> Dictionary:
	"""Traite les effets déclenchés lors d'une attaque.

	Args:
		target: La cible de l'attaque

	Returns:
		Dictionnaire avec les modifications
	"""
	var result := {
		"bonus_damage": 0,
		"bonus_crit": 0
	}

	for effect in active_effects:
		if effect.trigger_time != StatusEffect.TriggerTime.ON_ATTACK:
			continue

		# Ajouter des effets spéciaux d'attaque ici

	return result


# =============================================================================
# VÉRIFICATIONS D'ÉTAT
# =============================================================================

func can_act() -> bool:
	"""Vérifie si l'unité peut agir."""
	for effect in active_effects:
		if effect.prevents_action():
			return false
	return true


func can_move() -> bool:
	"""Vérifie si l'unité peut se déplacer."""
	for effect in active_effects:
		if effect.prevents_movement():
			return false
	return true


func can_use_magic() -> bool:
	"""Vérifie si l'unité peut utiliser la magie."""
	for effect in active_effects:
		if effect.prevents_magic():
			return false
	return true


func has_effect(effect_type: StatusEffect.EffectType) -> bool:
	"""Vérifie si l'unité a un effet spécifique.

	Args:
		effect_type: Type d'effet à vérifier

	Returns:
		true si l'effet est actif
	"""
	for effect in active_effects:
		if effect.effect_type == effect_type:
			return true
	return false


func get_effect_of_type(effect_type: StatusEffect.EffectType) -> StatusEffect:
	"""Retourne l'effet d'un type spécifique.

	Args:
		effect_type: Type d'effet

	Returns:
		L'effet ou null
	"""
	for effect in active_effects:
		if effect.effect_type == effect_type:
			return effect
	return null


# =============================================================================
# MODIFICATEURS DE STATS
# =============================================================================

func get_stat_modifier(stat_name: String) -> int:
	"""Calcule le modificateur total pour une stat.

	Args:
		stat_name: Nom de la stat

	Returns:
		Somme de tous les modificateurs
	"""
	var total := 0
	for effect in active_effects:
		total += effect.get_stat_modifier(stat_name)
	return total


func get_strength_modifier() -> int:
	return get_stat_modifier("strength")


func get_speed_modifier() -> int:
	return get_stat_modifier("speed")


func get_defense_modifier() -> int:
	return get_stat_modifier("defense")


func get_resistance_modifier() -> int:
	return get_stat_modifier("resistance")


func get_luck_modifier() -> int:
	return get_stat_modifier("luck")


# =============================================================================
# AFFICHAGE
# =============================================================================

func get_active_effect_names() -> Array[String]:
	"""Retourne les noms des effets actifs.

	Returns:
		Array des noms
	"""
	var names: Array[String] = []
	for effect in active_effects:
		var name_str := effect.display_name
		if effect.turns_remaining > 0:
			name_str += " (%d)" % effect.turns_remaining
		names.append(name_str)
	return names


func get_effect_count() -> int:
	"""Retourne le nombre d'effets actifs."""
	return active_effects.size()


func get_debuff_count() -> int:
	"""Retourne le nombre de debuffs actifs."""
	var count := 0
	for effect in active_effects:
		if effect.is_debuff():
			count += 1
	return count


func get_buff_count() -> int:
	"""Retourne le nombre de buffs actifs."""
	var count := 0
	for effect in active_effects:
		if effect.is_buff():
			count += 1
	return count


# =============================================================================
# CALLBACKS
# =============================================================================

func _on_effect_expired(effect: StatusEffect) -> void:
	"""Appelé quand un effet expire."""
	remove_effect(effect)
