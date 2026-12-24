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
	["boulder_c", 8.8, -9.3, 2.5, 60.0],
	["boulder_a", 7.0, -3.9, 2.2, 250.0],
	["slab_b", 6.2, 0.2, 2.1, 120.0],
	["slab_a", -4.6, 5.3, 2.0, 10.0],
	["boulder_e", 3.6, 5.9, 1.5, 160.0],
	["boulder_d", 12.5, -9.0, 2.1, 210.0],
	["boulder_b", -10.6, 7.6, 3.6, 330.0],
	["boulder_d", 11.2, 7.2, 3.0, 100.0],
	["pebble_b", -9.4, 7.9, 0.9, 40.0],
]
## Boulders that lay elsewhere when the first gardens were sown. Seeds still go round the old spot, or
## every saved garden would grow on differently. This one stood in the way behind the left oak, and
## whoever went there had to walk where the crown hides it.
const FORMER := [["boulder_c", 8.2, -6.6, 2.5, 60.0]]
## Outcrops on the hills behind the falls and down the long flank beside them.
const UPLAND := [
	["boulder_c", -3.9, -22.4, 1.7, 20.0], ["boulder_a", -3.0, -24.2, 2.3, 130.0], ["boulder_c", -2.9, -30.5, 2.4, 300.0],
	["boulder_a", -5.3, -25.6, 1.9, 40.0], ["boulder_d", -11.4, -24.5, 1.8, 170.0], ["boulder_b", -13.4, -26.0, 2.3, 320.0],
	["boulder_c", -10.2, -40.5, 2.8, 60.0], ["boulder_a", -7.2, -46.0, 3.2, 200.0], ["boulder_e", -4.6, -48.5, 2.9, 110.0],
	["boulder_c", 1.8, -42.0, 2.6, 30.0], ["boulder_b", 4.6, -49.5, 3.2, 220.0], ["boulder_d", 9.4, -40.5, 2.4, 95.0],
	["boulder_a", -19.4, -13.0, 1.6, 45.0], ["boulder_d", -20.6, -12.0, 1.3, 260.0], ["boulder_c", -18.4, -12.4, 1.1, 130.0],
	["slab_a", -21.6, -10.6, 1.4, 20.0],
]
## How deep each rock sinks into the ground, as a share of its height. Half-buried rocks look heavy.
const SINK := 0.15
const COLUMNS := ["column_a", "column_b", "column_c", "column_d"]
const PEBBLES := ["pebble_a", "pebble_b", "pebble_c"]
const PEBBLE_COUNT := 70
## Columns stay at least this far from the waterfall's center line, so the water drops through a gap.
const FALLS_GAP := 3.0

@export var material: ShaderMaterial

## The kit's meshes by name, as Blender named them, weathered.
var kit := {}
## The same with a quarter of the faces, for stones no larger than a rabbit.
var small := {}
## Every rock's transform, grouped by kit mesh name. Tests read this.
var spots := {}
var rng := RandomNumberGenerator.new()
var overgrowth: MultiMeshInstance3D


func place(terrain: Node) -> void:
	rng.seed = 9
	load_kit()
	add_cliff_columns(terrain)
	for rock in PLACED:
		add(terrain, rock[0], Vector2(rock[1], rock[2]), rock[3], deg_to_rad(rock[4]))
	for rock: Array in UPLAND:
		# The steeper the slope, the more of the stone is still in the hill.
		var buried: float = lerpf(0.18, 0.62, smoothstep(0.05, 0.42, terrain.steepness_at(rock[1], rock[2])))
		var base := Vector3(rock[1], terrain.height_at(rock[1], rock[2]), rock[2])
		base.y -= buried * kit[rock[0]].get_aabb().size.y * float(rock[3])
		add_at(rock[0], base, rock[3], deg_to_rad(rock[4]))
	add_pebbles(terrain)
	var all_rocks := MeshInstance3D.new()
	all_rocks.name = "AllRocks"
	all_rocks.mesh = merged_mesh(terrain)
	all_rocks.material_override = material
	add_child(all_rocks)


## Soil has gathered in the cracks of the old boulders, and grass has found its way up there: a few
## tufts along the edges, hanging over them here and there. The backs stay bare for the sun.
func overgrow(terrain: Node, turf: MultiMeshInstance3D) -> void:
	const PER_METER := 60.0
	var dice := RandomNumberGenerator.new()
	dice.seed = 88
	var blades: Array[Array] = []
	for name: String in spots:
		if not (name.begins_with("boulder") or name.begins_with("slab")):
			continue
		var shape: Array = kit[name].surface_get_arrays(0)
		var points: PackedVector3Array = shape[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = shape[Mesh.ARRAY_NORMAL]
		var corners: PackedInt32Array = shape[Mesh.ARRAY_INDEX] if shape[Mesh.ARRAY_INDEX] else PackedInt32Array(range(points.size()))
		for place: Transform3D in spots[name]:
			var size := place.basis.get_scale().x
			if place.origin.z < -12.0 or size < 1.3:
				continue
			for i in range(0, corners.size(), 3):
				var a := place * points[corners[i]]
				var b := place * points[corners[i + 1]]
				var c := place * points[corners[i + 2]]
				var up := (place.basis * (normals[corners[i]] + normals[corners[i + 1]] + normals[corners[i + 2]])).normalized()
				if up.y < 0.80:
					continue
				var many := (b - a).cross(c - a).length() * 0.5 * PER_METER * smoothstep(0.80, 0.90, up.y)
				for k in int(many + dice.randf()):
					var u := sqrt(dice.randf())
					var v := dice.randf()
					var spot := a * (1.0 - u) + b * (u * (1.0 - v)) + c * (u * v)
					if spot.y < terrain.height_at(spot.x, spot.z) + 0.02:
						continue
					var out := Vector2(spot.x - place.origin.x, spot.z - place.origin.z).length() / (0.5 * size)
					# In clumps, and hardly any in the middle.
					var clump := 0.5 + 0.5 * sin(spot.x * 3.7 + sin(spot.z * 2.9) * 1.6)
					if clump < 0.62 or dice.randf() > smoothstep(0.45, 0.85, out):
						continue
					blades.append([spot - up * 0.02, up, lerpf(0.27, 0.13, smoothstep(0.35, 0.95, out)) * dice.randf_range(0.7, 1.25)])
	# In no order, so that a young valley has a few blades on every stone.
	for i in range(blades.size() - 1, 0, -1):
		var j := dice.randi_range(0, i)
		var other := blades[i]
		blades[i] = blades[j]
		blades[j] = other
	var grass := MultiMeshInstance3D.new()
	grass.name = "Overgrowth"
	var layer := MultiMesh.new()
	layer.transform_format = MultiMesh.TRANSFORM_3D
	layer.use_custom_data = true
	layer.mesh = turf.multimesh.mesh
	layer.instance_count = blades.size()
	for i in blades.size():
		var blade := blades[i]
		var up: Vector3 = blade[1]
		var stand := Basis(Quaternion(Vector3.UP, up.lerp(Vector3.UP, 0.5).normalized())) * Basis(Vector3.UP, dice.randf_range(-0.7, 0.7))
		layer.set_instance_transform(i, Transform3D(stand.scaled_local(Vector3(1.0, blade[2], 1.0)), blade[0]))
		layer.set_instance_custom_data(i, Color(up.x, up.z, blade[2], dice.randf()))
	grass.multimesh = layer
	grass.material_override = turf.material_override
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grass.layers = turf.layers
	add_child(grass)
	overgrowth = grass


## The stones turn green with the meadow.
func green(cover: float) -> void:
	overgrowth.multimesh.visible_instance_count = roundi(overgrowth.multimesh.instance_count * lerpf(0.06, 1.0, clampf(cover, 0.0, 1.0)))


func load_kit() -> void:
	var scene: Node = KIT.instantiate()
	for child in scene.find_children("*", "MeshInstance3D"):
		var title := String(child.name)
		kit[title] = weathered(title, child.mesh, 2 if title.begins_with("column") else (1 if title.begins_with("pebble") else 2))
		small[title] = weathered(title, child.mesh, 1) if title.begins_with("boulder") else kit[title]
	scene.free()


## The kit's rocks have a few dozen large flat faces, and up close that looks sawn. Here frost and rain
## get to work on them: every face is split a few times, the corners wear down, and what is left of
## the planes is broken up. Neighbors share their corners, so nothing tears.
static func weathered(title: String, source: Mesh, turns: int) -> Mesh:
	var column := title.begins_with("column")
	var arrays := source.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var spots := PackedVector3Array()
	var faces := PackedInt32Array()
	var known := {}
	for corner: int in arrays[Mesh.ARRAY_INDEX]:
		var key := Vector3i((points[corner] * 2048.0).round())
		if not known.has(key):
			known[key] = spots.size()
			spots.append(points[corner])
		faces.append(known[key])
	for level in turns:
		var middles := {}
		var split := PackedInt32Array()
		for i in range(0, faces.size(), 3):
			var half := PackedInt32Array([0, 0, 0])
			for k in 3:
				var a := faces[i + k]
				var b := faces[i + (k + 1) % 3]
				var edge := Vector2i(mini(a, b), maxi(a, b))
				if not middles.has(edge):
					middles[edge] = spots.size()
					spots.append((spots[a] + spots[b]) * 0.5)
				half[k] = middles[edge]
			split.append_array(PackedInt32Array([faces[i], half[0], half[2], half[0], faces[i + 1], half[1], half[2], half[1], faces[i + 2], half[0], half[1], half[2]]))
		faces = split
		if level < 2:
			wear(spots, faces, 0.42 if level == 0 else 0.55)
	var grit := FastNoiseLite.new()
	grit.seed = hash(title)
	grit.fractal_octaves = 1
	grit.frequency = 1.0
	var outward := normals_of(spots, faces)
	for i in spots.size():
		var p := spots[i]
		var push: float
		if column:
			# It breaks along its beds, so the steps in it run level, and between two of them it bulges.
			var bed := p.y * 9.0 + 0.9 * grit.get_noise_3dv(p * Vector3(3.4, 1.6, 3.4) + Vector3.ONE * 7.0)
			push = 0.017 * grit.get_noise_3dv(p * Vector3(9.0, 5.0, 9.0)) + 0.009 * grit.get_noise_3dv(p * 23.0) - 0.013 * pow(absf(2.0 * fposmod(bed, 1.0) - 1.0), 4.0)
		else:
			push = 0.040 * grit.get_noise_3dv(p * 3.1) + 0.024 * grit.get_noise_3dv(p * 7.3 + Vector3.ONE * 3.0)
		spots[i] = p + outward[i] * push
	var shape := []
	shape.resize(Mesh.ARRAY_MAX)
	shape[Mesh.ARRAY_VERTEX] = spots
	shape[Mesh.ARRAY_NORMAL] = normals_of(spots, faces)
	shape[Mesh.ARRAY_INDEX] = faces
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, shape)
	return mesh


## Moves every corner part of the way to the middle of its neighbors, and most where it sticks out.
static func wear(spots: PackedVector3Array, faces: PackedInt32Array, amount: float) -> void:
	var sums := PackedVector3Array()
	var counts := PackedInt32Array()
	sums.resize(spots.size())
	counts.resize(spots.size())
	for i in range(0, faces.size(), 3):
		for k in 3:
			var a := faces[i + k]
			sums[a] += spots[faces[i + (k + 1) % 3]] + spots[faces[i + (k + 2) % 3]]
			counts[a] += 2
	for i in spots.size():
		if counts[i] > 0:
			spots[i] = spots[i].lerp(sums[i] / counts[i], amount)


static func normals_of(spots: PackedVector3Array, faces: PackedInt32Array) -> PackedVector3Array:
	var normals := PackedVector3Array()
	normals.resize(spots.size())
	for i in range(0, faces.size(), 3):
		var a := spots[faces[i]]
		var out := (spots[faces[i + 2]] - a).cross(spots[faces[i + 1]] - a)
		for k in 3:
			normals[faces[i + k]] += out
	for i in normals.size():
		normals[i] = normals[i].normalized()
	return normals


## Walks along the cliff, finds where the ground climbs steepest, and stands a column there,
## scaled to reach from the foot of the cliff to just past its top.
func add_cliff_columns(terrain: Node) -> void:
	var x := -26.0
	while x < -1.0:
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


## Copies every placed rock into one mesh, each moved, turned and scaled into place. What is well
## under the ground stays out of it. That is a third of all the faces.
func merged_mesh(terrain: Node) -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var faces := PackedInt32Array()
	for mesh_name in spots:
		var shape: Array = kit[mesh_name].surface_get_arrays(0)
		var corners: PackedVector3Array = shape[Mesh.ARRAY_VERTEX]
		var outward: PackedVector3Array = shape[Mesh.ARRAY_NORMAL]
		var order: PackedInt32Array = shape[Mesh.ARRAY_INDEX]
		for rock: Transform3D in spots[mesh_name]:
			var first := points.size()
			var turn := rock.basis.orthonormalized()
			var buried := PackedByteArray()
			for i in corners.size():
				var at := rock * corners[i]
				points.append(at)
				normals.append(turn * outward[i])
				buried.append(int(terrain.height_at(at.x, at.z) - at.y > 0.10))
			for i in range(0, order.size(), 3):
				if not (buried[order[i]] and buried[order[i + 1]] and buried[order[i + 2]]):
					faces.append_array(PackedInt32Array([first + order[i], first + order[i + 1], first + order[i + 2]]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = faces
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## The highest point of the stone nearest this spot, for something that wants to perch on it.
func peak(spot: Vector2, reach: float) -> Vector3:
	var corners: PackedVector3Array = get_node("AllRocks").mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var best := Vector3(spot.x, -INF, spot.y)
	for corner in corners:
		if corner.y > best.y and Vector2(corner.x, corner.z).distance_to(spot) < reach:
			best = corner
	return best
