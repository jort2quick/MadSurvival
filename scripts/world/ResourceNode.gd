extends StaticBody3D
## A gatherable resource (tree or rock). Server-authoritative: the server
## tracks hit points and depleted/respawn state (replicated to everyone via
## RPC, since this node's default multiplayer authority is the server), and
## grants the harvested item only to the requesting client's own inventory.

@export var node_type: String = "wood"  # matches an item's "gather_type"
@export var item_id: String = "wood"
@export var yield_per_hit: int = 1
@export var max_hits: int = 4
@export var respawn_time: float = 45.0
@export var model_scene: PackedScene

var _hits_remaining: int
var _is_depleted: bool = false
var _model: Node3D

@onready var mesh_anchor: Node3D = $MeshAnchor
@onready var collision: CollisionShape3D = $CollisionShape3D

func _ready() -> void:
	_hits_remaining = max_hits
	add_to_group("resource_nodes")
	if model_scene:
		_model = model_scene.instantiate()
		mesh_anchor.add_child(_model)

@rpc("any_peer", "call_remote", "reliable")
func request_gather(peer_id: int, tool_type: String, tool_power: int) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != peer_id:
		return  # sender == 0 means a genuine local (non-networked) call
	if _is_depleted:
		return
	var power: int = tool_power if tool_type == node_type else 0
	power = max(power, 1)  # bare hands (or the wrong tool) still work, just slowly
	_hits_remaining -= power
	_grant_item.rpc_id(peer_id, item_id, yield_per_hit * power)
	if _hits_remaining <= 0:
		_set_depleted.rpc(true)
		_respawn_after_delay()

func _respawn_after_delay() -> void:
	await get_tree().create_timer(respawn_time).timeout
	_hits_remaining = max_hits
	_set_depleted.rpc(false)

@rpc("authority", "call_remote", "reliable")
func _grant_item(granted_item_id: String, amount: int) -> void:
	InventorySystem.add_item(granted_item_id, amount)

@rpc("authority", "call_local", "reliable")
func _set_depleted(value: bool) -> void:
	_is_depleted = value
	if _model:
		_model.visible = not value
	if collision:
		collision.disabled = value
