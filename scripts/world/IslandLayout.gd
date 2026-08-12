class_name IslandLayout
extends RefCounted
## Hand-authored (not runtime-noise-generated) layout data for the starter
## island. Zone boundaries, prop variety and animal placements are all
## chosen here; only the exact scatter position within each zone's bounds
## uses a fixed-seed RNG so the island is dense without hand-typing every
## single tree. The seed never changes, so the layout is identical every
## time the scene loads.

const TREE_MODELS := [
	"res://assets/kenney/survival_kit/Models/GLB format/tree.glb",
	"res://assets/kenney/survival_kit/Models/GLB format/tree-tall.glb",
	"res://assets/kenney/survival_kit/Models/GLB format/tree-autumn.glb",
]
const ROCK_MODELS := [
	"res://assets/kenney/survival_kit/Models/GLB format/rock-a.glb",
	"res://assets/kenney/survival_kit/Models/GLB format/rock-b.glb",
	"res://assets/kenney/survival_kit/Models/GLB format/rock-c.glb",
	"res://assets/kenney/survival_kit/Models/GLB format/resource-stone.glb",
	"res://assets/kenney/survival_kit/Models/GLB format/resource-stone-large.glb",
]
const GRASS_MODELS := [
	"res://assets/kenney/survival_kit/Models/GLB format/patch-grass.glb",
	"res://assets/kenney/survival_kit/Models/GLB format/patch-grass-large.glb",
	"res://assets/kenney/survival_kit/Models/GLB format/grass.glb",
]

## Coastline fishing spots (south-west arc, near the beach/water edge).
const FISHING_SPOTS := [
	Vector3(-62.1, 0.2, 10.9),
	Vector3(-62.1, 0.2, -10.9),
	Vector3(-54.6, 0.2, -31.5),
	Vector3(-40.5, 0.2, -48.3),
	Vector3(-21.6, 0.2, -59.2),
]

const ANIMALS := [
	{"model": "animal-bunny", "friendly": true, "pos": Vector3(-14, 0, 10)},
	{"model": "animal-bunny", "friendly": true, "pos": Vector3(-18, 0, 16)},
	{"model": "animal-chick", "friendly": true, "pos": Vector3(-10, 0, 6)},
	{"model": "animal-cat", "friendly": true, "pos": Vector3(-6, 0, 2)},
	{"model": "animal-cow", "friendly": true, "pos": Vector3(-20, 0, 4)},
	{"model": "animal-deer", "friendly": false, "pos": Vector3(4, 0, 30)},
	{"model": "animal-deer", "friendly": false, "pos": Vector3(12, 0, 26)},
	{"model": "animal-fox", "friendly": false, "pos": Vector3(-4, 0, 24)},
	{"model": "animal-fox", "friendly": false, "pos": Vector3(8, 0, 34)},
	{"model": "animal-hog", "friendly": false, "pos": Vector3(18, 0, 20)},
]

## Returns Array[Dictionary]: {path: String, pos: Vector3, rot_y: float}
static func scatter_forest(rng: RandomNumberGenerator) -> Array:
	return _scatter(rng, TREE_MODELS, 26, 14.0, 46.0, deg_to_rad(35.0), deg_to_rad(155.0))

static func scatter_rocks(rng: RandomNumberGenerator) -> Array:
	return _scatter(rng, ROCK_MODELS, 18, 14.0, 46.0, deg_to_rad(-70.0), deg_to_rad(30.0))

static func scatter_grass(rng: RandomNumberGenerator) -> Array:
	return _scatter(rng, GRASS_MODELS, 20, 10.0, 42.0, deg_to_rad(150.0), deg_to_rad(260.0))

## angle_from/angle_to define an island sector (radians, measured from +X
## axis around Y) so each resource type clusters into its own zone.
static func _scatter(rng: RandomNumberGenerator, models: Array, count: int,
		radius_min: float, radius_max: float, angle_from: float, angle_to: float) -> Array:
	var result: Array = []
	for i in range(count):
		var t := rng.randf()
		var radius := lerp(radius_min, radius_max, rng.randf())
		var angle := lerp(angle_from, angle_to, t) + rng.randf_range(-0.08, 0.08)
		var pos := Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		result.append({
			"path": models[rng.randi() % models.size()],
			"pos": pos,
			"rot_y": rng.randf_range(0.0, TAU),
		})
	return result
