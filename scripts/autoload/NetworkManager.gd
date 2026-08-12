extends Node
## Host-authoritative networking. Whoever calls host_game() is the server;
## everyone else calls join_game() and connects to that host's IP.

signal server_started()
signal connected_to_server()
signal connection_failed()
signal disconnected_from_server()
signal player_roster_updated()
signal kicked_from_server(reason: String)

const DEFAULT_PORT := 8910
const MAX_PLAYERS := 8

var is_multiplayer_active: bool = false

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	# If we get disconnected (dropped, kicked, or the host closed the game)
	# while in-session, fall back to the main menu instead of leaving the
	# player stuck in a dead world.
	disconnected_from_server.connect(_return_to_menu)
	kicked_from_server.connect(func(_reason): _return_to_menu())

func _return_to_menu() -> void:
	leave_game()
	if get_tree().current_scene and get_tree().current_scene.scene_file_path != "res://scenes/ui/MainMenu.tscn":
		get_tree().change_scene_to_file("res://scenes/ui/MainMenu.tscn")

func host_game(port: int, player_name: String, pvp_enabled: bool) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS)
	if err != OK:
		push_error("Failed to host on port %d: %s" % [port, err])
		return err
	multiplayer.multiplayer_peer = peer
	is_multiplayer_active = true
	GameState.local_player_name = player_name
	GameState.set_pvp_enabled(pvp_enabled)
	GameState.register_player(multiplayer.get_unique_id(), player_name, true)
	server_started.emit()
	player_roster_updated.emit()
	return OK

func join_game(ip: String, port: int, player_name: String) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		push_error("Failed to connect to %s:%d: %s" % [ip, port, err])
		return err
	multiplayer.multiplayer_peer = peer
	is_multiplayer_active = true
	GameState.local_player_name = player_name
	return OK

func leave_game() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	is_multiplayer_active = false
	GameState.clear_session()

## --- Peer lifecycle -------------------------------------------------------

func _on_peer_connected(_peer_id: int) -> void:
	pass  # Spawning happens once the client reports ready (see announce_ready);
	      # this guarantees its StarterIsland scene, and therefore its
	      # MultiplayerSpawner, already exists to receive the replicated player.

func _on_peer_disconnected(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	GameState.unregister_player(peer_id)
	_broadcast_roster()
	# Only the server frees the spawned node; MultiplayerSpawner replicates
	# that removal out to every client automatically.
	if get_tree().current_scene and get_tree().current_scene.has_method("despawn_player"):
		get_tree().current_scene.despawn_player(peer_id)

func _on_connected_to_server() -> void:
	connected_to_server.emit()

func _on_connection_failed() -> void:
	is_multiplayer_active = false
	connection_failed.emit()

func _on_server_disconnected() -> void:
	is_multiplayer_active = false
	disconnected_from_server.emit()

## --- Name / roster exchange ------------------------------------------------

## Called by a client once ITS OWN copy of StarterIsland (and therefore its
## MultiplayerSpawner) is ready to receive a replicated player node.
@rpc("any_peer", "call_remote", "reliable")
func announce_ready(player_name: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	GameState.register_player(sender_id, player_name, false)
	_broadcast_roster()
	if get_tree().current_scene and get_tree().current_scene.has_method("spawn_player"):
		get_tree().current_scene.spawn_player(sender_id)

func _broadcast_roster() -> void:
	receive_roster.rpc(GameState.connected_players, GameState.pvp_enabled)

@rpc("authority", "call_local", "reliable")
func receive_roster(roster: Dictionary, pvp_enabled: bool) -> void:
	GameState.connected_players = roster
	GameState.pvp_enabled = pvp_enabled
	player_roster_updated.emit()

## --- Host controls ----------------------------------------------------------

func set_pvp(enabled: bool) -> void:
	if not multiplayer.is_server():
		return
	GameState.set_pvp_enabled(enabled)
	_broadcast_roster()

func kick_peer(peer_id: int) -> void:
	if not multiplayer.is_server() or peer_id == multiplayer.get_unique_id():
		return
	notify_kicked.rpc_id(peer_id, "Kicked by host")
	# Give the RPC a moment to flush before dropping the connection.
	await get_tree().create_timer(0.3).timeout
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.disconnect_peer(peer_id)

@rpc("authority", "call_remote", "reliable")
func notify_kicked(reason: String) -> void:
	kicked_from_server.emit(reason)
