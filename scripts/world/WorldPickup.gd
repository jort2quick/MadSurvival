extends Area3D
## A dropped/gathered item lying in the world. Spawned by the server via
## StarterIsland's MultiplayerSpawner; item_id/amount are replicated once at
## spawn time (see WorldPickup.tscn's MultiplayerSynchronizer, spawn=true).

@export var item_id: String = ""
@export var amount: int = 1

@onready var mesh_anchor: Node3D = $MeshAnchor
@onready var label: Label3D = $Label3D

func _ready() -> void:
	_refresh_visual()

func _refresh_visual() -> void:
	for child in mesh_anchor.get_children():
		child.queue_free()
	var box := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.3, 0.3, 0.3)
	box.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = ItemDatabase.get_item_color(item_id)
	box.material_override = mat
	mesh_anchor.add_child(box)
	var item := ItemDatabase.get_item(item_id)
	label.text = "%s x%d" % [item.get("name", item_id), amount]

func collect_pickup(_player: Node) -> void:
	request_collect.rpc_id(1, multiplayer.get_unique_id())

@rpc("any_peer", "call_remote", "reliable")
func request_collect(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	_grant.rpc_id(peer_id, item_id, amount)
	queue_free()

# Note: unlike ResourceNode, anyone may collect a dropped pickup (no owner
# check) -- that's the intended co-op behaviour (drop for a teammate to grab).

@rpc("authority", "call_remote", "reliable")
func _grant(granted_item_id: String, granted_amount: int) -> void:
	InventorySystem.add_item(granted_item_id, granted_amount)
