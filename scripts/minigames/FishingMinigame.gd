extends Control
## Short (~8s), repeatable reaction minigame: tap primary_action to fight
## gravity and keep a drifting indicator inside a shrinking, re-positioning
## catch zone. Full meter before time runs out = a fish.

signal fishing_finished(success: bool)

const DURATION := 9.0
const TAP_IMPULSE := 480.0
const GRAVITY := 300.0
const MAX_SPEED := 340.0
const PROGRESS_FILL_RATE := 32.0
const PROGRESS_DRAIN_RATE := 20.0
const BAR_HEIGHT := 260.0
const MIN_ZONE_HEIGHT := 44.0
const ZONE_SHRINK_PER_STEP := 8.0

@onready var zone_rect: ColorRect = %CatchZone
@onready var indicator_rect: ColorRect = %Indicator
@onready var progress_bar: TextureProgressBar = %CatchProgress
@onready var result_label: Label = %ResultLabel

var _active: bool = false
var _spot: Node = null
var _indicator_y: float = 0.0
var _indicator_vel: float = 0.0
var _zone_top: float = 0.0
var _zone_height: float = 100.0
var _progress: float = 40.0
var _time_left: float = 0.0
var _zone_retarget_timer: float = 0.0

func _ready() -> void:
	add_to_group("fishing_minigame")
	visible = false
	set_process(false)

func is_active() -> bool:
	return _active

func start_fishing(spot: Node) -> void:
	_spot = spot
	_active = true
	visible = true
	set_process(true)
	result_label.text = ""
	_indicator_y = BAR_HEIGHT * 0.5
	_indicator_vel = 0.0
	_progress = 40.0
	_time_left = DURATION
	_zone_height = 100.0
	_pick_new_zone()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _pick_new_zone() -> void:
	_zone_top = randf_range(0.0, BAR_HEIGHT - _zone_height)
	_zone_retarget_timer = randf_range(1.4, 2.4)

func _process(delta: float) -> void:
	_time_left -= delta
	_zone_retarget_timer -= delta
	if _zone_retarget_timer <= 0.0:
		_zone_height = max(MIN_ZONE_HEIGHT, _zone_height - ZONE_SHRINK_PER_STEP)
		_pick_new_zone()

	if Input.is_action_pressed("primary_action"):
		_indicator_vel -= TAP_IMPULSE * delta
	_indicator_vel += GRAVITY * delta
	_indicator_vel = clamp(_indicator_vel, -MAX_SPEED, MAX_SPEED)
	_indicator_y = clamp(_indicator_y + _indicator_vel * delta, 0.0, BAR_HEIGHT)
	if _indicator_y <= 0.0 or _indicator_y >= BAR_HEIGHT:
		_indicator_vel = 0.0

	var in_zone := _indicator_y >= _zone_top and _indicator_y <= _zone_top + _zone_height
	_progress = clamp(_progress + (PROGRESS_FILL_RATE if in_zone else -PROGRESS_DRAIN_RATE) * delta, 0.0, 100.0)

	_update_visuals()

	if _progress >= 100.0:
		_finish(true)
	elif _progress <= 0.0 or _time_left <= 0.0:
		_finish(false)

func _update_visuals() -> void:
	zone_rect.position.y = _zone_top
	zone_rect.size.y = _zone_height
	indicator_rect.position.y = _indicator_y - 4.0
	progress_bar.value = _progress

func _finish(success: bool) -> void:
	_active = false
	set_process(false)
	result_label.text = "Caught a fish!" if success else "It got away..."
	if success:
		InventorySystem.add_item("fish", 1)
	if _spot and _spot.has_method("start_cooldown"):
		_spot.start_cooldown()
	fishing_finished.emit(success)
	await get_tree().create_timer(1.1).timeout
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
