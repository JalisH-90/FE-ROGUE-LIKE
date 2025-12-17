class_name CombatCalculator
extends RefCounted
## CombatCalculator.gd - Calculs de combat style Fire Emblem GBA
##
## Classe statique contenant toutes les formules de combat.
## Utilisation : var result = CombatCalculator.calculate_combat(attacker, defender)

# =============================================================================
# CONSTANTES DE COMBAT
# =============================================================================
## Bonus de dégâts du triangle des armes
const TRIANGLE_DAMAGE_BONUS: int = 1
## Bonus de précision du triangle des armes
const TRIANGLE_HIT_BONUS: int = 15
## Différence de vitesse requise pour doubler
const DOUBLE_ATTACK_THRESHOLD: int = 4
## Multiplicateur de dégâts critiques
const CRITICAL_MULTIPLIER: int = 3
## Multiplicateur d'efficacité (armes anti-cavalerie, etc.)
const EFFECTIVENESS_MULTIPLIER: int = 3
## Dégâts minimum garantis
const MINIMUM_DAMAGE: int = 0

# =============================================================================
# STRUCTURE DE RÉSULTAT DE COMBAT
# =============================================================================
## Résultat d'une prévision de combat
class CombatForecast:
	## Dégâts par coup de l'attaquant
	var attacker_damage: int = 0
	## Chance de toucher de l'attaquant (0-100)
	var attacker_hit: int = 0
	## Chance de critique de l'attaquant (0-100)
	var attacker_crit: int = 0
	## L'attaquant peut doubler ?
	var attacker_doubles: bool = false
	## Nombre d'attaques de l'attaquant
	var attacker_attacks: int = 1

	## Dégâts par coup du défenseur
	var defender_damage: int = 0
	## Chance de toucher du défenseur (0-100)
	var defender_hit: int = 0
	## Chance de critique du défenseur (0-100)
	var defender_crit: int = 0
	## Le défenseur peut contre-attaquer ?
	var defender_can_counter: bool = false
	## Le défenseur peut doubler ?
	var defender_doubles: bool = false
	## Nombre d'attaques du défenseur
	var defender_attacks: int = 0

	## Bonus/malus du triangle pour l'attaquant (-1, 0, ou +1)
	var triangle_advantage: int = 0

	func get_summary() -> String:
		var atk_str := "Attaquant: %d dmg, %d%% hit, %d%% crit" % [attacker_damage, attacker_hit, attacker_crit]
		if attacker_doubles:
			atk_str += " x2"

		var def_str := "Défenseur: "
		if defender_can_counter:
			def_str += "%d dmg, %d%% hit, %d%% crit" % [defender_damage, defender_hit, defender_crit]
			if defender_doubles:
				def_str += " x2"
		else:
			def_str += "Ne peut pas contre-attaquer"

		return atk_str + "\n" + def_str


## Résultat d'une attaque individuelle
class AttackResult:
	var hit: bool = false
	var damage: int = 0
	var critical: bool = false
	var killed: bool = false


## Résultat complet d'un combat
class CombatResult:
	var attacks: Array[AttackResult] = []
	var attacker_final_hp: int = 0
	var defender_final_hp: int = 0
	var attacker_died: bool = false
	var defender_died: bool = false
	var experience_gained: int = 0
	var total_damage_dealt: int = 0

# =============================================================================
# TRIANGLE DES ARMES
# =============================================================================

static func get_weapon_triangle(attacker_type: WeaponData.WeaponType, defender_type: WeaponData.WeaponType) -> int:
	"""Calcule l'avantage du triangle des armes.

	Épée > Hache > Lance > Épée

	Args:
		attacker_type: Type d'arme de l'attaquant
		defender_type: Type d'arme du défenseur

	Returns:
		+1 si avantage, -1 si désavantage, 0 si neutre
	"""
	# Armes hors triangle
	if attacker_type in [WeaponData.WeaponType.BOW, WeaponData.WeaponType.MAGIC, WeaponData.WeaponType.STAFF]:
		return 0
	if defender_type in [WeaponData.WeaponType.BOW, WeaponData.WeaponType.MAGIC, WeaponData.WeaponType.STAFF]:
		return 0

	# Triangle : Épée > Hache > Lance > Épée
	match attacker_type:
		WeaponData.WeaponType.SWORD:
			if defender_type == WeaponData.WeaponType.AXE:
				return 1  # Épée bat Hache
			elif defender_type == WeaponData.WeaponType.LANCE:
				return -1  # Épée perd contre Lance

		WeaponData.WeaponType.AXE:
			if defender_type == WeaponData.WeaponType.LANCE:
				return 1  # Hache bat Lance
			elif defender_type == WeaponData.WeaponType.SWORD:
				return -1  # Hache perd contre Épée

		WeaponData.WeaponType.LANCE:
			if defender_type == WeaponData.WeaponType.SWORD:
				return 1  # Lance bat Épée
			elif defender_type == WeaponData.WeaponType.AXE:
				return -1  # Lance perd contre Hache

	return 0  # Même type ou hors triangle

# =============================================================================
# CALCULS DE VITESSE D'ATTAQUE
# =============================================================================

static func calculate_attack_speed(unit_stats: UnitStats, weapon: WeaponData) -> int:
	"""Calcule la vitesse d'attaque effective.

	Vitesse d'attaque = Vitesse - max(0, Poids arme - Constitution)

	Args:
		unit_stats: Stats de l'unité
		weapon: Arme équipée

	Returns:
		Vitesse d'attaque effective
	"""
	if not weapon:
		return unit_stats.speed

	var weight_penalty: int = maxi(0, weapon.weight - unit_stats.constitution)
	return unit_stats.speed - weight_penalty


static func can_double_attack(attacker_stats: UnitStats, attacker_weapon: WeaponData,
							   defender_stats: UnitStats, defender_weapon: WeaponData) -> bool:
	"""Vérifie si l'attaquant peut effectuer une double attaque.

	Double si : Vitesse attaquant - Vitesse défenseur >= 4

	Returns:
		true si double attaque possible
	"""
	var atk_speed := calculate_attack_speed(attacker_stats, attacker_weapon)
	var def_speed := calculate_attack_speed(defender_stats, defender_weapon)

	return (atk_speed - def_speed) >= DOUBLE_ATTACK_THRESHOLD

# =============================================================================
# CALCULS DE DÉGÂTS
# =============================================================================

static func calculate_damage(attacker_stats: UnitStats, attacker_weapon: WeaponData,
							  defender_stats: UnitStats, defender_weapon: WeaponData) -> int:
	"""Calcule les dégâts d'une attaque.

	Physique : (Force + Mt + Triangle) - Défense
	Magique  : (Magie + Mt) - Résistance

	Args:
		attacker_stats: Stats de l'attaquant
		attacker_weapon: Arme de l'attaquant
		defender_stats: Stats du défenseur
		defender_weapon: Arme du défenseur (pour le triangle)

	Returns:
		Dégâts infligés (minimum 0)
	"""
	if not attacker_weapon:
		return 0

	var attack_power: int = 0
	var defense_value: int = 0

	# Calculer la puissance d'attaque selon le type de dégâts
	if attacker_weapon.damage_type == WeaponData.DamageType.PHYSICAL:
		attack_power = attacker_stats.strength + attacker_weapon.might
		defense_value = defender_stats.defense
	else:  # MAGICAL
		attack_power = attacker_stats.magic + attacker_weapon.might
		defense_value = defender_stats.resistance

	# Bonus du triangle des armes
	var triangle := 0
	if defender_weapon:
		triangle = get_weapon_triangle(attacker_weapon.weapon_type, defender_weapon.weapon_type)
		attack_power += triangle * TRIANGLE_DAMAGE_BONUS

	# Bonus d'efficacité
	var effectiveness := 1
	if _check_effectiveness(attacker_weapon, defender_stats):
		effectiveness = EFFECTIVENESS_MULTIPLIER

	# Calcul final
	var damage: int = (attack_power * effectiveness) - defense_value
	return maxi(damage, MINIMUM_DAMAGE)


static func _check_effectiveness(weapon: WeaponData, defender_stats: UnitStats) -> bool:
	"""Vérifie si l'arme est efficace contre le type d'unité."""
	if weapon.effective_cavalry and defender_stats.unit_class == UnitStats.UnitClass.CAVALRY:
		return true
	if weapon.effective_flying and defender_stats.unit_class == UnitStats.UnitClass.FLYING:
		return true
	if weapon.effective_armored and defender_stats.unit_class == UnitStats.UnitClass.ARMORED:
		return true
	# Les arcs sont toujours efficaces contre les volants
	if weapon.weapon_type == WeaponData.WeaponType.BOW and defender_stats.unit_class == UnitStats.UnitClass.FLYING:
		return true
	return false

# =============================================================================
# CALCULS DE PRÉCISION
# =============================================================================

static func calculate_hit_rate(attacker_stats: UnitStats, attacker_weapon: WeaponData,
								defender_stats: UnitStats, defender_weapon: WeaponData) -> int:
	"""Calcule la chance de toucher.

	Hit Rate = (Arme Hit + Skill*2 + Luck/2 + Triangle) - (Défenseur Speed*2 + Luck)

	Returns:
		Chance de toucher (0-100, clampée)
	"""
	if not attacker_weapon:
		return 0

	# Précision de l'attaquant
	var attacker_hit: int = attacker_weapon.hit
	attacker_hit += attacker_stats.skill * 2
	@warning_ignore("integer_division")
	attacker_hit += attacker_stats.luck / 2

	# Bonus du triangle
	var triangle := 0
	if defender_weapon:
		triangle = get_weapon_triangle(attacker_weapon.weapon_type, defender_weapon.weapon_type)
		attacker_hit += triangle * TRIANGLE_HIT_BONUS

	# Esquive du défenseur
	var defender_avoid: int = calculate_attack_speed(defender_stats, defender_weapon) * 2
	defender_avoid += defender_stats.luck

	# Calcul final
	var hit_rate: int = attacker_hit - defender_avoid
	return clampi(hit_rate, 0, 100)


static func calculate_crit_rate(attacker_stats: UnitStats, attacker_weapon: WeaponData,
								 defender_stats: UnitStats) -> int:
	"""Calcule la chance de coup critique.

	Crit Rate = (Arme Crit + Skill/2) - Luck défenseur

	Returns:
		Chance de critique (0-100, clampée)
	"""
	if not attacker_weapon:
		return 0

	var crit: int = attacker_weapon.crit
	@warning_ignore("integer_division")
	crit += attacker_stats.skill / 2

	# Évitement de critique du défenseur
	var crit_avoid: int = defender_stats.luck

	var crit_rate: int = crit - crit_avoid
	return clampi(crit_rate, 0, 100)

# =============================================================================
# PRÉVISION DE COMBAT
# =============================================================================

static func calculate_combat_forecast(attacker_stats: UnitStats, attacker_weapon: WeaponData,
									   defender_stats: UnitStats, defender_weapon: WeaponData,
									   distance: int) -> CombatForecast:
	"""Calcule une prévision complète du combat.

	Args:
		attacker_stats: Stats de l'attaquant
		attacker_weapon: Arme de l'attaquant
		defender_stats: Stats du défenseur
		defender_weapon: Arme du défenseur
		distance: Distance entre les unités

	Returns:
		CombatForecast avec toutes les informations
	"""
	var forecast := CombatForecast.new()

	# Vérifier que l'attaquant a une arme
	if not attacker_weapon:
		return forecast

	# Triangle des armes
	if defender_weapon:
		forecast.triangle_advantage = get_weapon_triangle(attacker_weapon.weapon_type, defender_weapon.weapon_type)

	# === Stats de l'attaquant ===
	forecast.attacker_damage = calculate_damage(attacker_stats, attacker_weapon, defender_stats, defender_weapon)
	forecast.attacker_hit = calculate_hit_rate(attacker_stats, attacker_weapon, defender_stats, defender_weapon)
	forecast.attacker_crit = calculate_crit_rate(attacker_stats, attacker_weapon, defender_stats)
	forecast.attacker_doubles = can_double_attack(attacker_stats, attacker_weapon, defender_stats, defender_weapon)
	forecast.attacker_attacks = 2 if forecast.attacker_doubles else 1

	# === Stats du défenseur (contre-attaque) ===
	if defender_weapon and defender_weapon.is_in_range(distance):
		forecast.defender_can_counter = true
		forecast.defender_damage = calculate_damage(defender_stats, defender_weapon, attacker_stats, attacker_weapon)
		forecast.defender_hit = calculate_hit_rate(defender_stats, defender_weapon, attacker_stats, attacker_weapon)
		forecast.defender_crit = calculate_crit_rate(defender_stats, defender_weapon, attacker_stats)
		forecast.defender_doubles = can_double_attack(defender_stats, defender_weapon, attacker_stats, attacker_weapon)
		forecast.defender_attacks = 2 if forecast.defender_doubles else 1

	return forecast

# =============================================================================
# RÉSOLUTION DE COMBAT
# =============================================================================

static func resolve_combat(attacker_stats: UnitStats, attacker_weapon: WeaponData,
						   defender_stats: UnitStats, defender_weapon: WeaponData,
						   attacker_hp: int, defender_hp: int, distance: int) -> CombatResult:
	"""Résout un combat complet avec jets de dés.

	Ordre des attaques (FE style):
	1. Attaquant frappe
	2. Défenseur contre-attaque (si possible)
	3. Attaquant double (si applicable)
	4. Défenseur double (si applicable)

	Returns:
		CombatResult avec le résultat complet
	"""
	var result := CombatResult.new()
	result.attacker_final_hp = attacker_hp
	result.defender_final_hp = defender_hp

	var forecast := calculate_combat_forecast(attacker_stats, attacker_weapon,
											   defender_stats, defender_weapon, distance)

	# Fonction locale pour résoudre une attaque
	var resolve_attack := func(damage: int, hit: int, crit: int, target_hp: int) -> Array:
		var attack := AttackResult.new()
		var new_hp := target_hp

		# Jet de toucher (utilise le système "2RN" de FE pour plus de prédictibilité)
		@warning_ignore("integer_division")
		var hit_roll: int = (randi() % 100 + randi() % 100) / 2  # Moyenne de 2 jets
		attack.hit = hit_roll < hit

		if attack.hit:
			# Jet de critique
			var crit_roll: int = randi() % 100
			attack.critical = crit_roll < crit

			# Calcul des dégâts
			attack.damage = damage
			if attack.critical:
				attack.damage *= CRITICAL_MULTIPLIER

			new_hp = maxi(0, new_hp - attack.damage)
			attack.killed = new_hp <= 0

		return [attack, new_hp]

	# === Première attaque de l'attaquant ===
	var atk_result: Array = resolve_attack.call(forecast.attacker_damage, forecast.attacker_hit,
												 forecast.attacker_crit, result.defender_final_hp)
	result.attacks.append(atk_result[0])
	result.defender_final_hp = atk_result[1]

	if result.defender_final_hp <= 0:
		result.defender_died = true
		result.total_damage_dealt = defender_hp - result.defender_final_hp
		return result

	# === Contre-attaque du défenseur ===
	if forecast.defender_can_counter:
		var def_result: Array = resolve_attack.call(forecast.defender_damage, forecast.defender_hit,
													 forecast.defender_crit, result.attacker_final_hp)
		result.attacks.append(def_result[0])
		result.attacker_final_hp = def_result[1]

		if result.attacker_final_hp <= 0:
			result.attacker_died = true
			result.total_damage_dealt = defender_hp - result.defender_final_hp
			return result

	# === Double attaque de l'attaquant ===
	if forecast.attacker_doubles and result.defender_final_hp > 0:
		var atk_result2: Array = resolve_attack.call(forecast.attacker_damage, forecast.attacker_hit,
													  forecast.attacker_crit, result.defender_final_hp)
		result.attacks.append(atk_result2[0])
		result.defender_final_hp = atk_result2[1]

		if result.defender_final_hp <= 0:
			result.defender_died = true
			result.total_damage_dealt = defender_hp - result.defender_final_hp
			return result

	# === Double contre-attaque du défenseur ===
	if forecast.defender_can_counter and forecast.defender_doubles and result.attacker_final_hp > 0:
		var def_result2: Array = resolve_attack.call(forecast.defender_damage, forecast.defender_hit,
													  forecast.defender_crit, result.attacker_final_hp)
		result.attacks.append(def_result2[0])
		result.attacker_final_hp = def_result2[1]

		if result.attacker_final_hp <= 0:
			result.attacker_died = true

	result.total_damage_dealt = defender_hp - result.defender_final_hp
	return result

# =============================================================================
# CALCUL D'EXPÉRIENCE
# =============================================================================

static func calculate_experience(attacker_level: int, defender_level: int,
								  killed: bool, is_boss: bool = false) -> int:
	"""Calcule l'expérience gagnée.

	Formule simplifiée inspirée de FE.

	Returns:
		Points d'expérience (0-100)
	"""
	var base_exp: int = 10

	# Bonus/malus selon la différence de niveau
	var level_diff: int = defender_level - attacker_level
	base_exp += level_diff * 3

	# Bonus pour kill
	if killed:
		base_exp += 20
		if is_boss:
			base_exp += 30

	return clampi(base_exp, 1, 100)

# =============================================================================
# COMBAT AVEC SKILLS ET TRAITS
# =============================================================================

static func calculate_combat_forecast_with_skills(attacker: Unit, defender: Unit,
												   distance: int) -> CombatForecast:
	"""Calcule une prévision de combat en tenant compte des skills et traits.

	Args:
		attacker: Unité attaquante
		defender: Unité défenseuse
		distance: Distance entre les unités

	Returns:
		CombatForecast avec toutes les informations (incluant skills/traits)
	"""
	var forecast := CombatForecast.new()

	if not attacker.equipped_weapon:
		return forecast

	# Créer le contexte de combat
	var combat_ctx := SkillManager.CombatContext.new(
		attacker, defender, distance,
		attacker.team == Unit.Team.PLAYER
	)

	# Créer des stats temporaires avec modificateurs
	var atk_stats := SkillManager.create_combat_stats(
		attacker, combat_ctx.attacker_context,
		combat_ctx.attacker_trait_mods, combat_ctx.attacker_skill_mods
	)
	var def_stats := SkillManager.create_combat_stats(
		defender, combat_ctx.defender_context,
		combat_ctx.defender_trait_mods, combat_ctx.defender_skill_mods
	)

	# Triangle des armes
	if defender.equipped_weapon:
		forecast.triangle_advantage = get_weapon_triangle(
			attacker.equipped_weapon.weapon_type,
			defender.equipped_weapon.weapon_type
		)

	# === Stats de l'attaquant ===
	var base_atk_damage := calculate_damage(atk_stats, attacker.equipped_weapon,
											 def_stats, defender.equipped_weapon)
	forecast.attacker_damage = SkillManager.apply_damage_modifiers(
		base_atk_damage, attacker, defender,
		combat_ctx.attacker_context, combat_ctx.attacker_combat_trait_mods
	)

	var base_atk_hit := calculate_hit_rate(atk_stats, attacker.equipped_weapon,
											def_stats, defender.equipped_weapon)
	forecast.attacker_hit = SkillManager.apply_hit_modifiers(
		base_atk_hit, combat_ctx.attacker_combat_trait_mods,
		combat_ctx.defender_combat_trait_mods
	)

	var base_atk_crit := calculate_crit_rate(atk_stats, attacker.equipped_weapon, def_stats)
	forecast.attacker_crit = SkillManager.apply_crit_modifiers(
		base_atk_crit, attacker, combat_ctx.attacker_combat_trait_mods,
		combat_ctx.defender_combat_trait_mods
	)

	forecast.attacker_doubles = can_double_attack(atk_stats, attacker.equipped_weapon,
												   def_stats, defender.equipped_weapon)
	forecast.attacker_attacks = 2 if forecast.attacker_doubles else 1

	# Brave effect (double les attaques)
	if combat_ctx.attacker_brave:
		forecast.attacker_attacks *= 2

	# === Stats du défenseur (contre-attaque) ===
	if defender.equipped_weapon and SkillManager.can_counter_at_range(defender, distance):
		forecast.defender_can_counter = true

		var base_def_damage := calculate_damage(def_stats, defender.equipped_weapon,
												 atk_stats, attacker.equipped_weapon)
		forecast.defender_damage = SkillManager.apply_damage_modifiers(
			base_def_damage, defender, attacker,
			combat_ctx.defender_context, combat_ctx.defender_combat_trait_mods
		)

		var base_def_hit := calculate_hit_rate(def_stats, defender.equipped_weapon,
												atk_stats, attacker.equipped_weapon)
		forecast.defender_hit = SkillManager.apply_hit_modifiers(
			base_def_hit, combat_ctx.defender_combat_trait_mods,
			combat_ctx.attacker_combat_trait_mods
		)

		var base_def_crit := calculate_crit_rate(def_stats, defender.equipped_weapon, atk_stats)
		forecast.defender_crit = SkillManager.apply_crit_modifiers(
			base_def_crit, defender, combat_ctx.defender_combat_trait_mods,
			combat_ctx.attacker_combat_trait_mods
		)

		forecast.defender_doubles = can_double_attack(def_stats, defender.equipped_weapon,
													   atk_stats, attacker.equipped_weapon)
		forecast.defender_attacks = 2 if forecast.defender_doubles else 1

		if combat_ctx.defender_brave:
			forecast.defender_attacks *= 2

	return forecast


static func resolve_combat_with_skills(attacker: Unit, defender: Unit,
									   distance: int) -> CombatResult:
	"""Résout un combat complet en tenant compte des skills et traits.

	Args:
		attacker: Unité attaquante
		defender: Unité défenseuse
		distance: Distance entre les unités

	Returns:
		CombatResult avec le résultat complet
	"""
	var result := CombatResult.new()
	result.attacker_final_hp = attacker.current_hp
	result.defender_final_hp = defender.current_hp

	if not attacker.equipped_weapon:
		return result

	# Créer le contexte de combat
	var combat_ctx := SkillManager.CombatContext.new(
		attacker, defender, distance,
		attacker.team == Unit.Team.PLAYER
	)

	# Créer des stats temporaires
	var atk_stats := SkillManager.create_combat_stats(
		attacker, combat_ctx.attacker_context,
		combat_ctx.attacker_trait_mods, combat_ctx.attacker_skill_mods
	)
	var def_stats := SkillManager.create_combat_stats(
		defender, combat_ctx.defender_context,
		combat_ctx.defender_trait_mods, combat_ctx.defender_skill_mods
	)

	# Calculer la prévision
	var forecast := calculate_combat_forecast_with_skills(attacker, defender, distance)

	# Déterminer l'ordre des attaques
	var attack_order := SkillManager.get_attack_order(
		combat_ctx, forecast.attacker_doubles,
		forecast.defender_doubles, forecast.defender_can_counter
	)

	# Fonction locale pour résoudre une attaque
	var resolve_attack := func(is_attacker: bool, damage: int, hit: int, crit: int,
							   target_hp: int, atk_unit: Unit, def_unit: Unit) -> Array:
		var attack := AttackResult.new()
		var new_hp := target_hp

		# Jet de toucher (système 2RN)
		@warning_ignore("integer_division")
		var hit_roll: int = (randi() % 100 + randi() % 100) / 2
		attack.hit = hit_roll < hit

		if attack.hit:
			# Jet de critique
			var crit_roll: int = randi() % 100
			attack.critical = crit_roll < crit

			# Calcul des dégâts
			attack.damage = damage
			if attack.critical:
				attack.damage *= CRITICAL_MULTIPLIER

			# Appliquer les réductions de dégâts
			var def_context: Dictionary
			var def_combat_mods: Dictionary
			if is_attacker:
				def_context = combat_ctx.defender_context
				def_combat_mods = combat_ctx.defender_combat_trait_mods
			else:
				def_context = combat_ctx.attacker_context
				def_combat_mods = combat_ctx.attacker_combat_trait_mods

			attack.damage = SkillManager.apply_damage_reduction(
				attack.damage, def_unit, def_context, def_combat_mods
			)

			# Vérifier les effets de survie
			var survival := SkillManager.check_survival_effects(def_unit, attack.damage, new_hp)
			if survival.survives:
				new_hp = survival.final_hp
				print("[Skill] %s active %s!" % [def_unit.unit_name, survival.effect_name])
			else:
				new_hp = maxi(0, new_hp - attack.damage)

			attack.killed = new_hp <= 0

		return [attack, new_hp]

	# Exécuter les attaques dans l'ordre
	for phase in attack_order:
		# Vérifier que les deux unités sont encore en vie
		if result.attacker_final_hp <= 0 or result.defender_final_hp <= 0:
			break

		var is_attacker_attacking: bool = phase in [
			SkillManager.AttackPhase.ATTACKER_FIRST,
			SkillManager.AttackPhase.ATTACKER_DOUBLE,
			SkillManager.AttackPhase.ATTACKER_BRAVE
		]

		if is_attacker_attacking:
			var atk_result: Array = resolve_attack.call(
				true, forecast.attacker_damage, forecast.attacker_hit,
				forecast.attacker_crit, result.defender_final_hp, attacker, defender
			)
			result.attacks.append(atk_result[0])
			result.defender_final_hp = atk_result[1]

			if result.defender_final_hp <= 0:
				result.defender_died = true
		else:
			var def_result: Array = resolve_attack.call(
				false, forecast.defender_damage, forecast.defender_hit,
				forecast.defender_crit, result.attacker_final_hp, defender, attacker
			)
			result.attacks.append(def_result[0])
			result.attacker_final_hp = def_result[1]

			if result.attacker_final_hp <= 0:
				result.attacker_died = true

	# Calculer les dégâts totaux
	result.total_damage_dealt = defender.current_hp - result.defender_final_hp

	# Appliquer les effets post-combat
	if not result.attacker_died:
		SkillManager.apply_post_combat_effects(attacker, result.defender_died)
	if not result.defender_died:
		SkillManager.apply_post_combat_effects(defender, result.attacker_died)

	# Réinitialiser les flags de combat
	SkillManager.reset_combat_flags(attacker)
	SkillManager.reset_combat_flags(defender)

	return result
