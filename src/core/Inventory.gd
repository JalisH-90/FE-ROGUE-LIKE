class_name Inventory
extends RefCounted
## Inventory.gd - Système d'inventaire pour les unités
##
## Gère les armes et objets équipables d'une unité.
## Inspiré du système Fire Emblem avec slots limités.

# =============================================================================
# SIGNAUX
# =============================================================================
signal weapon_equipped(weapon: WeaponData)
signal weapon_broken(weapon: WeaponData)
signal item_added(item: Resource)
signal item_removed(item: Resource)
signal inventory_full

# =============================================================================
# CONSTANTES
# =============================================================================
## Nombre maximum d'objets dans l'inventaire
const MAX_INVENTORY_SIZE: int = 5

# =============================================================================
# ÉNUMÉRATIONS
# =============================================================================
## Types d'objets consommables
enum ItemType {
	WEAPON,      # Arme
	CONSUMABLE,  # Objet consommable (potion, etc.)
	KEY,         # Clé (pour coffres/portes)
	TREASURE,    # Trésor (à vendre)
	PROMOTION    # Objet de promotion
}

# =============================================================================
# STRUCTURE D'OBJET
# =============================================================================
class InventoryItem:
	var item: Resource
	var item_type: ItemType
	var quantity: int = 1
	var is_equipped: bool = false

	func _init(p_item: Resource, p_type: ItemType = ItemType.WEAPON) -> void:
		item = p_item
		item_type = p_type
		quantity = 1

	func is_weapon() -> bool:
		return item_type == ItemType.WEAPON

	func get_display_name() -> String:
		if item is WeaponData:
			return item.weapon_name
		return "Objet inconnu"

# =============================================================================
# VARIABLES
# =============================================================================
## Liste des objets dans l'inventaire
var items: Array[InventoryItem] = []

## Index de l'arme équipée (-1 = aucune)
var equipped_weapon_index: int = -1

## Référence à l'unité propriétaire
var owner_unit: Unit = null

# =============================================================================
# MÉTHODES PRINCIPALES
# =============================================================================

func initialize(unit: Unit) -> void:
	"""Initialise l'inventaire pour une unité.

	Args:
		unit: L'unité propriétaire
	"""
	owner_unit = unit


func add_weapon(weapon: WeaponData) -> bool:
	"""Ajoute une arme à l'inventaire.

	Args:
		weapon: L'arme à ajouter

	Returns:
		true si l'ajout a réussi
	"""
	if items.size() >= MAX_INVENTORY_SIZE:
		inventory_full.emit()
		return false

	var inv_item := InventoryItem.new(weapon, ItemType.WEAPON)
	items.append(inv_item)

	# Auto-équiper si c'est la première arme
	if equipped_weapon_index < 0:
		equip_weapon(items.size() - 1)

	item_added.emit(weapon)
	return true


func add_item(item: Resource, type: ItemType = ItemType.CONSUMABLE) -> bool:
	"""Ajoute un objet à l'inventaire.

	Args:
		item: L'objet à ajouter
		type: Type de l'objet

	Returns:
		true si l'ajout a réussi
	"""
	if items.size() >= MAX_INVENTORY_SIZE:
		inventory_full.emit()
		return false

	var inv_item := InventoryItem.new(item, type)
	items.append(inv_item)

	item_added.emit(item)
	return true


func remove_item(index: int) -> Resource:
	"""Retire un objet de l'inventaire.

	Args:
		index: Index de l'objet à retirer

	Returns:
		L'objet retiré ou null
	"""
	if index < 0 or index >= items.size():
		return null

	var inv_item := items[index]
	var item := inv_item.item

	# Si c'était l'arme équipée, déséquiper
	if index == equipped_weapon_index:
		equipped_weapon_index = -1

	items.remove_at(index)

	# Ajuster l'index de l'arme équipée si nécessaire
	if equipped_weapon_index > index:
		equipped_weapon_index -= 1

	item_removed.emit(item)
	return item


func equip_weapon(index: int) -> bool:
	"""Équipe une arme de l'inventaire.

	Args:
		index: Index de l'arme dans l'inventaire

	Returns:
		true si l'équipement a réussi
	"""
	if index < 0 or index >= items.size():
		return false

	var inv_item := items[index]
	if not inv_item.is_weapon():
		return false

	var weapon := inv_item.item as WeaponData
	if weapon.is_broken():
		return false

	# Déséquiper l'ancienne arme
	if equipped_weapon_index >= 0 and equipped_weapon_index < items.size():
		items[equipped_weapon_index].is_equipped = false

	# Équiper la nouvelle
	equipped_weapon_index = index
	inv_item.is_equipped = true

	# Mettre à jour l'unité
	if owner_unit:
		owner_unit.equipped_weapon = weapon

	weapon_equipped.emit(weapon)
	return true


func get_equipped_weapon() -> WeaponData:
	"""Retourne l'arme actuellement équipée.

	Returns:
		L'arme équipée ou null
	"""
	if equipped_weapon_index < 0 or equipped_weapon_index >= items.size():
		return null

	var inv_item := items[equipped_weapon_index]
	if inv_item.is_weapon():
		return inv_item.item as WeaponData

	return null


func get_all_weapons() -> Array[WeaponData]:
	"""Retourne toutes les armes de l'inventaire.

	Returns:
		Array des armes
	"""
	var weapons: Array[WeaponData] = []
	for inv_item in items:
		if inv_item.is_weapon() and inv_item.item is WeaponData:
			weapons.append(inv_item.item as WeaponData)
	return weapons


func get_usable_weapons() -> Array[WeaponData]:
	"""Retourne toutes les armes non cassées.

	Returns:
		Array des armes utilisables
	"""
	var weapons: Array[WeaponData] = []
	for inv_item in items:
		if inv_item.is_weapon() and inv_item.item is WeaponData:
			var weapon := inv_item.item as WeaponData
			if not weapon.is_broken():
				weapons.append(weapon)
	return weapons


func get_weapons_in_range(distance: int) -> Array[WeaponData]:
	"""Retourne les armes pouvant atteindre une distance.

	Args:
		distance: Distance en cases

	Returns:
		Array des armes à portée
	"""
	var weapons: Array[WeaponData] = []
	for inv_item in items:
		if inv_item.is_weapon() and inv_item.item is WeaponData:
			var weapon := inv_item.item as WeaponData
			if not weapon.is_broken() and weapon.is_in_range(distance):
				weapons.append(weapon)
	return weapons


func use_equipped_weapon() -> void:
	"""Utilise l'arme équipée (réduit la durabilité)."""
	var weapon := get_equipped_weapon()
	if weapon:
		var still_usable := weapon.use()
		if not still_usable:
			weapon_broken.emit(weapon)
			# Tenter d'équiper une autre arme
			_auto_equip_next_weapon()


func _auto_equip_next_weapon() -> void:
	"""Équipe automatiquement la prochaine arme disponible."""
	for i in range(items.size()):
		if i == equipped_weapon_index:
			continue
		var inv_item := items[i]
		if inv_item.is_weapon():
			var weapon := inv_item.item as WeaponData
			if not weapon.is_broken():
				equip_weapon(i)
				return

	# Aucune arme disponible
	equipped_weapon_index = -1
	if owner_unit:
		owner_unit.equipped_weapon = null


func swap_items(index_a: int, index_b: int) -> bool:
	"""Échange deux objets de place.

	Args:
		index_a: Premier index
		index_b: Second index

	Returns:
		true si l'échange a réussi
	"""
	if index_a < 0 or index_a >= items.size():
		return false
	if index_b < 0 or index_b >= items.size():
		return false
	if index_a == index_b:
		return false

	var temp := items[index_a]
	items[index_a] = items[index_b]
	items[index_b] = temp

	# Ajuster l'index de l'arme équipée
	if equipped_weapon_index == index_a:
		equipped_weapon_index = index_b
	elif equipped_weapon_index == index_b:
		equipped_weapon_index = index_a

	return true


func is_full() -> bool:
	"""Vérifie si l'inventaire est plein."""
	return items.size() >= MAX_INVENTORY_SIZE


func get_size() -> int:
	"""Retourne le nombre d'objets dans l'inventaire."""
	return items.size()


func is_empty() -> bool:
	"""Vérifie si l'inventaire est vide."""
	return items.is_empty()


func clear() -> void:
	"""Vide l'inventaire."""
	items.clear()
	equipped_weapon_index = -1
	if owner_unit:
		owner_unit.equipped_weapon = null


# =============================================================================
# OBJETS CONSOMMABLES
# =============================================================================

func has_consumable(item_name: String) -> bool:
	"""Vérifie si l'inventaire contient un consommable spécifique.

	Args:
		item_name: Nom de l'objet

	Returns:
		true si présent
	"""
	for inv_item in items:
		if inv_item.item_type == ItemType.CONSUMABLE:
			if inv_item.get_display_name() == item_name:
				return true
	return false


func get_consumables() -> Array[InventoryItem]:
	"""Retourne tous les consommables.

	Returns:
		Array des consommables
	"""
	var consumables: Array[InventoryItem] = []
	for inv_item in items:
		if inv_item.item_type == ItemType.CONSUMABLE:
			consumables.append(inv_item)
	return consumables


# =============================================================================
# AFFICHAGE
# =============================================================================

func get_inventory_display() -> Array[String]:
	"""Retourne une liste formatée pour l'affichage.

	Returns:
		Array de chaînes formatées
	"""
	var display: Array[String] = []
	for i in range(items.size()):
		var inv_item := items[i]
		var prefix := "► " if i == equipped_weapon_index else "  "
		var line := prefix + inv_item.get_display_name()

		if inv_item.is_weapon():
			var weapon := inv_item.item as WeaponData
			if weapon.max_uses > 0:
				line += " (%d/%d)" % [weapon.current_uses, weapon.max_uses]

		display.append(line)

	return display


func get_weapon_at_index(index: int) -> WeaponData:
	"""Retourne l'arme à un index spécifique.

	Args:
		index: Index dans l'inventaire

	Returns:
		L'arme ou null
	"""
	if index < 0 or index >= items.size():
		return null

	var inv_item := items[index]
	if inv_item.is_weapon():
		return inv_item.item as WeaponData

	return null


func find_weapon_index(weapon: WeaponData) -> int:
	"""Trouve l'index d'une arme dans l'inventaire.

	Args:
		weapon: L'arme à trouver

	Returns:
		L'index ou -1 si non trouvé
	"""
	for i in range(items.size()):
		var inv_item := items[i]
		if inv_item.item == weapon:
			return i
	return -1
