extends Node
## Raycast-based interaction: gathering, feeding/petting animals, picking up
## world items, dropping items, and opening the crafting/building UI.

const INTERACT_RANGE := 3.0

@onready var player: CharacterBody3D = get_parent()
@onready var camera: Camera3D = player.get_node("CameraPivot/SpringArm3D/Camera3D")

var building_system: Node

func _ready() -> void:
	building_system = player.get_node_or_null("BuildingSystem")
	if not player.is_multiplayer_authority():
		set_process_unhandled_input(false)
		return

func _is_fishing_active() -> bool:
	var minigame := get_tree().get_first_node_in_group("fishing_minigame")
	return minigame != null and minigame.is_active()

func _unhandled_input(event: InputEvent) -> void:
	if not player.is_multiplayer_authority() or _is_fishing_active():
		return
	if event.is_action_pressed("interact"):
		_do_interact()
	elif event.is_action_pressed("primary_action"):
		_do_primary_action()
	elif event.is_action_pressed("drop_item"):
		_drop_selected_item()
	elif event.is_action_pressed("emote_wave"):
		player.play_one_shot("emote-yes")
	elif event.is_action_pressed("toggle_build") and building_system:
		building_system.toggle_build_mode()

func _raycast_look() -> Dictionary:
	var from := camera.global_position
	var to := from + (-camera.global_transform.basis.z) * INTERACT_RANGE
	var space_state := player.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [player]
	query.collide_with_areas = true
	return space_state.intersect_ray(query)

func _do_interact() -> void:
	if building_system and building_system.is_placing():
		building_system.confirm_placement()
		return
	var hit := _raycast_look()
	if hit.is_empty():
		try_eat_selected()
		return
	var collider = hit["collider"]
	if collider.has_method("collect_pickup"):
		collider.collect_pickup(player)
	elif collider.has_method("interact_feed"):
		var item_id := InventorySystem.get_selected_item_id()
		if collider.interact_feed(item_id):
			player.play_one_shot("interact-right")
	elif collider.has_method("request_gather"):
		_gather(collider)
	elif collider.has_method("open_ui") and collider.has_method("get_ui_kind"):
		collider.open_ui(player)

func _do_primary_action() -> void:
	if building_system and building_system.is_placing():
		building_system.confirm_placement()
		return
	var hit := _raycast_look()
	if hit.is_empty():
		return
	var collider = hit["collider"]
	if collider.has_method("request_gather"):
		_gather(collider)
	elif collider.has_method("take_damage"):
		player.combat.attack_target(collider)
	elif collider.is_in_group("players") and collider != player:
		player.combat.attack_target(collider)

func _gather(node: Node) -> void:
	var item_id := InventorySystem.get_selected_item_id()
	var tool := ItemDatabase.get_item(item_id)
	var tool_type: String = tool.get("gather_type", "")
	var tool_power: int = int(tool.get("gather_power", 1))
	player.play_one_shot("attack-melee-right")
	node.request_gather.rpc_id(1, multiplayer.get_unique_id(), tool_type, tool_power)

func _drop_selected_item() -> void:
	var slot_index := InventorySystem.selected_hotbar_slot
	var slot: Dictionary = InventorySystem.slots[slot_index]
	if slot.is_empty():
		return
	var item_id: String = slot["item_id"]
	var amount: int = min(1, slot["amount"])
	InventorySystem.remove_slot(slot_index, amount)
	var drop_pos := player.global_position + (-player.global_transform.basis.z) * 1.2
	drop_pos.y += 0.3
	var island := player.get_tree().current_scene
	if island and island.has_method("spawn_world_pickup"):
		island.spawn_world_pickup.rpc_id(1, item_id, amount, drop_pos)

func try_eat_selected() -> void:
	var item_id := InventorySystem.get_selected_item_id()
	if item_id != "":
		player.eat(item_id)
