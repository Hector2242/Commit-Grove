extends MultiMeshInstance3D
## The meadow itself: thousands of small tufts over every stretch of ground the camera can see.
## meadow.gd adds the odd clump and rosette on top. Tufts stand close together near the viewer and
## grow wider and further apart into the distance, where a single blade would be thinner than a pixel.
## They come up in a fixed order as days are earned, and none of them ever moves its root.
const World := preload("res://world/world.gd")
const Rocks := preload("res://world/rocks/rocks.gd")
const Garden := preload("res://garden.gd")
const Burrows := preload("res://world/ecology/understory.gd")
const EYE := Vector2(0.0, 30.65)
const BLADES := 7
const STEPS := 20

var paint := ShaderMaterial.new()
var steps := PackedVector4Array()

## Blades along the water that are there from the first day.
var early := 0


func plant(terrain: Node) -> void:
	name = "Turf"
	var rng := RandomNumberGenerator.new()
	rng.seed = 4021
	var drifts := FastNoiseLite.new()
	drifts.seed = 21
	drifts.frequency = 0.16
	var tufts := []
	# One tuft per cell of a grid whose cells grow with the distance, each a little off its middle.
	var z := 18.0
	while z > -27.0:
		var away := EYE.y - z
		var gap := clampf(away * 0.0118, 0.17, 0.62)
		var depth := gap * 1.5
		var half := minf(away * 0.80, 34.0)
		var x := -half
		while x < half:
			var spot := Vector2(x + rng.randf_range(-0.5, 0.5) * gap, z + rng.randf_range(-0.5, 0.5) * depth)
			x += gap
			var height := grass_height(terrain, spot, drifts)
			if height <= 0.02:
				continue
			# Far off a blade has to be longer to be seen at all.
			height *= lerpf(1.0, 1.75, smoothstep(34.0, 50.0, away))
			# Where the ground stays damp the first blades come up before anything else has grown.
			var order := rng.randf()
			if away < 40.0 and terrain.height_at(spot.x, spot.y) < 0.66 and absf(spot.x + 1.6) < 12.0 and order < 0.62:
				order -= 1.0
				early += 1
			tufts.append([order, spot, height * rng.randf_range(0.72, 1.28), gap / 0.24, rng.randf_range(-0.7, 0.7), rng.randf()])
		z -= depth
	upland(terrain, rng, tufts)
	tufts.sort_custom(func(a, b): return a[0] < b[0])
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = tuft(rng)
	multimesh.instance_count = tufts.size()
	var data := PackedFloat32Array()
	data.resize(tufts.size() * 16)
	var i := 0
	for entry in tufts:
		var spot: Vector2 = entry[1]
		var height: float = entry[2]
		var wide: float = entry[3]
		var slope_x: float = terrain.height_at(spot.x + 0.3, spot.y) - terrain.height_at(spot.x - 0.3, spot.y)
		var slope_z: float = terrain.height_at(spot.x, spot.y + 0.3) - terrain.height_at(spot.x, spot.y - 0.3)
		var normal := Vector3(-slope_x, 0.6, -slope_z).normalized()
		var stand := Basis(Vector3.UP, entry[4]).scaled(Vector3(wide, height, wide))
		var row := [stand.x.x, stand.y.x, stand.z.x, spot.x, stand.x.y, stand.y.y, stand.z.y,
			terrain.bank_height_at(spot.x, spot.y) - 0.02, stand.x.z, stand.y.z, stand.z.z, spot.y,
			normal.x, normal.z, height, entry[5]]
		for value: float in row:
			data[i] = value
			i += 1
	multimesh.buffer = data
	paint.shader = preload("res://world/plants/turf.gdshader")
	steps.resize(STEPS)
	paint.set_shader_parameter("steps", steps)
	material_override = paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 1.0


## The hills behind the falls, wherever the camera sees them. They lie almost edge on, so it is the
## tufts standing up along every fold that give them a surface and a ragged crest.
func upland(terrain: Node, rng: RandomNumberGenerator, tufts: Array) -> void:
	var z := -21.0
	while z > -62.0:
		var away := EYE.y - z
		var gap := away * 0.0105
		var x := -minf(away * 0.62, 30.0)
		while x < 30.0:
			var spot := Vector2(x + rng.randf_range(-0.5, 0.5) * gap, z + rng.randf_range(-0.5, 0.5) * gap)
			x += gap
			var ground: float = terrain.height_at(spot.x, spot.y)
			if (ground <= 8.0 and spot.y > -27.0) or ground < 0.4 or absf(spot.x + 8.6) < 1.5 and spot.y > -27.0:
				continue
			var height := away * rng.randf_range(0.0036, 0.0082)
			if in_sight(terrain, spot, ground + height):
				tufts.append([rng.randf(), spot, height, gap / 0.27, rng.randf_range(-0.7, 0.7), rng.randf()])
		z -= gap * 1.25
	# Along the rim of the cliff the turf hangs on until it is too steep to stand.
	for i in 3400:
		var spot := Vector2(rng.randf_range(-21.0, 1.6), rng.randf_range(-19.0, -13.7))
		var ground: float = terrain.height_at(spot.x, spot.y)
		var steep: float = terrain.steepness_at(spot.x, spot.y)
		if ground > 3.2 and steep > 0.36 and steep < (0.70 if spot.x < -3.8 else 0.74) and absf(spot.x + 8.6) > 0.9:
			tufts.append([rng.randf(), spot, rng.randf_range(0.30, 0.62), rng.randf_range(1.5, 2.3), rng.randf_range(-0.7, 0.7), rng.randf()])


## Whether the camera can see this spot over the ground in front of it.
func in_sight(terrain: Node, spot: Vector2, height: float) -> bool:
	var away := EYE.distance_to(spot)
	var step := 0.9
	var walked := step
	while walked < away - 12.0:
		var share := walked / away
		var over := spot.lerp(EYE, share)
		if terrain.height_at(over.x, over.y) > lerpf(height, 12.0, share):
			return false
		walked += step
		step = minf(step * 1.12, 3.0)
	return true


## Seven thin blades fanned out from one root, one unit high. They face the viewer, give or take,
## because the camera never moves.
func tuft(rng: RandomNumberGenerator) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var index := 0
	for blade in BLADES:
		var side := (blade - (BLADES - 1) * 0.5) / ((BLADES - 1) * 0.5)
		var foot := Vector3(side * 0.125 + rng.randf_range(-0.02, 0.02), 0.0, rng.randf_range(-0.10, 0.10))
		var tall := rng.randf_range(0.62, 1.0) * (1.0 - 0.18 * absf(side))
		var lean := Vector3(side * rng.randf_range(0.04, 0.15), 0.0, rng.randf_range(-0.05, 0.05))
		var turn := Basis(Vector3.UP, rng.randf_range(-0.6, 0.6))
		var wide := turn * Vector3(rng.randf_range(0.021, 0.032), 0.0, 0.0)
		var own := rng.randf()
		for row: Array in [[0.0, 0.8], [0.55, 1.0], [1.0, 0.0]]:
			var share: float = row[0]
			var middle := foot + Vector3.UP * tall * share + lean * share * share
			for edge: float in ([-1.0, 1.0] if row[1] > 0.0 else [0.0]):
				surface.set_uv2(Vector2(own, 0.0))
				surface.set_uv(Vector2(edge, share * tall))
				surface.set_normal(Vector3.UP)
				surface.add_vertex(middle + wide * edge * float(row[1]))
		for corner in [0, 1, 3, 0, 3, 2, 2, 3, 4]:
			surface.add_index(index + corner)
		index += 5
	return surface.commit()


## Meters of grass at a spot. None in the water, on sand, on rock or under the trunks, short where
## the garden's seedlings have to show, tall in the drifts and at the foot of a stone.
func grass_height(terrain: Node, spot: Vector2, drifts: FastNoiseLite) -> float:
	var ground: float = terrain.height_at(spot.x, spot.y)
	var steep: float = terrain.steepness_at(spot.x, spot.y)
	# The green shoulder beside the cliff is steep and grows grass all the same.
	var shoulder := spot.x > -3.4 and spot.x < 7.0 and spot.y < -11.0
	var brow := ground > 7.8 and spot.y < -11.0
	if ground < 0.24 or steep > (0.72 if shoulder else (0.60 if brow else 0.36)) or spot.distance_to(World.TREE_SPOT) < 0.85:
		return 0.0
	# Behind the brow of the cliff nothing shows.
	if ground > 8.0 and spot.y < -21.0:
		return 0.0
	var near_stone := 0.0
	for rock: Array in Rocks.PLACED:
		var gap: float = spot.distance_to(Vector2(rock[1], rock[2])) - 0.36 * float(rock[3])
		if gap < 0.0:
			return 0.0
		near_stone = maxf(near_stone, 1.0 - smoothstep(0.0, 0.55, gap))
	var drift := smoothstep(-0.35, 0.55, drifts.get_noise_2d(spot.x, spot.y))
	var height := lerpf(0.21, 0.44, drift) + 0.10 * near_stone
	height *= smoothstep(0.24, 0.46, ground)
	for den: Vector2 in Burrows.DENS:
		if spot.distance_to(den) < 0.55:
			return 0.0
	if Garden.OPEN_GROUND.has_point(spot):
		height = minf(height, 0.21)
	return height


func show_cover(cover: float) -> void:
	multimesh.visible_instance_count = early + roundi((multimesh.instance_count - early) * clampf(cover, 0.0, 1.0))


## Tells the grass who is standing in it. Each entry is x, z, reach and weight.
func press(marks: Array[Vector4]) -> void:
	for i in STEPS:
		steps[i] = marks[i] if i < marks.size() else Vector4.ZERO
	paint.set_shader_parameter("steps", steps)
