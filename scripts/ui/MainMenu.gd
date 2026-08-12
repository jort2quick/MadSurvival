extends Control

@onready var name_edit: LineEdit = %NameEdit
@onready var port_edit: LineEdit = %PortEdit
@onready var ip_edit: LineEdit = %IPEdit
@onready var pvp_check: CheckBox = %PVPCheck
@onready var status_label: Label = %StatusLabel

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	port_edit.text = str(NetworkManager.DEFAULT_PORT)
	NetworkManager.connected_to_server.connect(_on_connected)
	NetworkManager.connection_failed.connect(_on_connection_failed)

func _resolve_name() -> String:
	return name_edit.text if name_edit.text.strip_edges() != "" else "Player"

func _resolve_port() -> int:
	return int(port_edit.text) if port_edit.text.is_valid_int() else NetworkManager.DEFAULT_PORT

func _on_single_player_pressed() -> void:
	GameState.local_player_name = _resolve_name()
	get_tree().change_scene_to_file("res://scenes/world/StarterIsland.tscn")

func _on_host_pressed() -> void:
	var err := NetworkManager.host_game(_resolve_port(), _resolve_name(), pvp_check.button_pressed)
	if err == OK:
		get_tree().change_scene_to_file("res://scenes/world/StarterIsland.tscn")
	else:
		status_label.text = "Could not host (port already in use?)"

func _on_join_pressed() -> void:
	var ip := ip_edit.text.strip_edges() if ip_edit.text.strip_edges() != "" else "127.0.0.1"
	status_label.text = "Connecting to %s..." % ip
	var err := NetworkManager.join_game(ip, _resolve_port(), _resolve_name())
	if err != OK:
		status_label.text = "Could not start connection."

func _on_connected() -> void:
	get_tree().change_scene_to_file("res://scenes/world/StarterIsland.tscn")

func _on_connection_failed() -> void:
	status_label.text = "Connection failed. Check the IP/port and try again."
