extends CharacterBody3D
## Third-person movement, camera, stats (health/hunger/stamina) and
## animation playback. Only the multiplayer authority (the owning peer)
## reads input and runs physics; other peers just see the synced transform.

signal died()
signal stats_changed()

const WALK_SPEED := 3.6
const SPRINT_SPEED := 6.2
const JUMP_VELOCITY := 4.6
const ACCEL := 10.0
const AIR_ACCEL := 3.0
const MOUSE_SENSITIVITY := 0.0035
const CAM_PITCH_MIN := deg_to_rad(-70.0)
const CAM_PITCH_MAX := deg_to_rad(45.0)

const MAX_HEALTH := 100.0
const MAX_HUNGER := 100.0
const MAX_STAMINA := 100.0
const HUNGER_DRAIN_PER_SEC := 0.12  # ~14 minutes from full before starving
const STAMINA_DRAIN_PER_SEC := 14.0  # ~7s of sprint from a full bar
const STAMINA_REGEN_PER_SEC := 16.0  # recovers a bit faster than it drains
const STARVE_DAMAGE_PER_SEC := 1.0  # ~100s to die once starving -- a warning, not a gotcha

const CHARACTER_VARIANTS := [
	"res://assets/kenney/mini_characters/Models/GLB format/character-male-a.glb",
	"res://assets/kenney/mini_characters/Models/GLB format/character-female-a.glb",
	"res://assets/kenney/mini_characters/Models/GLB format/character-male-b.glb",
	"res://assets/kenney/mini_characters/Models/GLB format/character-female-b.glb",
	"res://assets/kenney/mini_characters/Models/GLB format/character-male-c.glb",
	"res://assets/kenney/mini_characters/Models/GLB format/character-female-c.glb",
]

@export var player_display_name: String = "Player"

# --- Replicated state (see Player.tscn MultiplayerSynchronizer) ---
var sync_anim_state: String = "idle"
var health: float = MAX_HEALTH
var hunger: float = MAX_HUNGER
var stamina: float = MAX_STAMINA

var _cam_pitch: float = 0.0
var _cam_yaw: float = 0.0
var _model_root: Node3D
var _anim_player: AnimationPlayer
var _current_clip: String = ""
var _is_dead: bool = false

@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var model_anchor: Node3D = $ModelAnchor
@onready var interaction: Node = $PlayerInteraction
@onready var combat: Node = $PlayerCombat

func _enter_tree() -> void:
	# MultiplayerSpawner does NOT replicate authority changes made by the
	# server after spawning -- every peer must independently derive it.
	# Player nodes are named after their owning peer id (see
	# StarterIsland.spawn_player), so each instance, on every machine
	# (server, the owning client, and any bystanders), sets its own
	# authority the same deterministic way. This must happen before
	# _ready() so the MultiplayerSynchronizer child inherits it correctly.
	set_multiplayer_authority(str(name).to_int())

func _ready() -> void:
	add_to_group("players")
	_spawn_character_model()
	if is_multiplayer_authority():
		camera.current = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		add_to_group("local_player")
	else:
		camera.current = false
		set_physics_process(false)
		set_process(true)

func _process(_delta: float) -> void:
	# Remote peers: mirror the authority's replicated animation state.
	if not is_multiplayer_authority():
		_play_anim(sync_anim_state)

func _spawn_character_model() -> void:
	var index := abs(int(str(name).to_int())) % CHARACTER_VARIANTS.size()
	var scene: PackedScene = load(CHARACTER_VARIANTS[index])
	if scene == null:
		push_warning("PlayerController: could not load character model %s" % CHARACTER_VARIANTS[index])
		return
	_model_root = scene.instantiate()
	model_anchor.add_child(_model_root)
	_anim_player = _model_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_play_anim("idle")

func _unhandled_input(event: InputEvent) -> void:
	if not is_multiplayer_authority():
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_cam_yaw -= event.relative.x * MOUSE_SENSITIVITY
		_cam_pitch = clamp(_cam_pitch - event.relative.y * MOUSE_SENSITIVITY, CAM_PITCH_MIN, CAM_PITCH_MAX)
		camera_pivot.rotation.y = _cam_yaw
		spring_arm.rotation.x = _cam_pitch
	if event.is_action_pressed("cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED

func _physics_process(delta: float) -> void:
	if not is_multiplayer_authority() or _is_dead:
		return

	_apply_gravity(delta)
	_handle_movement(delta)
	_update_stats(delta)
	move_and_slide()
	_update_animation()

func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= ProjectSettings.get_setting("physics/3d/default_gravity", 9.8) * delta

func _handle_movement(delta: float) -> void:
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var cam_basis := camera_pivot.global_transform.basis
	var forward := -cam_basis.z
	var right := cam_basis.x
	forward.y = 0.0
	right.y = 0.0
	forward = forward.normalized()
	right = right.normalized()
	var wish_dir := (forward * -input_dir.y + right * input_dir.x)
	if wish_dir.length_squared() > 0.0001:
		wish_dir = wish_dir.normalized()

	var sprinting := Input.is_action_pressed("sprint") and stamina > 0.0 and wish_dir.length_squared() > 0.0
	var target_speed := SPRINT_SPEED if sprinting else WALK_SPEED
	var target_velocity := wish_dir * target_speed
	var accel := ACCEL if is_on_floor() else AIR_ACCEL

	velocity.x = move_toward(velocity.x, target_velocity.x, accel * delta * target_speed)
	velocity.z = move_toward(velocity.z, target_velocity.z, accel * delta * target_speed)

	if sprinting:
		stamina = max(0.0, stamina - STAMINA_DRAIN_PER_SEC * delta)
	elif is_on_floor():
		stamina = min(MAX_STAMINA, stamina + STAMINA_REGEN_PER_SEC * delta)

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY

	if wish_dir.length_squared() > 0.0001:
		var target_angle := atan2(wish_dir.x, wish_dir.z)
		model_anchor.rotation.y = lerp_angle(model_anchor.rotation.y, target_angle, 12.0 * delta)

func _update_stats(delta: float) -> void:
	hunger = max(0.0, hunger - HUNGER_DRAIN_PER_SEC * delta)
	if hunger <= 0.0:
		_request_self_damage.rpc_id(1, STARVE_DAMAGE_PER_SEC * delta)
	stats_changed.emit()

func _update_animation() -> void:
	var clip := "idle"
	if not is_on_floor():
		clip = "jump" if velocity.y > 0.0 else "fall"
	elif velocity.length() > SPRINT_SPEED * 0.75:
		clip = "sprint"
	elif velocity.length() > 0.3:
		clip = "walk"
	sync_anim_state = clip
	_play_anim(clip)

func _play_anim(clip_name: String) -> void:
	if _anim_player == null or clip_name == _current_clip:
		return
	if _anim_player.has_animation(clip_name):
		_anim_player.play(clip_name, 0.15)
		_current_clip = clip_name

## Called externally (by remote-peer sync) to mirror animation state.
func apply_remote_anim_state(clip_name: String) -> void:
	if is_multiplayer_authority():
		return
	_play_anim(clip_name)

func play_one_shot(clip_name: String) -> void:
	_play_anim(clip_name)

func eat(item_id: String) -> bool:
	var item := ItemDatabase.get_item(item_id)
	if item.get("type", "") != "food":
		return false
	if InventorySystem.remove_item(item_id, 1) <= 0:
		return false
	hunger = min(MAX_HUNGER, hunger + float(item.get("restore_hunger", 10.0)))
	stats_changed.emit()
	play_one_shot("pick-up")
	return true

## Health is server-authoritative: only the server ever computes the new
## value; it is then broadcast to every peer (including the target's own
## client) so everyone's replicated `health` and death/respawn timing agree.
## This matters because the Player node's MultiplayerSynchronizer authority
## is the OWNING client (needed so that peer can drive its own movement),
## which means the server's local writes to `health` would otherwise never
## get replicated out via the normal synchronizer direction.
func apply_damage(amount: float, attacker: Node) -> void:
	if not multiplayer.is_server() or _is_dead or amount <= 0.0:
		return
	_receive_health.rpc(max(0.0, health - amount))

func heal(amount: float) -> void:
	if not multiplayer.is_server():
		return
	_receive_health.rpc(min(MAX_HEALTH, health + amount))

@rpc("any_peer", "call_local", "reliable")
func _receive_health(new_health: float) -> void:
	if not multiplayer.is_server() and multiplayer.get_remote_sender_id() != 1:
		return  # only trust the server (or ourselves, if we ARE the server)
	health = new_health
	stats_changed.emit()
	if health <= 0.0 and not _is_dead:
		_die()

@rpc("any_peer", "call_remote", "reliable")
func _request_self_damage(amount: float) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	# sender == 0 means this was a genuine local (non-networked) call, e.g.
	# single-player with no active MultiplayerPeer; always trust that case.
	if sender != 0 and sender != int(str(name).to_int()):
		return  # a peer may only report damage against its own player node
	apply_damage(amount, null)

func _die() -> void:
	_is_dead = true
	play_one_shot("die")
	died.emit()
	await get_tree().create_timer(3.0).timeout
	_respawn()

func _respawn() -> void:
	health = MAX_HEALTH
	hunger = MAX_HUNGER
	stamina = MAX_STAMINA
	_is_dead = false
	var island := get_tree().current_scene
	if island and island.has_method("get_spawn_position"):
		global_position = island.get_spawn_position(int(str(name).to_int()))
	stats_changed.emit()
