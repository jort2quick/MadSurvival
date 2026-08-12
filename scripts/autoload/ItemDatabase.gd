extends Node
## Loads data/items.json and data/recipes.json once and exposes lookups.

var items: Dictionary = {}
var recipes: Dictionary = {}
var recipe_order: Array[String] = []

func _ready() -> void:
	items = _load_json("res://data/items.json")
	var recipe_list: Array = _load_json_array("res://data/recipes.json")
	for r in recipe_list:
		recipes[r["id"]] = r
		recipe_order.append(r["id"])

func _load_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("ItemDatabase: could not open %s" % path)
		return {}
	var text := f.get_as_text()
	var parsed = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}

func _load_json_array(path: String) -> Array:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("ItemDatabase: could not open %s" % path)
		return []
	var text := f.get_as_text()
	var parsed = JSON.parse_string(text)
	return parsed if parsed is Array else []

func get_item(item_id: String) -> Dictionary:
	return items.get(item_id, {})

func has_item(item_id: String) -> bool:
	return items.has(item_id)

func get_item_color(item_id: String) -> Color:
	var item := get_item(item_id)
	if item.is_empty():
		return Color.WHITE
	return Color.html(item.get("color", "ffffff"))

func get_stack_size(item_id: String) -> int:
	return int(get_item(item_id).get("stack_size", 99))

func get_recipe(recipe_id: String) -> Dictionary:
	return recipes.get(recipe_id, {})

func get_all_recipes() -> Array[String]:
	return recipe_order
