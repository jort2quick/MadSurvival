extends Node
## The LOCAL player's inventory for this running process (host or client).
## Deliberately not networked/replicated: every process only ever needs to
## know about its own player's items. Sharing items between players happens
## through world pickups (see PlayerInteraction.drop_item), not by syncing
## inventory state directly.

signal inventory_changed()
signal hotbar_selection_changed(slot_index: int)

const HOTBAR_SIZE := 5
const BACKPACK_SIZE := 20
const TOTAL_SIZE := HOTBAR_SIZE + BACKPACK_SIZE

## Each slot is either {} (empty) or {"item_id": String, "amount": int}
var slots: Array[Dictionary] = []
var selected_hotbar_slot: int = 0

func _ready() -> void:
	slots.resize(TOTAL_SIZE)
	for i in range(TOTAL_SIZE):
		slots[i] = {}

func select_hotbar_slot(index: int) -> void:
	if index < 0 or index >= HOTBAR_SIZE:
		return
	selected_hotbar_slot = index
	hotbar_selection_changed.emit(index)

func get_selected_item_id() -> String:
	var slot := slots[selected_hotbar_slot]
	return slot.get("item_id", "")

## Adds up to `amount` of item_id, filling existing stacks first, then
## empty slots. Returns the amount that could NOT be added (0 = fully added).
func add_item(item_id: String, amount: int) -> int:
	if amount <= 0 or item_id.is_empty():
		return 0
	var remaining := amount
	var stack_size := ItemDatabase.get_stack_size(item_id)

	for i in range(TOTAL_SIZE):
		if remaining <= 0:
			break
		var slot := slots[i]
		if slot.get("item_id", "") == item_id and slot.get("amount", 0) < stack_size:
			var space: int = stack_size - slot["amount"]
			var add_now: int = min(space, remaining)
			slot["amount"] += add_now
			remaining -= add_now

	for i in range(TOTAL_SIZE):
		if remaining <= 0:
			break
		if slots[i].is_empty():
			var add_now: int = min(stack_size, remaining)
			slots[i] = {"item_id": item_id, "amount": add_now}
			remaining -= add_now

	inventory_changed.emit()
	return remaining

func count_item(item_id: String) -> int:
	var total := 0
	for slot in slots:
		if slot.get("item_id", "") == item_id:
			total += slot.get("amount", 0)
	return total

func has_items(cost: Dictionary) -> bool:
	for item_id in cost.keys():
		if count_item(item_id) < int(cost[item_id]):
			return false
	return true

## Removes up to `amount` of item_id across slots. Returns the amount
## actually removed.
func remove_item(item_id: String, amount: int) -> int:
	var remaining := amount
	for i in range(TOTAL_SIZE):
		if remaining <= 0:
			break
		var slot := slots[i]
		if slot.get("item_id", "") == item_id:
			var take: int = min(slot.get("amount", 0), remaining)
			slot["amount"] -= take
			remaining -= take
			if slot["amount"] <= 0:
				slots[i] = {}
	inventory_changed.emit()
	return amount - remaining

func remove_cost(cost: Dictionary) -> bool:
	if not has_items(cost):
		return false
	for item_id in cost.keys():
		remove_item(item_id, int(cost[item_id]))
	return true

func remove_slot(slot_index: int, amount: int = -1) -> void:
	if slot_index < 0 or slot_index >= TOTAL_SIZE:
		return
	var slot := slots[slot_index]
	if slot.is_empty():
		return
	var take: int = slot["amount"] if amount < 0 else min(amount, slot["amount"])
	slot["amount"] -= take
	if slot["amount"] <= 0:
		slots[slot_index] = {}
	inventory_changed.emit()

func move_slot(from_index: int, to_index: int) -> void:
	if from_index == to_index:
		return
	if from_index < 0 or from_index >= TOTAL_SIZE or to_index < 0 or to_index >= TOTAL_SIZE:
		return
	var from_slot: Dictionary = slots[from_index]
	var to_slot: Dictionary = slots[to_index]
	if to_slot.is_empty():
		slots[to_index] = from_slot
		slots[from_index] = {}
	elif to_slot.get("item_id", "") == from_slot.get("item_id", ""):
		var stack_size := ItemDatabase.get_stack_size(from_slot["item_id"])
		var space: int = stack_size - to_slot["amount"]
		var move_amount: int = min(space, from_slot["amount"])
		to_slot["amount"] += move_amount
		from_slot["amount"] -= move_amount
		if from_slot["amount"] <= 0:
			slots[from_index] = {}
	else:
		slots[from_index] = to_slot
		slots[to_index] = from_slot
	inventory_changed.emit()
