extends Node3D
## The starter island: ground/beach/water greybox plus hand-authored zones
## (forest, rocky, plains, coastline) populated via IslandLayout. Also owns
## player/pickup spawning since it's the scene NetworkManager hands control
## to once a session's world is ready.

const PLAYER_SCENE := preload("res://scenes/player/Player.tscn")
const WORLD_PICKUP_SCENE := preload("res://scenes/world/WorldPickup.tscn")
const RESOURCE_NODE_SCENE := preload("res://scenes/world/ResourceNode.tscn")
const PLACED_STRUCTURE_SCENE := preload("res://scenes/world/structures/PlacedStructure.tscn")
const FISHING_SPOT_SCENE := preload("res://scenes/world/FishingSpot.tscn")
const ANIMAL_NPC_SCENE := preload("res://scenes/npc/AnimalNPC.tscn")

const MAX_PLACE_DISTANCE := 6.0

@onready var players_container: Node3D = $Players
@onready var pickups_container: Node3D = $WorldPickups
@onready var structures_container: Node3D = $PlacedStructures
@onready var spawn_marker: Marker3D = $SpawnPoint

func _ready() -> void:
	_build_zone_props()
	if NetworkManager.is_multiplayer_active:
		if multiplayer.is_server():
			spawn_player(multiplayer.get_unique_id())
		else:
			NetworkManager.announce_ready.rpc_id(1, GameState.local_player_name)
	else:
		spawn_player(1)

func _build_zone_props() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	_place_resource_batch(IslandLayout.scatter_forest(rng), "wood", "wood", 2, 3, 60.0)
	rng.seed = 4242
	_place_resource_batch(IslandLayout.scatter_rocks(rng), "stone", "stone", 2, 4, 75.0)
	rng.seed = 99
	for entry in IslandLayout.scatter_grass(rng):
		_place_decoration(entry)
	for pos in IslandLayout.FISHING_SPOTS:
		var spot := FISHING_SPOT_SCENE.instantiate()
		add_child(spot)
		spot.position = pos
	for entry in IslandLayout.ANIMALS:
		var animal := ANIMAL_NPC_SCENE.instantiate()
		animal.model_name = entry["model"]
		animal.is_friendly = entry["friendly"]
		add_child(animal)
		animal.position = entry["pos"]

func _place_resource_batch(entries: Array, node_type: String, item_id: String,
		yield_per_hit: int, max_hits: int, respawn_time: float) -> void:
	for entry in entries:
		var res_node := RESOURCE_NODE_SCENE.instantiate()
		res_node.node_type = node_type
		res_node.item_id = item_id
		res_node.yield_per_hit = yield_per_hit
		res_node.max_hits = max_hits
		res_node.respawn_time = respawn_time
		res_node.model_scene = load(entry["path"])
		add_child(res_node)
		res_node.position = entry["pos"]
		res_node.rotation.y = entry["rot_y"]

func _place_decoration(entry: Dictionary) -> void:
	var scene: PackedScene = load(entry["path"])
	if scene == null:
		return
	var inst := scene.instantiate()
	add_child(inst)
	if inst is Node3D:
		inst.position = entry["pos"]
		inst.rotation.y = entry["rot_y"]

## --- Player spawning (server-only) ------------------------------------------

func spawn_player(peer_id: int) -> void:
	if players_container.has_node(str(peer_id)):
		return
	var player := PLAYER_SCENE.instantiate()
	player.name = str(peer_id)
	# Authority is derived by each Player instance itself from its node
	# name (see PlayerController._enter_tree) since MultiplayerSpawner
	# does not replicate authority to remote peers on its own.
	players_container.add_child(player, true)
	player.global_position = get_spawn_position(peer_id)

func despawn_player(peer_id: int) -> void:
	var node := players_container.get_node_or_null(str(peer_id))
	if node:
		node.queue_free()

func get_spawn_position(peer_id: int) -> Vector3:
	var index := 0
	if GameState.connected_players.has(peer_id):
		index = GameState.connected_players.keys().find(peer_id)
	return spawn_marker.global_position + GameState.get_spawn_offset(index)

## --- World pickups (server-only) --------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func spawn_world_pickup(item_id: String, amount: int, pos: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var pickup := WORLD_PICKUP_SCENE.instantiate()
	pickup.item_id = item_id
	pickup.amount = amount
	pickups_container.add_child(pickup, true)
	pickup.global_position = pos

## --- Building (server-only) --------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func request_place_structure(item_id: String, pos: Vector3, rot_y: float) -> void:
	if not multiplayer.is_server():
		return
	var item := ItemDatabase.get_item(item_id)
	if item.get("type", "") != "placeable":
		return
	if pos.length() > 200.0:
		return  # sanity bound; not a precise anti-cheat check
	var structure := PLACED_STRUCTURE_SCENE.instantiate()
	structure.structure_id = item_id
	structure.position = pos
	structure.rotation.y = rot_y
	structures_container.add_child(structure, true)
