extends Control
## The 20-slot backpack grid (hotbar is drawn separately by HUD). Click a
## slot to pick it up, click another to swap/stack — a simple click-based
## alternative to full drag-and-drop.

const SLOT_TEXTURE := preload("res://assets/kenney/ui_pack/Tiles/Large tiles/Thick outline/tile_0002.png")
const SLOT_SIZE := 52.0

@onready var grid: GridContainer = %Grid

var _slot_controls: Array[Panel] = []
var _picked_slot: int = -1

func _ready() -> void:
	grid.columns = 5
	for i in range(InventorySystem.BACKPACK_SIZE):
		var slot_index := InventorySystem.HOTBAR_SIZE + i
		var control := _make_slot_control(slot_index)
		grid.add_child(control)
		_slot_controls.append(control)
	InventorySystem.inventory_changed.connect(_refresh)
	_refresh()

func _make_slot_control(slot_index: int) -> Panel:
	var panel := Panel.new()
	panel.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)

	var bg := NinePatchRect.new()
	bg.texture = SLOT_TEXTURE
	bg.patch_margin_left = 10
	bg.patch_margin_top = 10
	bg.patch_margin_right = 10
	bg.patch_margin_bottom = 10
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(bg)

	var icon := ColorRect.new()
	icon.name = "Icon"
	icon.color = Color.WHITE
	icon.visible = false
	icon.set_anchors_preset(Control.PRESET_CENTER)
	icon.custom_minimum_size = Vector2(SLOT_SIZE * 0.5, SLOT_SIZE * 0.5)
	icon.position = Vector2(SLOT_SIZE * 0.25, SLOT_SIZE * 0.25)
	panel.add_child(icon)

	var count := Label.new()
	count.name = "Count"
	count.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	count.position = Vector2(SLOT_SIZE - 22, SLOT_SIZE - 18)
	panel.add_child(count)

	var button := Button.new()
	button.flat = true
	button.set_anchors_preset(Control.PRESET_FULL_RECT)
	button.pressed.connect(_on_slot_pressed.bind(slot_index))
	panel.add_child(button)

	return panel

func _refresh() -> void:
	for i in range(_slot_controls.size()):
		var slot_index := InventorySystem.HOTBAR_SIZE + i
		var slot: Dictionary = InventorySystem.slots[slot_index]
		var panel := _slot_controls[i]
		var icon: ColorRect = panel.get_node("Icon")
		var count: Label = panel.get_node("Count")
		panel.modulate = Color(1.3, 1.3, 1.0) if slot_index == _picked_slot else Color.WHITE
		if slot.is_empty():
			icon.visible = false
			count.text = ""
		else:
			icon.visible = true
			icon.color = ItemDatabase.get_item_color(slot["item_id"])
			count.text = str(slot["amount"]) if slot["amount"] > 1 else ""

func _on_slot_pressed(slot_index: int) -> void:
	if _picked_slot == -1:
		if not InventorySystem.slots[slot_index].is_empty():
			_picked_slot = slot_index
			_refresh()
	else:
		if slot_index != _picked_slot:
			InventorySystem.move_slot(_picked_slot, slot_index)
		_picked_slot = -1
		_refresh()
