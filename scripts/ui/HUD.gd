extends CanvasLayer
## Local-only HUD: health/stamina/hunger bars, hotbar, and the toggleable
## inventory/crafting/build panels. There is exactly one HUD per running
## client, tracking whichever Player is in the "local_player" group.

const HOTBAR_SIZE := 5

@onready var health_bar: TextureProgressBar = %HealthBar
@onready var stamina_bar: TextureProgressBar = %StaminaBar
@onready var hunger_bar: TextureProgressBar = %HungerBar
@onready var hotbar: HBoxContainer = %Hotbar
@onready var inventory_panel: Control = %InventoryPanel
@onready var crafting_panel: Control = %CraftingPanel
@onready var build_hint: Label = %BuildHint
@onready var roster_list: VBoxContainer = %RosterList
@onready var pvp_status_label: Label = %PVPStatus

var _local_player: Node = null
var _hotbar_slots: Array[Control] = []

func _ready() -> void:
	add_to_group("hud")
	for child in hotbar.get_children():
		_hotbar_slots.append(child)
	InventorySystem.inventory_changed.connect(_refresh_hotbar)
	InventorySystem.hotbar_selection_changed.connect(_refresh_hotbar_selection)
	inventory_panel.visible = false
	crafting_panel.visible = false
	build_hint.visible = false
	_refresh_hotbar()
	_refresh_hotbar_selection(InventorySystem.selected_hotbar_slot)
	call_deferred("_find_local_player")
	NetworkManager.player_roster_updated.connect(_refresh_roster)
	_refresh_roster()

func _find_local_player() -> void:
	_local_player = get_tree().get_first_node_in_group("local_player")
	if _local_player == null:
		await get_tree().create_timer(0.25).timeout
		_find_local_player()
		return
	_local_player.stats_changed.connect(_refresh_stats)
	_refresh_stats()

func _refresh_stats() -> void:
	if _local_player == null:
		return
	health_bar.value = _local_player.health
	stamina_bar.value = _local_player.stamina
	hunger_bar.value = _local_player.hunger

func _refresh_hotbar() -> void:
	for i in range(HOTBAR_SIZE):
		var slot: Dictionary = InventorySystem.slots[i]
		var slot_control: Control = _hotbar_slots[i]
		var icon: ColorRect = slot_control.get_node("Icon")
		var count_label: Label = slot_control.get_node("Count")
		if slot.is_empty():
			icon.visible = false
			count_label.text = ""
		else:
			icon.visible = true
			icon.color = ItemDatabase.get_item_color(slot["item_id"])
			count_label.text = str(slot["amount"]) if slot["amount"] > 1 else ""

func _refresh_hotbar_selection(index: int) -> void:
	for i in range(HOTBAR_SIZE):
		_hotbar_slots[i].get_node("Selected").visible = (i == index)

func _unhandled_input(event: InputEvent) -> void:
	for i in range(1, 6):
		if event.is_action_pressed("hotbar_%d" % i):
			InventorySystem.select_hotbar_slot(i - 1)
	if event.is_action_pressed("toggle_inventory"):
		_toggle_panel(inventory_panel)
	elif event.is_action_pressed("toggle_crafting"):
		_toggle_panel(crafting_panel)

func _toggle_panel(panel: Control) -> void:
	panel.visible = not panel.visible
	_update_mouse_capture()

func _update_mouse_capture() -> void:
	var any_open := inventory_panel.visible or crafting_panel.visible
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if any_open else Input.MOUSE_MODE_CAPTURED

func _refresh_roster() -> void:
	pvp_status_label.text = "PVP: ON" if GameState.pvp_enabled else "PVP: OFF"
	for child in roster_list.get_children():
		child.queue_free()
	if not NetworkManager.is_multiplayer_active:
		return
	var am_host := multiplayer.is_server()
	var my_id := multiplayer.get_unique_id()
	for peer_id in GameState.connected_players.keys():
		var info: Dictionary = GameState.connected_players[peer_id]
		var row := HBoxContainer.new()
		var label := Label.new()
		var suffix := " (host)" if info.get("is_host", false) else ""
		suffix += " (you)" if peer_id == my_id else ""
		label.text = "%s%s" % [info.get("name", "Player"), suffix]
		label.custom_minimum_size = Vector2(110, 0)
		row.add_child(label)
		if am_host and peer_id != my_id:
			var kick_button := Button.new()
			kick_button.text = "Kick"
			kick_button.pressed.connect(func(): NetworkManager.kick_peer(peer_id))
			row.add_child(kick_button)
		roster_list.add_child(row)

func show_build_hint(text: String) -> void:
	build_hint.text = text
	build_hint.visible = true

func hide_build_hint() -> void:
	build_hint.visible = false
