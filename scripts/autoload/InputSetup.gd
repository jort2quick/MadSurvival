extends Node
## Registers InputMap actions at runtime instead of hand-editing the binary
## [input] section of project.godot. Runs first among autoloads so every
## other script can rely on these actions existing from frame one.

func _init() -> void:
	_add_key("move_forward", KEY_W)
	_add_key("move_back", KEY_S)
	_add_key("move_left", KEY_A)
	_add_key("move_right", KEY_D)
	_add_key("sprint", KEY_SHIFT)
	_add_key("jump", KEY_SPACE)
	_add_key("interact", KEY_E)
	_add_key("toggle_inventory", KEY_TAB)
	_add_key("toggle_crafting", KEY_C)
	_add_key("toggle_build", KEY_B)
	_add_key("drop_item", KEY_G)
	_add_key("emote_wave", KEY_V)
	_add_key("cancel", KEY_ESCAPE)
	_add_key("rotate_placement", KEY_R)
	for i in range(1, 6):
		_add_key("hotbar_%d" % i, KEY_0 + i)
	_add_mouse("primary_action", MOUSE_BUTTON_LEFT)
	_add_mouse("secondary_action", MOUSE_BUTTON_RIGHT)

func _add_key(action: String, keycode: Key) -> void:
	if InputMap.has_action(action):
		InputMap.action_erase_events(action)
	else:
		InputMap.add_action(action)
	var ev := InputEventKey.new()
	ev.keycode = keycode
	InputMap.action_add_event(action, ev)

func _add_mouse(action: String, button: MouseButton) -> void:
	if InputMap.has_action(action):
		InputMap.action_erase_events(action)
	else:
		InputMap.add_action(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)
