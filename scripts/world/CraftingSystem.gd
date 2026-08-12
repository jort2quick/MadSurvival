extends Control
## Simple crafting bench UI. Fully local: it only ever reads/writes the
## local player's own InventorySystem, so there's no shared state to
## protect and therefore no need for server round-trips (unlike gathering
## or building, which touch state every player can see).

const SLOT_TEXTURE := preload("res://assets/kenney/ui_pack/Tiles/Large tiles/Thick outline/tile_0002.png")

@onready var list: VBoxContainer = %RecipeList

func _ready() -> void:
	InventorySystem.inventory_changed.connect(_refresh)
	_build_recipe_rows()
	_refresh()

func _build_recipe_rows() -> void:
	for recipe_id in ItemDatabase.get_all_recipes():
		var recipe := ItemDatabase.get_recipe(recipe_id)
		var row := _make_recipe_row(recipe)
		list.add_child(row)

func _make_recipe_row(recipe: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.name = "Recipe_%s" % recipe["id"]
	row.custom_minimum_size = Vector2(0, 44)

	var item := ItemDatabase.get_item(recipe["result"])
	var icon := ColorRect.new()
	icon.custom_minimum_size = Vector2(28, 28)
	icon.color = ItemDatabase.get_item_color(recipe["result"])
	row.add_child(icon)

	var label := Label.new()
	label.custom_minimum_size = Vector2(120, 0)
	var result_amount: int = recipe.get("result_amount", 1)
	label.text = "%s x%d" % [item.get("name", recipe["result"]), result_amount]
	row.add_child(label)

	var cost_label := Label.new()
	cost_label.name = "CostLabel"
	cost_label.custom_minimum_size = Vector2(140, 0)
	var cost_parts: Array[String] = []
	var cost: Dictionary = recipe.get("cost", {})
	for cost_item_id in cost.keys():
		var cost_item := ItemDatabase.get_item(cost_item_id)
		cost_parts.append("%s x%d" % [cost_item.get("name", cost_item_id), int(cost[cost_item_id])])
	cost_label.text = ", ".join(cost_parts)
	row.add_child(cost_label)

	var button := Button.new()
	button.name = "CraftButton"
	button.text = "Craft"
	button.pressed.connect(_on_craft_pressed.bind(recipe["id"]))
	row.add_child(button)

	return row

func _refresh() -> void:
	for row in list.get_children():
		var recipe_id: String = row.name.trim_prefix("Recipe_")
		var recipe := ItemDatabase.get_recipe(recipe_id)
		var button: Button = row.get_node("CraftButton")
		var can_afford := InventorySystem.has_items(recipe.get("cost", {}))
		button.disabled = not can_afford

func _on_craft_pressed(recipe_id: String) -> void:
	var recipe := ItemDatabase.get_recipe(recipe_id)
	if recipe.is_empty():
		return
	var cost: Dictionary = recipe.get("cost", {})
	if not InventorySystem.remove_cost(cost):
		return
	var result_amount: int = int(recipe.get("result_amount", 1))
	var leftover := InventorySystem.add_item(recipe["result"], result_amount)
	if leftover >= result_amount:
		# Backpack was completely full: nothing fit, so refund the cost
		# rather than silently destroying the player's materials.
		for cost_item_id in cost.keys():
			InventorySystem.add_item(cost_item_id, int(cost[cost_item_id]))
