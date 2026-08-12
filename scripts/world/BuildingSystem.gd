extends Node
## Ghost-preview placement for structures. The ghost/ray logic is entirely
## client-local (cheap, and there's nothing to cheat by mis-placing your own
## ghost); actually spending the resource and creating the shared, persisted
## structure happens through the server (see StarterIsland.request_place_structure).

const GRID_SIZE := 1.0
const MAX_PLACE_DISTANCE := 5.0
const ROTATE_STEP := PI / 4.0

@onready var player: CharacterBody3D = get_parent()
@onready var camera: Camera3D = player.get_node("CameraPivot/SpringArm3D/Camera3D")

var _ghost: Node3D = null
var _placing_item_id: String = ""
var _ghost_rotation: float = 0.0
var _valid_placement: bool = false

func _ready() -> void:
	set_process(false)
	set_process_unhandled_input(false)

func is_placing() -> bool:
	return _placing_item_id != ""

func toggle_build_mode() -> void:
	if is_placing():
		cancel_placement()
		return
	var item_id := InventorySystem.get_selected_item_id()
	var item := ItemDatabase.get_item(item_id)
	if item.get("type", "") != "placeable":
		return
	_start_placement(item_id)

func _start_placement(item_id: String) -> void:
	_placing_item_id = item_id
	_ghost_rotation = 0.0
	_spawn_ghost(item_id)
	set_process(true)
	set_process_unhandled_input(true)
	var hud := player.get_tree().get_first_node_in_group("hud")
	if hud:
		hud.show_build_hint("Left-click / E to place, R to rotate, Esc to cancel")

func _spawn_ghost(item_id: String) -> void:
	if _ghost:
		_ghost.queue_free()
	_ghost = Node3D.new()
	player.get_tree().current_scene.add_child(_ghost)
	var item := ItemDatabase.get_item(item_id)
	var model_path: String = item.get("model", "")
	if model_path == "":
		return
	var scene: PackedScene = load(model_path)
	if scene == null:
		return
	var visual := scene.instantiate()
	_ghost.add_child(visual)
	_tint_ghost(visual)

func _tint_ghost(node: Node) -> void:
	for child in node.get_children():
		_tint_ghost(child)
	if node is MeshInstance3D:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.4, 1.0, 0.6, 0.5)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		(node as MeshInstance3D).material_override = mat

func _process(_delta: float) -> void:
	if not is_placing() or _ghost == null:
		return
	var from := camera.global_position
	var to := from + (-camera.global_transform.basis.z) * MAX_PLACE_DISTANCE
	var space_state := player.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [player]
	var hit := space_state.intersect_ray(query)
	if hit.is_empty():
		_valid_placement = false
		return
	var pos: Vector3 = hit["position"]
	pos.x = round(pos.x / GRID_SIZE) * GRID_SIZE
	pos.z = round(pos.z / GRID_SIZE) * GRID_SIZE
	_ghost.global_position = pos
	_ghost.rotation.y = _ghost_rotation
	_valid_placement = player.global_position.distance_to(pos) <= MAX_PLACE_DISTANCE

func _unhandled_input(event: InputEvent) -> void:
	if not is_placing():
		return
	if event.is_action_pressed("rotate_placement"):
		_ghost_rotation += ROTATE_STEP
	elif event.is_action_pressed("cancel"):
		cancel_placement()

func confirm_placement() -> void:
	if not is_placing() or _ghost == null or not _valid_placement:
		return
	var item_id := _placing_item_id
	if InventorySystem.remove_item(item_id, 1) <= 0:
		cancel_placement()
		return
	var pos := _ghost.global_position
	var rot_y := _ghost.rotation.y
	var island := player.get_tree().current_scene
	island.request_place_structure.rpc_id(1, item_id, pos, rot_y)
	cancel_placement()

func cancel_placement() -> void:
	_placing_item_id = ""
	set_process(false)
	set_process_unhandled_input(false)
	if _ghost:
		_ghost.queue_free()
		_ghost = null
	var hud := player.get_tree().get_first_node_in_group("hud")
	if hud:
		hud.hide_build_hint()
