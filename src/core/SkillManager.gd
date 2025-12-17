class_name SkillManager
extends RefCounted
## SkillManager.gd - Gestion des skills en combat
##
## Classe statique qui gère l'activation et l'application des skills
## pendant les combats. Supporte les effets spéciaux comme Vantage,
## Desperation, Miracle, etc.

# =============================================================================
# EFFETS SPÉCIAUX DE COMBAT
# =============================================================================

## Effets qui modifient l'ordre des attaques
const PRIORITY_EFFECTS := ["vantage", "desperation"]
## Effets qui modifient le nombre d'attaques
const ATTACK_COUNT_EFFECTS := ["brave_effect"]
## Effets de survie
const SURVIVAL_EFFECTS := ["miracle", "survive_lethal"]

# =============================================================================
# STRUCTURE DE CONTEXTE DE COMBAT ÉTENDU
# =============================================================================

class CombatContext:
	var attacker: Unit
	var defender: Unit
	var distance: int
	var is_player_phase: bool

	# Contextes pour chaque unité
	var attacker_context: Dictionary
	var defender_context: Dictionary

	# Modificateurs calculés
	var attacker_skill_mods: Dictionary
	var defender_skill_mods: Dictionary
	var attacker_trait_mods: Dictionary
	var defender_trait_mods: Dictionary
	var attacker_combat_trait_mods: Dictionary
	var defender_combat_trait_mods: Dictionary

	# Effets spéciaux actifs
	var attacker_vantage: bool = false
	var attacker_desperation: bool = false
	var defender_vantage: bool = false
	var defender_desperation: bool = false
	var attacker_brave: bool = false
	var defender_brave: bool = false

	func _init(atk: Unit, def: Unit, dist: int, player_phase: bool) -> void:
		attacker = atk
		defender = def
		distance = dist
		is_player_phase = player_phase

		_calculate_contexts()
		_calculate_modifiers()
		_check_special_effects()

	func _calculate_contexts() -> void:
		attacker_context = attacker.get_skill_context(true, defender)
		defender_context = defender.get_skill_context(false, attacker)

	func _calculate_modifiers() -> void:
		attacker_skill_mods = attacker.get_skill_stat_modifiers(attacker_context)
		defender_skill_mods = defender.get_skill_stat_modifiers(defender_context)
		attacker_trait_mods = attacker.get_trait_stat_modifiers()
		defender_trait_mods = defender.get_trait_stat_modifiers()
		attacker_combat_trait_mods = attacker.get_trait_combat_modifiers()
		defender_combat_trait_mods = defender.get_trait_combat_modifiers()

	func _check_special_effects() -> void:
		# Vérifier Vantage (attaque en premier quand HP < seuil)
		var atk_hp_percent := (float(attacker.current_hp) / float(attacker.max_hp)) * 100.0
		var def_hp_percent := (float(defender.current_hp) / float(defender.max_hp)) * 100.0

		attacker_vantage = attacker.has_trait_effect("vantage") and atk_hp_percent < 75.0
		defender_vantage = defender.has_trait_effect("vantage") and def_hp_percent < 75.0

		# Vérifier Desperation (double attaque consécutive quand HP < seuil)
		attacker_desperation = attacker.has_trait_effect("desperation") and atk_hp_percent < 75.0
		defender_desperation = defender.has_trait_effect("desperation") and def_hp_percent < 75.0

		# Vérifier Brave (double attaque à l'initiation)
		attacker_brave = attacker.has_trait_effect("brave_effect")
		defender_brave = defender.has_trait_effect("brave_effect")

# =============================================================================
# CALCUL DES STATS EFFECTIVES
# =============================================================================

static func get_effective_strength(unit: Unit, context: Dictionary, trait_mods: Dictionary, skill_mods: Dictionary) -> int:
	"""Calcule la force effective avec tous les modificateurs."""
	var base := unit.strength
	base += trait_mods.get("str", 0)
	base += skill_mods.get("atk", 0)
	return base


static func get_effective_magic(unit: Unit, context: Dictionary, trait_mods: Dictionary, skill_mods: Dictionary) -> int:
	"""Calcule la magie effective avec tous les modificateurs."""
	var base := unit.magic
	base += trait_mods.get("mag", 0)
	# Les skills utilisent "atk" pour les deux types
	return base


static func get_effective_speed(unit: Unit, context: Dictionary, trait_mods: Dictionary, skill_mods: Dictionary) -> int:
	"""Calcule la vitesse effective avec tous les modificateurs."""
	var base := unit.speed
	base += trait_mods.get("spd", 0)
	base += skill_mods.get("spd", 0)
	return base


static func get_effective_defense(unit: Unit, context: Dictionary, trait_mods: Dictionary, skill_mods: Dictionary) -> int:
	"""Calcule la défense effective avec tous les modificateurs."""
	var base := unit.defense
	base += trait_mods.get("def", 0)
	base += skill_mods.get("def", 0)
	return base


static func get_effective_resistance(unit: Unit, context: Dictionary, trait_mods: Dictionary, skill_mods: Dictionary) -> int:
	"""Calcule la résistance effective avec tous les modificateurs."""
	var base := unit.resistance
	base += trait_mods.get("res", 0)
	base += skill_mods.get("res", 0)
	return base


static func get_effective_skill(unit: Unit, trait_mods: Dictionary) -> int:
	"""Calcule le skill effectif."""
	return unit.skill + trait_mods.get("skl", 0)


static func get_effective_luck(unit: Unit, trait_mods: Dictionary) -> int:
	"""Calcule la chance effective."""
	return unit.luck + trait_mods.get("lck", 0)

# =============================================================================
# CRÉATION DE STATS TEMPORAIRES POUR LE COMBAT
# =============================================================================

static func create_combat_stats(unit: Unit, context: Dictionary, trait_mods: Dictionary,
								skill_mods: Dictionary) -> UnitStats:
	"""Crée un UnitStats temporaire avec tous les modificateurs appliqués.

	Cette fonction permet d'utiliser CombatCalculator sans le modifier.
	"""
	var temp_stats := UnitStats.new()

	# Copier les stats de base
	temp_stats.hp_max = unit.max_hp + trait_mods.get("hp", 0)
	temp_stats.strength = get_effective_strength(unit, context, trait_mods, skill_mods)
	temp_stats.magic = get_effective_magic(unit, context, trait_mods, skill_mods)
	temp_stats.skill = get_effective_skill(unit, trait_mods)
	temp_stats.speed = get_effective_speed(unit, context, trait_mods, skill_mods)
	temp_stats.luck = get_effective_luck(unit, trait_mods)
	temp_stats.defense = get_effective_defense(unit, context, trait_mods, skill_mods)
	temp_stats.resistance = get_effective_resistance(unit, context, trait_mods, skill_mods)
	temp_stats.movement = unit.movement_range + trait_mods.get("mov", 0)
	temp_stats.constitution = unit.base_stats.constitution if unit.base_stats else 10
	temp_stats.unit_class = unit.base_stats.unit_class if unit.base_stats else UnitStats.UnitClass.INFANTRY

	return temp_stats

# =============================================================================
# GESTION DE L'ORDRE DES ATTAQUES
# =============================================================================

enum AttackPhase {
	ATTACKER_FIRST,
	DEFENDER_COUNTER,
	ATTACKER_DOUBLE,
	DEFENDER_DOUBLE,
	ATTACKER_BRAVE,
	DEFENDER_BRAVE
}

static func get_attack_order(combat_ctx: CombatContext, attacker_doubles: bool,
							 defender_doubles: bool, defender_can_counter: bool) -> Array[AttackPhase]:
	"""Détermine l'ordre des attaques en tenant compte des effets spéciaux.

	Ordre normal: Attaquant -> Défenseur -> Attaquant Double -> Défenseur Double

	Avec Vantage (défenseur): Défenseur -> Attaquant -> ...
	Avec Desperation (attaquant): Attaquant -> Attaquant Double -> Défenseur -> ...
	"""
	var order: Array[AttackPhase] = []

	# Cas spécial: Vantage du défenseur (il attaque en premier)
	if combat_ctx.defender_vantage and defender_can_counter:
		order.append(AttackPhase.DEFENDER_COUNTER)
		order.append(AttackPhase.ATTACKER_FIRST)

		if combat_ctx.attacker_desperation and attacker_doubles:
			# Desperation: double attaque immédiate
			order.append(AttackPhase.ATTACKER_DOUBLE)
			if defender_doubles:
				order.append(AttackPhase.DEFENDER_DOUBLE)
		else:
			if defender_doubles:
				order.append(AttackPhase.DEFENDER_DOUBLE)
			if attacker_doubles:
				order.append(AttackPhase.ATTACKER_DOUBLE)

	# Cas Desperation (attaquant double immédiatement)
	elif combat_ctx.attacker_desperation and attacker_doubles:
		order.append(AttackPhase.ATTACKER_FIRST)
		order.append(AttackPhase.ATTACKER_DOUBLE)
		if defender_can_counter:
			order.append(AttackPhase.DEFENDER_COUNTER)
			if defender_doubles:
				order.append(AttackPhase.DEFENDER_DOUBLE)

	# Ordre normal
	else:
		order.append(AttackPhase.ATTACKER_FIRST)
		if defender_can_counter:
			order.append(AttackPhase.DEFENDER_COUNTER)
		if attacker_doubles:
			order.append(AttackPhase.ATTACKER_DOUBLE)
		if defender_can_counter and defender_doubles:
			order.append(AttackPhase.DEFENDER_DOUBLE)

	# Ajouter les attaques Brave (double à l'initiation)
	if combat_ctx.attacker_brave:
		# Insérer après chaque attaque de l'attaquant
		var brave_positions: Array[int] = []
		for i in range(order.size()):
			if order[i] in [AttackPhase.ATTACKER_FIRST, AttackPhase.ATTACKER_DOUBLE]:
				brave_positions.append(i + 1 + brave_positions.size())
		for pos in brave_positions:
			if pos <= order.size():
				order.insert(pos, AttackPhase.ATTACKER_BRAVE)

	return order

# =============================================================================
# MODIFICATEURS DE DÉGÂTS ET PRÉCISION
# =============================================================================

static func apply_damage_modifiers(base_damage: int, attacker: Unit, defender: Unit,
								   atk_context: Dictionary, atk_combat_mods: Dictionary) -> int:
	"""Applique les modificateurs de dégâts des traits."""
	var damage := base_damage

	# Bonus de dégâts des traits
	damage += atk_combat_mods.get("damage", 0)

	# Bonus de dégâts des skills
	damage += attacker.get_skill_damage_modifier(atk_context)

	# Effet spécial: crit on low hp
	if attacker.has_trait_effect("crit_on_low_hp"):
		var hp_percent := (float(attacker.current_hp) / float(attacker.max_hp)) * 100.0
		if hp_percent < 25.0:
			# Le bonus de crit sera géré ailleurs, mais on peut ajouter des dégâts bonus
			pass

	return maxi(0, damage)


static func apply_damage_reduction(damage: int, defender: Unit, def_context: Dictionary,
								   def_combat_mods: Dictionary) -> int:
	"""Applique les réductions de dégâts."""
	var reduced := float(damage)

	# Réduction en % des traits
	var trait_reduction: float = def_combat_mods.get("damage_received", 0.0)
	if trait_reduction < 0:
		reduced *= (1.0 + trait_reduction)  # trait_reduction est négatif

	# Réduction des skills
	var skill_reduction := defender.get_skill_damage_reduction(def_context)
	if skill_reduction > 0:
		reduced *= (1.0 - skill_reduction)

	return maxi(0, int(reduced))


static func apply_hit_modifiers(base_hit: int, atk_combat_mods: Dictionary,
								def_combat_mods: Dictionary) -> int:
	"""Applique les modificateurs de précision/esquive des traits."""
	var hit := base_hit
	hit += atk_combat_mods.get("hit", 0)
	hit -= def_combat_mods.get("avo", 0)
	return clampi(hit, 0, 100)


static func apply_crit_modifiers(base_crit: int, attacker: Unit, atk_combat_mods: Dictionary,
								 def_combat_mods: Dictionary) -> int:
	"""Applique les modificateurs de critique des traits."""
	var crit := base_crit
	crit += atk_combat_mods.get("crit", 0)
	crit -= def_combat_mods.get("crit_avo", 0)

	# Effet spécial: crit on low hp
	if attacker.has_trait_effect("crit_on_low_hp"):
		var hp_percent := (float(attacker.current_hp) / float(attacker.max_hp)) * 100.0
		if hp_percent < 25.0:
			crit += 50

	return clampi(crit, 0, 100)

# =============================================================================
# EFFETS DE SURVIE
# =============================================================================

static func check_survival_effects(unit: Unit, damage: int, current_hp: int) -> Dictionary:
	"""Vérifie si un effet de survie s'active.

	Returns:
		{"survives": bool, "final_hp": int, "effect_name": String}
	"""
	var result := {"survives": false, "final_hp": current_hp - damage, "effect_name": ""}

	if result.final_hp > 0:
		return result

	# Miracle: survit à 1 HP si HP > 1 avant l'attaque
	if unit.has_trait_effect("miracle") and current_hp > 1:
		# Vérifier le cooldown (stocké en métadonnées)
		if not unit.has_meta("miracle_used"):
			result.survives = true
			result.final_hp = 1
			result.effect_name = "Miracle"
			unit.set_meta("miracle_used", true)
			return result

	# Survive lethal: survit à 1 HP une fois par combat
	if unit.has_trait_effect("survive_lethal"):
		if not unit.has_meta("survive_lethal_used"):
			result.survives = true
			result.final_hp = 1
			result.effect_name = "Survive Lethal"
			unit.set_meta("survive_lethal_used", true)
			return result

	return result

# =============================================================================
# EFFETS POST-COMBAT
# =============================================================================

static func apply_post_combat_effects(unit: Unit, killed_enemy: bool) -> void:
	"""Applique les effets qui se déclenchent après le combat."""

	# Heal on kill
	if killed_enemy and unit.has_trait_effect("heal_on_kill"):
		var heal_amount := int(unit.max_hp * 0.2)  # 20% des HP max
		unit.current_hp = mini(unit.max_hp, unit.current_hp + heal_amount)
		print("[Skill] %s récupère %d HP (Heal on Kill)" % [unit.unit_name, heal_amount])


static func reset_combat_flags(unit: Unit) -> void:
	"""Réinitialise les flags de combat pour la prochaine bataille."""
	if unit.has_meta("miracle_used"):
		unit.remove_meta("miracle_used")
	if unit.has_meta("survive_lethal_used"):
		unit.remove_meta("survive_lethal_used")

# =============================================================================
# EFFETS DE PORTÉE
# =============================================================================

static func get_effective_attack_range(unit: Unit) -> Vector2i:
	"""Retourne la portée d'attaque effective avec les modificateurs.

	Returns:
		Vector2i(range_min, range_max)
	"""
	if not unit.equipped_weapon:
		return Vector2i(1, 1)

	var range_min := unit.equipped_weapon.range_min
	var range_max := unit.equipped_weapon.range_max

	# Extra range (+1 portée max)
	if unit.has_trait_effect("extra_range"):
		range_max += 1

	# Counter all ranges (peut contre-attaquer à toute distance)
	# Cet effet est géré dans can_counter

	return Vector2i(range_min, range_max)


static func can_counter_at_range(unit: Unit, distance: int) -> bool:
	"""Vérifie si l'unité peut contre-attaquer à cette distance."""
	if not unit.equipped_weapon:
		return false

	# Counter all ranges
	if unit.has_trait_effect("counter_all_ranges"):
		return true

	var range := get_effective_attack_range(unit)
	return distance >= range.x and distance <= range.y
