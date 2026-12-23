extends Node3D
## Rocks from the Blender kit in art/models/rocks.glb: columns along the waterfall cliff,
## hand-placed boulders, and pebbles where loose stones collect.
## Rocks never move, so every one of them is merged into a single mesh: one draw call for all rocks.
const KIT := preload("res://art/models/rocks.glb")
const World := preload("res://world/world.gd")
## Hand-placed rocks as [kit mesh, x, z, size, turn in degrees].
## Size multiplies the kit mesh, which is about 1 m across.
const PLACED := [
	["boulder_a", -11.8, -10.2, 3.0, 140.0],
	["boulder_c", -4.2, -11.4, 2.5, 30.0],
	["boulder_e", -12.6, -8.8, 2.2, 200.0],
	["boulder_c", -11.91, -7.14, 1.4, 95.0],
	["boulder_b", -14.22, -3.51, 1.7, 15.0],
	["boulder_d", -13.0, -1.4, 1.8, 290.0],
	["boulder_e", 3.5, -11.5, 1.8, 10.0],
	["boulder_c", 8.2, -6.6, 2.5, 60.0],
	["boulder_a", 7.0, -3.9, 2.2, 250.0],
	["slab_b", 6.2, 0.2, 2.1, 120.0],
	["slab_a", -4.6, 5.3, 2.0, 10.0],
	["boulder_e", 3.6, 5.9, 1.5, 160.0],
	["boulder_d", 12.5, -9.0, 2.1, 210.0],
	["boulder_b", -10.6, 7.6, 3.6, 330.0],
	["boulder_d", 11.2, 7.2, 3.0, 100.0],
	["pebble_b", -9.4, 7.9, 0.9, 40.0],
]
## How deep each rock sinks into the ground, as a share of its height. Half-buried rocks look heavy.
const SINK := 0.15
const COLUMNS := ["column_a", "column_b", "column_c", "column_d"]
const PEBBLES := ["pebble_a", "pebble_b", "pebble_c"]
const PEBBLE_COUNT := 70
## Columns stay at least this far from the waterfall's center line, so the water drops through a gap.
const FALLS_GAP := 3.0

@export var material: ShaderMaterial

## The kit's meshes by name, as Blender named them.
var kit := {}
## Every rock's transform, grouped by kit mesh name. Tests read this.
var spots := {}
var rng := RandomNumberGenerator.new()


func place(terrain: Node) -> void:
	rng.seed = 9
	load_kit()
	add_cliff_columns(terrain)
	for rock in PLACED:
		add(terrain, rock[0], Vector2(rock[1], rock[2]), rock[3], deg_to_rad(rock[4]))
	add_pebbles(terrain)
	var all_rocks := MeshInstance3D.new()
	all_rocks.name = "AllRocks"
	all_rocks.mesh = merged_mesh()
	all_rocks.material_override = material
	add_child(all_rocks)


func load_kit() -> void:
	var scene: Node = KIT.instantiate()
	for child in scene.find_children("*", "MeshInstance3D"):
		kit[String(child.name)] = child.mesh
	scene.free()


## Walks along the cliff, finds where the ground climbs steepest, and stands a column there,
## scaled to reach from the foot of the cliff to just past its top.
func add_cliff_columns(terrain: Node) -> void:
	var x := -26.0
	while x < 3.0:
		var face_z := steepest_z(terrain, x)
		if not is_nan(face_z) and absf(x - World.FALLS_X) > FALLS_GAP:
			var foot: float = terrain.height_at(x, face_z + 1.5)
			var top: float = terrain.height_at(x, face_z - 2.5)
			var size := (top - foot) * rng.randf_range(1.02, 1.12)
			var turn := rng.randf_range(-0.45, 0.45)
			var column: String = COLUMNS[rng.randi() % COLUMNS.size()]
			add_at(column, Vector3(x, foot - 0.4, face_z + 0.2), size, turn)
		x += rng.randf_range(1.6, 2.6)


## The z where the ground is steepest along this x, or NAN where there is no cliff.
func steepest_z(terrain: Node, x: float) -> float:
	var best_z := NAN
	var best := 0.5
	for i in 57:
		var z := -20.0 + i * 0.25
		var steepness: float = terrain.steepness_at(x, z)
		if steepness > best:
			best = steepness
			best_z = z
	return best_z


## Loose stones gather on the dry side of the waterline and at the foot of the cliff, in small clusters.
func add_pebbles(terrain: Node) -> void:
	var clusters := FastNoiseLite.new()
	clusters.seed = 4
	clusters.frequency = 0.25
	var count := 0
	for attempt in PEBBLE_COUNT * 60:
		if count == PEBBLE_COUNT:
			break
		var spot := Vector2(rng.randf_range(-20.0, 16.0), rng.randf_range(-15.0, 10.0))
		var ground: float = terrain.height_at(spot.x, spot.y)
		var at_waterline := ground > 0.05 and ground < 0.45
		var below_cliff: bool = ground > 0.0 and ground < 2.0 and terrain.steepness_at(spot.x, spot.y - 1.5) > 0.5
		var near_tree := spot.distance_to(World.TREE_SPOT) < 2.0
		var under_falls := absf(spot.x - World.FALLS_X) < FALLS_GAP and spot.y < -10.0
		var channel := spot.x < -10.7 and spot.y < -4.0 and spot.y > -10.7
		var wanted := (at_waterline or below_cliff) and not near_tree and not under_falls and not channel
		if wanted and clusters.get_noise_2d(spot.x, spot.y) > 0.15:
			add(terrain, PEBBLES[count % PEBBLES.size()], spot, rng.randf_range(0.25, 0.7), rng.randf() * TAU)
			count += 1


## Sets a rock into the ground. On a slope its base follows the lowest ground under it, so no edge floats,
## but never more than a third of its height below the ground at its center, or a rock beside the
## pool would follow the pool floor and vanish under water.
func add(terrain: Node, mesh_name: String, spot: Vector2, size: float, turn: float) -> void:
	var height: float = kit[mesh_name].get_aabb().size.y * size
	var center: float = terrain.height_at(spot.x, spot.y)
	var lowest := center
	var reach := size * 0.4
	for offset in [Vector2(reach, 0), Vector2(-reach, 0), Vector2(0, reach), Vector2(0, -reach)]:
		lowest = minf(lowest, terrain.height_at(spot.x + offset.x, spot.y + offset.y))
	var ground := maxf(lowest, center - height / 3.0)
	add_at(mesh_name, Vector3(spot.x, ground - height * SINK, spot.y), size, turn)


func add_at(mesh_name: String, base: Vector3, size: float, turn: float) -> void:
	if not kit.has(mesh_name):
		push_error("rocks.glb has no mesh named " + mesh_name)
		return
	if not spots.has(mesh_name):
		spots[mesh_name] = []
	spots[mesh_name].append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * size), base))


## Copies every placed rock into one mesh, each moved, turned and scaled into place.
func merged_mesh() -> ArrayMesh:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for mesh_name in spots:
		for rock: Transform3D in spots[mesh_name]:
			builder.append_from(kit[mesh_name], 0, rock)
	return builder.commit()
