extends Area3D
## A marker along the coastline the player can cast a line at. Purely
## client-local (the reward is only added to the requesting player's own
## inventory), so no server round-trip is needed -- consistent with how
## crafting works.

@export var cooldown: float = 2.5

var _on_cooldown: bool = false

func get_ui_kind() -> String:
	return "fishing"

func open_ui(player: Node) -> void:
	if _on_cooldown:
		return
	var minigame := player.get_tree().get_first_node_in_group("fishing_minigame")
	if minigame:
		_on_cooldown = true
		minigame.start_fishing(self)

func start_cooldown() -> void:
	await get_tree().create_timer(cooldown).timeout
	_on_cooldown = false
