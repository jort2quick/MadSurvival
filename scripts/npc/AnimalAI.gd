extends CharacterBody3D
## Wandering animal NPC (Cube Pets). Server-authoritative, like ResourceNode:
## these are placed as part of the static island scene (not spawned via
## MultiplayerSpawner), so their default multiplayer authority is already
## the server, and only the server ever runs the state machine below.
##
## No NavigationAgent3D/baked navmesh here: with no Godot editor available
## to bake and visually verify a NavigationRegion3D, and a flat starter
## island with few obstacles, direct steer-toward-target movement is a
## simpler and more reliably-correct substitute for a first pass.

enum State { IDLE, WANDER, FLEE }

const GRAVITY := 9.8

@export var model_name: String = "animal-bunny"
@export var is_friendly: bool = true
@export var wander_radius: float = 8.0
@export var move_speed: float = 1.6
@export var flee_speed: float = 4.2
@export var max_health: float = 30.0
@export var respawn_time: float = 40.0
@export var drop_item_id: String = "meat"

var sync_anim_state: String = "idle"
var health: float

var _is_dead: bool = false
var _state: State = State.IDLE
var _home_position: Vector3
var _target_position: Vector3
var _state_timer: float = 0.0
var _reaction_lock_until: float = 0.0
var _anim_player: AnimationPlayer
var _current_clip: String = ""

@onready var mesh_anchor: Node3D = $MeshAnchor
@onready var collision: CollisionShape3D = $CollisionShape3D

func _ready() -> void:
	add_to_group("animals")
	_home_position = global_position
	health = max_health
	_spawn_model()
	if multiplayer.is_server():
		_state_timer = randf_range(1.0, 3.0)
	else:
		set_physics_process(false)
		set_process(true)

func _spawn_model() -> void:
	var scene: PackedScene = load("res://assets/kenney/cube_pets/Models/GLB format/%s.glb" % model_name)
	if scene == null:
		push_warning("AnimalAI: could not load model %s" % model_name)
		return
	var inst := scene.instantiate()
	mesh_anchor.add_child(inst)
	_anim_player = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_play_anim("idle")

func _process(_delta: float) -> void:
	if not multiplayer.is_server() and _reaction_unlocked():
		_play_anim(sync_anim_state)

func _reaction_unlocked() -> bool:
	return Time.get_ticks_msec() / 1000.0 >= _reaction_lock_until

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or _is_dead:
		return
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	_state_timer -= delta
	match _state:
		State.IDLE:
			velocity.x = 0.0
			velocity.z = 0.0
			sync_anim_state = "idle"
			if _state_timer <= 0.0:
				_pick_wander_target()
		State.WANDER:
			_steer_toward(_target_position, move_speed)
			sync_anim_state = "walk"
			if global_position.distance_to(_target_position) < 0.5 or _state_timer <= 0.0:
				_state = State.IDLE
				_state_timer = randf_range(2.0, 5.0)
		State.FLEE:
			_steer_toward(_target_position, flee_speed)
			sync_anim_state = "run"
			if _state_timer <= 0.0:
				_state = State.IDLE
				_state_timer = randf_range(2.0, 4.0)

	move_and_slide()
	if _reaction_unlocked():
		_play_anim(sync_anim_state)

func _pick_wander_target() -> void:
	var angle := randf_range(0.0, TAU)
	var dist := randf_range(1.0, wander_radius)
	_target_position = _home_position + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
	_state = State.WANDER
	_state_timer = randf_range(3.0, 6.0)

func _steer_toward(target: Vector3, speed: float) -> void:
	var dir := target - global_position
	dir.y = 0.0
	if dir.length() < 0.05:
		velocity.x = 0.0
		velocity.z = 0.0
		return
	dir = dir.normalized()
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	var target_angle := atan2(dir.x, dir.z)
	mesh_anchor.rotation.y = lerp_angle(mesh_anchor.rotation.y, target_angle, 8.0 * get_physics_process_delta_time())

func _play_anim(clip_name: String) -> void:
	if _anim_player == null or clip_name == _current_clip:
		return
	if _anim_player.has_animation(clip_name):
		_anim_player.play(clip_name, 0.2)
		_current_clip = clip_name

## --- Feeding (friendly animals) ----------------------------------------------

func interact_feed(item_id: String) -> bool:
	if not is_friendly or _is_dead:
		return false
	var item := ItemDatabase.get_item(item_id)
	if item.get("type", "") != "food":
		return false
	if InventorySystem.remove_item(item_id, 1) <= 0:
		return false
	request_feed_reaction.rpc_id(1)
	return true

@rpc("any_peer", "call_remote", "reliable")
func request_feed_reaction() -> void:
	if not multiplayer.is_server():
		return
	_play_reaction.rpc(["gesture-positive", "dance"].pick_random())

@rpc("authority", "call_local", "reliable")
func _play_reaction(clip_name: String) -> void:
	_play_anim(clip_name)
	_reaction_lock_until = Time.get_ticks_msec() / 1000.0 + 1.3

## --- Combat (huntable animals) ------------------------------------------------

func take_damage(amount: float, attacker: Node) -> void:
	if not multiplayer.is_server() or _is_dead or is_friendly:
		return  # cute/friendly animals (bunny, cat, cow, chick, ...) aren't huntable
	health -= amount
	if health <= 0.0:
		_die(attacker)
	else:
		_start_flee(attacker)

func _start_flee(attacker: Node) -> void:
	var away := global_position - attacker.global_position
	away.y = 0.0
	if away.length() < 0.1:
		away = Vector3(1.0, 0.0, 0.0)
	_target_position = global_position + away.normalized() * (wander_radius * 1.5)
	_state = State.FLEE
	_state_timer = 3.0

func _die(_attacker: Node) -> void:
	_is_dead = true
	_set_alive_visual.rpc(false)
	if drop_item_id != "":
		var island := get_tree().current_scene
		if island and island.has_method("spawn_world_pickup"):
			island.spawn_world_pickup(drop_item_id, 1, global_position + Vector3(0.0, 0.3, 0.0))
	await get_tree().create_timer(respawn_time).timeout
	_respawn()

func _respawn() -> void:
	_is_dead = false
	health = max_health
	global_position = _home_position
	_state = State.IDLE
	_state_timer = randf_range(1.0, 3.0)
	_set_alive_visual.rpc(true)

@rpc("authority", "call_local", "reliable")
func _set_alive_visual(alive: bool) -> void:
	visible = alive
	if collision:
		collision.disabled = not alive
