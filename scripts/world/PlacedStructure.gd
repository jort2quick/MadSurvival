extends StaticBody3D
## A player-placed structure (wall/floor/fence/campfire). Only `structure_id`
## is replicated (not the model itself) -- every peer looks the model path
## up locally from the identical, already-loaded ItemDatabase, which is far
## more robust over the network than trying to sync a Resource reference.

@export var structure_id: String = ""

@onready var mesh_anchor: Node3D = $MeshAnchor
@onready var collision: CollisionShape3D = $CollisionShape3D

func _ready() -> void:
	_refresh_visual()

func _refresh_visual() -> void:
	for child in mesh_anchor.get_children():
		child.queue_free()
	var item := ItemDatabase.get_item(structure_id)
	var model_path: String = item.get("model", "")
	if model_path != "":
		var scene: PackedScene = load(model_path)
		if scene:
			mesh_anchor.add_child(scene.instantiate())
	var footprint: float = float(item.get("footprint", 1.5))
	var height: float = float(item.get("collision_height", 1.6))
	var shape := BoxShape3D.new()
	shape.size = Vector3(footprint, height, footprint)
	collision.shape = shape
	collision.position.y = height * 0.5
