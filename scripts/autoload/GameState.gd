extends Node
## Session-wide settings and shared multiplayer session info.
## Lives once per running process (host process and each client process
## each have their own copy, kept in sync for the bits that matter via
## NetworkManager RPCs).

signal pvp_changed(enabled: bool)
signal player_roster_changed()

const SPAWN_RADIUS := 3.0

var pvp_enabled: bool = false
var local_player_name: String = "Player"

## peer_id -> { "name": String, "is_host": bool }
var connected_players: Dictionary = {}

func set_pvp_enabled(enabled: bool) -> void:
	pvp_enabled = enabled
	pvp_changed.emit(enabled)

func register_player(peer_id: int, player_name: String, is_host: bool) -> void:
	connected_players[peer_id] = {"name": player_name, "is_host": is_host}
	player_roster_changed.emit()

func unregister_player(peer_id: int) -> void:
	connected_players.erase(peer_id)
	player_roster_changed.emit()

func clear_session() -> void:
	connected_players.clear()
	pvp_enabled = false

func get_spawn_offset(index: int) -> Vector3:
	var angle := index * (TAU / 8.0)
	return Vector3(cos(angle), 0.0, sin(angle)) * SPAWN_RADIUS
