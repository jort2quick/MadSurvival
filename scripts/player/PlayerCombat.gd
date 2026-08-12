extends Node
## Melee combat. Damage is always resolved on the server: the attacker's
## client just requests an attack, the server checks range/cooldown/PVP and
## applies damage, which then propagates back out via the target's own
## replicated `health` property.

const ATTACK_RANGE := 3.0
const ATTACK_DAMAGE := 15.0
const ATTACK_COOLDOWN := 0.6

@onready var player: CharacterBody3D = get_parent()
var _cooldown_timer: float = 0.0

func _process(delta: float) -> void:
	if _cooldown_timer > 0.0:
		_cooldown_timer -= delta

func attack_target(target: Node) -> void:
	if _cooldown_timer > 0.0 or not player.is_multiplayer_authority():
		return
	_cooldown_timer = ATTACK_COOLDOWN
	player.play_one_shot("attack-melee-right")
	request_attack.rpc_id(1, target.get_path())

@rpc("any_peer", "call_remote", "reliable")
func request_attack(target_path: NodePath) -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	var scene := player.get_tree().current_scene
	var attacker: Node = scene.get_node_or_null("Players/%d" % sender_id)
	var target: Node = scene.get_node_or_null(target_path)
	if attacker == null or target == null or target == attacker:
		return
	if attacker.global_position.distance_to(target.global_position) > ATTACK_RANGE * 1.5:
		return
	if target.is_in_group("players"):
		if not GameState.pvp_enabled:
			return
		target.apply_damage(ATTACK_DAMAGE, attacker)
	elif target.has_method("take_damage"):
		target.take_damage(ATTACK_DAMAGE, attacker)
