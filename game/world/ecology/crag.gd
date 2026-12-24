extends Node3D
## The goats and their mountain. Shelves of rock stand out from the cliff beside the falls, and
## the herd uses them like stairs: down from the brow, from shelf to shelf for a mouthful no one
## else can reach, out to the very edge to look over the valley, and back up again. They graze and
## rest on top, the billies settle things with their horns, and the kid goes where its mother goes.
const Forms := preload("res://world/nest/forms.gd")
const Fur := preload("res://world/wildlife/fur.gd")
const Bedtime := preload("res://world/wildlife/bedtime.gd")
const Mirror := preload("res://world/water/mirror.gd")
const FIRST_DAY := 180
## Shelves as x, height, width and which way they tilt their grass. Their depth comes from the rock.
const SHELVES := [
	Vector4(-12.6, 9.05, 2.0, 0.0), Vector4(-14.7, 7.55, 2.1, 1.0), Vector4(-12.5, 6.15, 1.9, 2.0),
	Vector4(-15.7, 5.40, 2.2, 3.0), Vector4(-17.5, 8.80, 2.0, 4.0), Vector4(-19.2, 7.25, 2.1, 5.0),
	Vector4(-13.3, 4.05, 2.0, 6.0),
	Vector4(-5.3, 8.45, 2.0, 7.0), Vector4(-3.5, 7.00, 1.9, 8.0), Vector4(-5.4, 5.60, 2.0, 9.0), Vector4(-3.7, 4.20, 2.0, 10.0)]
## Where the top of the mountain runs out over the drop, as x, height and width. The climb begins here.
const BROWS := [Vector3(-14.7, 11.18, 3.0), Vector3(-18.3, 11.32, 2.8), Vector3(-4.7, 10.55, 2.8)]
const BACK := -15.3
## Good places on top, as x and z.
const TOP := [Vector2(-14.5, -15.6), Vector2(-11.9, -16.3), Vector2(-18.6, -15.8), Vector2(-16.4, -17.4), Vector2(-13.2, -18.6),
	Vector2(-10.6, -18.4), Vector2(-4.4, -16.4), Vector2(-6.2, -17.0), Vector2(-4.6, -19.0), Vector2(-6.7, -18.9),
	Vector2(-17.5, -14.7), Vector2(-15.1, -14.3)]
## The last two are the marks where the billies settle things: flat turf at the very edge, against
## the sky, where the whole valley can watch.
const RING := 10
## A stone in the stream above the falls. One hop to it and one across.
const FORD := Vector2(-8.65, -18.5)
## Pull of the ground on a leaping goat, in meters per second squared. It is twice the real one. The
## goats are drawn larger than life, and at their size anything less looks as if they floated.
const WEIGHT := 19.0
const REACH := 3.55
const CLIMB := 2.75

class Place:
	var spot := Vector3.ZERO
	## A shelf is reached by leaping. A brow is the lip of the top, reached on foot as well.
	var shelf := false
	var brow := false
	## Which way is out over the drop, and how far one can go that way.
	var edge := 0.0
	## How much a shelf rises toward the right, in meters per meter.
	var lean := 0.0
	var links: Array[int] = []

class Goat:
	var body: Node3D
	var head: Node3D
	var coat: MeshInstance3D
	var legs: Array[Dictionary] = []
	var size := 1.0
	var kid := false
	var billy := false
	var hours: Bedtime
	## The place it stands at or is leaving, and the way it still has to go.
	var here := 0
	var way: Array[int] = []
	var at := Vector3.ZERO
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	var yaw := 0.0
	var aim := 0.0
	var spin := 0.0
	var speed := 0.0
	var n := 0.0
	var gait := 0.0
	## 0 to 1 through a leap, or below 0 while it gathers itself.
	var leap := -1.0
	var gather := 0.0
	var flight := 0.6
	var climb := 0.3
	var landed := 0.0
	var mode := "look"
	var until := 0.0
	var hunger := 0.5
	var bold := 0.5
	var tired := 0.2
	var browse := 0.0
	var down := 0.0
	var doze := 0.0
	var gaze := 0.0
	var tilt := 0.0
	var wish := 0.0
	var rear := 0.0
	var charge := 0.0
	var foe: Goat
	var bouts := 0
	var stuck := 0.0
	var posed := 0.0
	## How far a leap swings out from the wall, and whether the last blow has thrown it back yet.
	var clear := 0.0
	var thrown := true
	## Somebody behind it wants to get past.
	var asked := false
	var feet: Array[Dictionary] = []

var herd: Array[Goat] = []
var places: Array[Place] = []
var lips: Array[Rect2] = []
var rims: Array[PackedVector3Array] = []
var ground: Node
var rng := RandomNumberGenerator.new()
var session_seed := 0
var last := -1.0
var clock := 0.0
var shelf_grass: MultiMeshInstance3D
var icicles := MultiMeshInstance3D.new()
var pillows := MultiMeshInstance3D.new()
var stone_paint: ShaderMaterial
## How often two billies have met head on, and where, since somebody last looked.
var knocks := 0
var clashes: Array[Vector3] = []
## A challenge runs until this time. Then they lose interest and leave each other alone for a while.
var duel := 0.0
var next_quarrel := 30.0


## Builds the ledges. They were there before anybody moved in.
func setup(land: Node, rocks: Node, turf: MultiMeshInstance3D = null) -> void:
	ground = land
	build_places(rocks)
	if turf:
		green(turf)
	freeze()


## Where on the cliff the herd stands, for whatever else wants to grow there.
func ledges() -> Array[Vector3]:
	var spots: Array[Vector3] = []
	for place in places:
		if place.shelf:
			spots.append(place.spot)
	return spots


func populate(session: int) -> void:
	session_seed = session
	rng.seed = session + 3891
	for i in 4:
		herd.append(build(i))


## --- The mountain ---

func build_places(rocks: Node) -> void:
	var wall: TriangleMesh = rocks.get_node("AllRocks").mesh.generate_triangle_mesh()
	var stone := SurfaceTool.new()
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dice := RandomNumberGenerator.new()
	dice.seed = 77
	for shelf: Vector4 in SHELVES:
		var face := feel(wall, shelf.x, shelf.y - 0.1, shelf.z)
		var front := face.y + 0.95
		var back := minf(face.x, face.y - 0.6) - 0.5
		# No bed of rock lies quite level after ten thousand winters.
		var lean := 0.135 * sin(shelf.x * 7.3 + shelf.y * 2.1)
		slab(stone, wall, Vector3(shelf.x, shelf.y, (front + back) * 0.5), shelf.z * 0.5, (front - back) * 0.5, 0.95, dice, 2.35, lean)
		var place := Place.new()
		place.lean = lean
		place.spot = Vector3(shelf.x, shelf.y, front - 0.62)
		place.shelf = true
		places.append(place)
	for brow: Vector3 in BROWS:
		var front := feel(wall, brow.x, brow.y - 0.9, brow.z).y + 0.75
		slab(stone, wall, Vector3(brow.x, brow.y, (front + BACK) * 0.5), brow.z * 0.5, (front - BACK) * 0.5, 0.95, dice, 1.45)
		var place := Place.new()
		place.spot = Vector3(brow.x, brow.y, front - 0.70)
		place.brow = true
		places.append(place)
		lips.append(Rect2(brow.x - brow.z * 0.5, BACK, brow.z, front - BACK))
	var shelves := MeshInstance3D.new()
	shelves.name = "Shelves"
	shelves.mesh = stone.commit()
	stone_paint = rocks.material.duplicate()
	stone_paint.set_shader_parameter("bare_ledges", 1.0)
	shelves.material_override = stone_paint
	add_child(shelves)
	for spot: Vector2 in TOP:
		var place := Place.new()
		place.spot = Vector3(spot.x, ground.height_at(spot.x, spot.y), spot.y)
		places.append(place)
	var ford := Place.new()
	ford.spot = Vector3(FORD.x, 10.02, FORD.y)
	places.append(ford)
	var boulder := MeshInstance3D.new()
	boulder.name = "Ford"
	boulder.mesh = rocks.kit["boulder_a"]
	boulder.material_override = rocks.material
	boulder.position = Vector3(FORD.x, 9.18, FORD.y)
	boulder.scale = Vector3(1.6, 1.62, 1.6)
	add_child(boulder)
	var top: Dictionary = boulder.mesh.generate_triangle_mesh().intersect_ray(Vector3(0.0, 3.0, 0.0), Vector3.DOWN)
	if not top.is_empty():
		ford.spot.y = boulder.position.y + top.position.y * boulder.scale.y - 0.02
	for i in places.size():
		for j in places.size():
			if i == j:
				continue
			var a := places[i]
			var b := places[j]
			var gap := Vector2(a.spot.x - b.spot.x, a.spot.z - b.spot.z).length()
			var rise := absf(a.spot.y - b.spot.y)
			if a.shelf and not b.shelf and not b.brow or b.shelf and not a.shelf and not a.brow:
				continue
			var on_foot := not a.shelf and not b.shelf
			var wet := i == places.size() - 1 or j == places.size() - 1
			if on_foot and not wet:
				# Two places on top join by an open walk that does not cross the stream.
				if gap < 6.5 and (a.spot.x + 8.6) * (b.spot.x + 8.6) > 0.0 and rise < 1.6:
					a.links.append(j)
			elif gap < REACH and rise < CLIMB:
				a.links.append(j)


## How deep and how near the rock is behind a ledge of this width.
func feel(wall: TriangleMesh, x: float, y: float, width: float) -> Vector2:
	var nearest := -20.0
	var deepest := 20.0
	for k in 5:
		var hit := wall.intersect_ray(Vector3(x + (k - 2) * width * 0.2, y, 6.0), Vector3.FORWARD)
		var face: float = hit.position.z if not hit.is_empty() else -13.0
		nearest = maxf(nearest, face)
		deepest = minf(deepest, face)
	return Vector2(deepest, nearest)


## A ledge the way frost leaves one: a bed of rock that swells out of the wall, is wide enough to
## stand on in the middle and runs out into the face on both sides, over two thinner beds broken
## back under it. `out` is how far it stands clear of the wall.
func slab(stone: SurfaceTool, wall: TriangleMesh, at: Vector3, half_width: float, half_depth: float, out: float, dice: RandomNumberGenerator, runs := 2.35, lean := 0.0) -> void:
	const POINTS := 13
	var reach := [half_width * dice.randf_range(0.62, 1.0) * runs, half_width * dice.randf_range(0.62, 1.0) * runs]
	var tips := [dice.randf_range(-0.42, 0.30), dice.randf_range(-0.42, 0.30)]
	var bed := dice.randf_range(0.20, 0.42)
	var second := dice.randf_range(0.30, 0.75)
	var third := dice.randf_range(0.40, 1.00)
	var slide := dice.randf_range(-0.35, 0.35)
	var bites := PackedFloat32Array()
	for k in POINTS:
		bites.append(dice.randf_range(-0.16, 0.05))
	# Frost does not cut along a ruler. The beds are thicker here and thinner there, their lips have
	# crumbled, and in places a whole block is gone.
	var frost := RandomNumberGenerator.new()
	frost.seed = roundi(at.x * 97.0 + at.y * 31.0) + 5
	var sag := PackedFloat32Array()
	var crumbled := PackedFloat32Array()
	for k in POINTS:
		var along := absf(-1.0 + 2.0 * k / (POINTS - 1.0)) * half_width * runs * 0.8
		var trodden := along < maxf(1.0, half_width * 0.55)
		sag.append(frost.randf_range(0.55, 1.75))
		crumbled.append(0.0 if trodden else -0.17 * pow(frost.randf(), 1.6))
		if not trodden and frost.randf() < 0.34:
			bites[k] -= frost.randf_range(0.18, 0.42)
			crumbled[k] -= 0.12
	var rings: Array[PackedVector3Array] = []
	# How long, how far down and how far back each edge of the three beds is.
	for edge: Array in [[1.0, 0.0, 0.0], [0.98, bed, 0.05], [0.72, bed + 0.04, 0.34], [0.66, bed + second, 0.38], [0.42, bed + second + 0.05, 0.66], [0.30, bed + second + third, 0.96]]:
		var ring := PackedVector3Array()
		for k in POINTS:
			var t := -1.0 + 2.0 * k / (POINTS - 1.0)
			var side := 0 if t < 0.0 else 1
			var x: float = t * float(reach[side])
			var level := half_width * 0.80
			var past: float = clampf((absf(x) - level) / (float(reach[side]) - level), 0.0, 1.0)
			# Past the part they stand on it breaks off in steps, each lower and further back.
			var broken := floorf(past * 3.0 + 0.4) / 3.0
			var stands := lerpf(1.0, 0.04, pow(lerpf(past, broken, 0.6), 0.85)) + bites[k] * (1.0 if edge[1] <= bed else 1.7) * (1.0 + 1.2 * past)
			var corner := at + Vector3(x * float(edge[0]) + slide * float(edge[1]),
				lean * x + float(tips[side]) * broken - 0.20 * broken + crumbled[k] - float(edge[1]) * lerpf(1.0, 0.62, past) * sag[k],
				half_depth - out + out * (stands - float(edge[2])))
			if past > 0.0:
				# Out there it follows the rock behind it, in and out, until it has sunk into it.
				var hit := wall.intersect_ray(Vector3(corner.x, corner.y - 0.05, 6.0), Vector3.FORWARD)
				var rock: float = hit.position.z if not hit.is_empty() else at.z - half_depth
				corner.z = minf(corner.z, lerpf(at.z + half_depth, rock - 0.22, smoothstep(0.0, 1.0, past)))
			ring.append(corner)
		# The back of it is somewhere inside the wall.
		ring.append(at + Vector3(float(reach[1]) * 0.4, -float(edge[1]), -half_depth))
		ring.append(at + Vector3(-float(reach[0]) * 0.4, -float(edge[1]), -half_depth))
		rings.append(ring)
	var sides := rings[0].size()
	var middle := at + Vector3(0.0, 0.02, -half_depth * 0.3)
	for k in sides:
		var next := (k + 1) % sides
		face(stone, middle + Vector3.DOWN * 0.6, middle, rings[0][k], rings[0][next])
		for i in 5:
			# The undersides between two beds look down, the beds themselves look out.
			var core := at + Vector3(0.0, -bed * 0.5, -half_depth * 0.6) if i < 2 else (at + Vector3(0.0, -bed - second * 0.5, -half_depth * 0.8) if i < 4 else at + Vector3(0.0, -bed - second - third * 0.5, -half_depth))
			face(stone, core, rings[i][k], rings[i + 1][k], rings[i][next])
			face(stone, core, rings[i][next], rings[i + 1][k], rings[i + 1][next])
	rims.append(rings[0].slice(0, POINTS))


## Icicles along the lips, for when snow lies. A few long ones with short ones beside them.
func freeze() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 97
	var spots: Array[Transform3D] = []
	for i in rims.size():
		var rim := rims[i]
		for cluster in dice.randi_range(3, 5) if i < SHELVES.size() else dice.randi_range(5, 8):
			var at := dice.randf_range(0.6, rim.size() - 1.7)
			var long := dice.randf_range(0.30, 0.95)
			for k in dice.randi_range(2, 5):
				var along := clampf(at + 0.11 * k * dice.randf_range(0.7, 1.4), 0.0, rim.size() - 1.01)
				var lip := rim[int(along)].lerp(rim[int(along) + 1], fposmod(along, 1.0))
				var length := long * (1.0 if k == 0 else dice.randf_range(0.25, 0.70))
				var thick := lerpf(0.55, 1.0, length)
				spots.append(Transform3D(Basis(Vector3.UP, dice.randf() * TAU).scaled(Vector3(thick, length, thick)), lip + Vector3(0.0, -0.05, 0.05)))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 5:
		var a := Vector3(0.072 * cos(TAU * k / 5.0), 0.0, 0.072 * sin(TAU * k / 5.0))
		var b := Vector3(0.072 * cos(TAU * (k + 1) / 5.0), 0.0, 0.072 * sin(TAU * (k + 1) / 5.0))
		for corner: Array in [[a, 0.0], [b, 0.0], [Vector3.DOWN, 1.0]]:
			tool.set_normal(((a + b) if corner[1] > 0.5 else corner[0]).normalized())
			tool.set_uv(Vector2(0.0, corner[1]))
			tool.add_vertex(corner[0])
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://world/ecology/icicle.gdshader")
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = tool.commit()
	many.instance_count = spots.size()
	for i in spots.size():
		many.set_instance_transform(i, spots[i])
		many.set_instance_custom_data(i, Color(dice.randf(), 0.0, 0.0, 0.0))
	icicles.name = "Icicles"
	icicles.multimesh = many
	icicles.material_override = paint
	icicles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	icicles.layers = Mirror.HIDDEN
	icicles.visible = false
	add_child(icicles)
	pile_up(dice)


## Pillows of snow at the back of every ledge, against the wall. Without them a ledge in winter is a
## white board that somebody has pushed into the rock.
func pile_up(dice: RandomNumberGenerator) -> void:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 1.0
	ball.is_hemisphere = true
	ball.radial_segments = 12
	ball.rings = 4
	var spots: Array[Transform3D] = []
	for i in rims.size():
		var left := INF
		var right := -INF
		for p in rims[i]:
			left = minf(left, p.x)
			right = maxf(right, p.x)
		var place := places[i]
		var room := right - left
		var count := 4 if i < SHELVES.size() else 6
		for k in count:
			var x := left + room * (k + dice.randf_range(0.25, 0.75)) / count
			var out := 1.0 - pow(absf(2.0 * (x - left) / room - 1.0), 3.0)
			var broad := room / count * dice.randf_range(0.55, 0.85)
			var tall := dice.randf_range(0.16, 0.34) * lerpf(0.6, 1.0, out)
			var at := Vector3(x, place.spot.y + place.lean * (x - place.spot.x) - 0.03, place.spot.z - dice.randf_range(0.34, 0.62) - 0.30 * (1.0 - out))
			spots.append(Transform3D(Basis(Vector3.UP, dice.randf_range(-0.4, 0.4)).scaled(Vector3(broad, tall, dice.randf_range(0.30, 0.44))), at))
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://world/ecology/pillow.gdshader")
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = ball
	many.instance_count = spots.size()
	for i in spots.size():
		many.set_instance_transform(i, spots[i])
		many.set_instance_custom_data(i, Color(dice.randf(), 0.0, 0.0, 0.0))
	pillows.name = "Pillows"
	pillows.multimesh = many
	pillows.material_override = paint
	pillows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pillows.layers = Mirror.HIDDEN
	pillows.visible = false
	add_child(pillows)


## Grass on the shelves, hanging over their lips, and creepers down the wall from the brow.
func green(turf: MultiMeshInstance3D) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 411
	var blades: Array[Array] = []
	for i in rims.size():
		var rim := rims[i]
		var middle := Vector3.ZERO
		for p in rim:
			middle += p / rim.size()
		for k in (17 if i < SHELVES.size() else 40):
			var side := dice.randi() % rim.size()
			var lip := rim[side].lerp(rim[(side + 1) % rim.size()], dice.randf())
			if lip.z < middle.z - 0.2:
				continue
			# Thick along the lip, thin where the goats stand.
			var inward := pow(dice.randf(), 2.2) * 0.75
			var spot := lip.lerp(middle, inward)
			var hangs := inward < 0.10
			var stand := Basis(Vector3.UP, dice.randf_range(-0.7, 0.7))
			if hangs:
				stand = Basis(Vector3.RIGHT, dice.randf_range(1.5, 2.5)) * stand
			blades.append([spot - Vector3.UP * 0.02, stand, dice.randf_range(0.18, 0.40), dice.randf_range(0.9, 1.5)])
	for i in rims.size():
		if i in [2, 5, 9]:
			continue
		var rim := rims[i]
		for k in (3 if i < SHELVES.size() else 6):
			var side := dice.randi() % rim.size()
			var lip := rim[side].lerp(rim[(side + 1) % rim.size()], dice.randf())
			if lip.z < places[i].spot.z + 0.1:
				continue
			var fall := dice.randf_range(0.5, 1.2) * (1.0 if i < SHELVES.size() else 1.9)
			var at := lip + Vector3(0.0, 0.0, 0.05)
			for step in int(fall / 0.13):
				at += Vector3(dice.randf_range(-0.035, 0.035), -0.13, 0.0)
				blades.append([at, Basis(Vector3.RIGHT, dice.randf_range(2.2, 2.9)) * Basis(Vector3.UP, dice.randf_range(-1.2, 1.2)), dice.randf_range(0.17, 0.25) * (1.0 - 0.4 * step * 0.13 / fall), 0.9])
	var grass := MultiMeshInstance3D.new()
	grass.name = "Shelf grass"
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = turf.multimesh.mesh
	many.instance_count = blades.size()
	for i in blades.size():
		var blade := blades[i]
		var stand: Basis = blade[1]
		var tall: float = blade[2]
		many.set_instance_transform(i, Transform3D(stand.scaled_local(Vector3(blade[3], tall, blade[3])), blade[0]))
		many.set_instance_custom_data(i, Color(0.0, 0.35, tall, dice.randf()))
	grass.multimesh = many
	grass.material_override = turf.material_override.duplicate()
	grass.material_override.set_shader_parameter("hanging", 1.0)
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(grass)
	shelf_grass = grass


## One flat face that looks away from the core of the stone.
func face(stone: SurfaceTool, core: Vector3, a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal := (b - a).cross(c - a).normalized()
	var outward := normal.dot((a + b + c) / 3.0 - core) > 0.0
	for corner: Vector3 in ([a, c, b] if outward else [a, b, c]):
		stone.set_normal(normal if outward else -normal)
		stone.add_vertex(corner)


## The height underfoot. A shelf is flat. On top the ground decides, until the brow juts out of it.
func level(goat: Goat, p: Vector3) -> float:
	var place := places[goat.here]
	if goat.leap >= 0.0:
		return p.y
	if place.shelf or goat.here == places.size() - 1:
		return place.spot.y + place.lean * (p.x - place.spot.x)
	var soil: float = ground.height_at(p.x, p.z)
	for i in lips.size():
		var lip := lips[i]
		if absf(p.x - lip.get_center().x) < lip.size.x * 0.8 and p.z > lip.position.y - 0.5:
			return maxf(soil, lerpf(soil, BROWS[i].y, smoothstep(lip.position.y - 0.5, lip.position.y + 0.5, p.z)))
	return soil


## The fewest hops from one place to another. Empty if there is no way.
func find_way(from: int, to: int, taken: Array[int], direct := false) -> Array[int]:
	# Every trip has its own taste in stones, so the same two places are not joined by the same leaps.
	# Only a goat with a score to settle takes the shortest.
	var came := {from: -1}
	var cost := {from: 0.0}
	var open: Array[int] = [from]
	while not open.is_empty():
		var i := open[0]
		for other in open:
			if cost[other] < cost[i]:
				i = other
		open.erase(i)
		if i == to:
			break
		for j in places[i].links:
			if j != to and j in taken:
				continue
			var so_far: float = cost[i] + (0.7 + places[i].spot.distance_to(places[j].spot)) * (1.0 if direct else rng.randf_range(0.65, 2.1))
			if not cost.has(j) or so_far < cost[j]:
				cost[j] = so_far
				came[j] = i
				if j not in open:
					open.append(j)
	var way: Array[int] = []
	if not came.has(to):
		return way
	var step := to
	while step != from:
		way.push_front(step)
		step = came[step]
	return way


## --- The goats ---

func build(index: int) -> Goat:
	var goat := Goat.new()
	goat.kid = index == 1
	goat.billy = index in [0, 3]
	goat.size = [0.80, 0.47, 0.72, 0.68][index]
	goat.hours = Bedtime.new("Goat", session_seed + index * 17)
	var body := Node3D.new()
	body.name = ["Billy", "Kid", "Nanny", "Young billy"][index]
	add_child(body)
	body.scale = Vector3.ONE * goat.size
	goat.body = body
	var snow := Color("e9ddc6").lerp(Color("fff3d6"), [0.2, 0.9, 0.6, 0.35][index])
	var side := Color("c9b591") if index != 3 else Color("b89f79")
	var dark := Color("5b4a45")
	var black := Color("271f23")
	var mane := Forms.new()
	mane.loft([Vector4(-0.83, 0.93, 0.035, 0.04), Vector4(-0.76, 0.94, 0.19, 0.15), Vector4(-0.62, 0.96, 0.31, 0.25),
		Vector4(-0.36, 0.96, 0.37, 0.30), Vector4(0.14, 0.96, 0.35, 0.29),
		Vector4(0.46, 1.06, 0.41, 0.31), Vector4(0.67, 1.08, 0.27, 0.20),
		Vector4(0.73, 1.0, 0.05, 0.08)], [[snow, snow, side], [snow, snow, side]], 11)
	mane.rod(Vector3(-0.62, 1.07, 0), Vector3(-0.88, 1.20, 0), 0.09, 0.03, snow)
	goat.coat = mane.finish(body, "Mantle")
	goat.coat.mesh = Fur.coat(goat.coat.mesh, 230.0, 0.21, 0.030, Vector3(-0.75, -0.95, 0.0), index + 5)
	var head := Node3D.new()
	body.add_child(head)
	goat.head = head
	head.position = Vector3(0.43, 1.16, 0)
	var neck := Forms.new()
	neck.rod(Vector3.ZERO, Vector3(0.39, 0.46, 0), 0.29, 0.19, snow, 9)
	var throat := neck.finish(head, "Neck")
	throat.mesh = Fur.coat(throat.mesh, 260.0, 0.19, 0.030, Vector3(-0.35, -1.0, 0.0), index + 31)
	var mask := Forms.new()
	mask.loft([Vector4(0.24, 0.49, 0.06, 0.05), Vector4(0.45, 0.53, 0.24, 0.176),
		Vector4(0.62, 0.48, 0.185, 0.155), Vector4(0.85, 0.36, 0.095, 0.089), Vector4(0.89, 0.36, 0.066, 0.09)],
		[[snow, side], [snow, snow, side], [snow, side], [dark]], 9)
	for beard in (0 if goat.kid else 5):
		mask.rod(Vector3(0.58 - 0.05 * beard, 0.37, 0), Vector3(0.53 - 0.04 * beard, 0.02 + 0.05 * (beard % 2), 0.02 * (beard - 2)), 0.05, 0.006, snow if beard % 2 else side)
	for z: float in [-1.0, 1.0]:
		# A goat's eye is small, but on a pale face half a cliff away it has to be seen.
		mask.oval(Vector3(0.605, 0.516, z * 0.150), Vector3(0.058, 0.055, 0.030), black, 7)
		mask.oval(Vector3(0.629, 0.541, z * 0.177), Vector3(0.014, 0.014, 0.008), Color("fff6de"), 5)
		mask.oval(Vector3(0.878, 0.375, z * 0.034), Vector3(0.030, 0.030, 0.036), black, 6)
		mask.rod(Vector3(0.41, 0.61, z * 0.09), Vector3(0.26, 0.70, z * 0.31), 0.085, 0.012, side)
		# Horns sweep back in one curve, ringed as they grow.
		var horn := Vector3(0.48, 0.657, z * 0.095)
		var rings := 3 if goat.kid else (8 if goat.billy else 6)
		for k in rings:
			var angle := 1.15 + k * 0.17
			var next := horn + Vector3(cos(angle) * 0.115, sin(angle) * 0.115, z * 0.016)
			mask.rod(horn, next, lerpf(0.070, 0.016, float(k) / rings), lerpf(0.066, 0.012, float(k + 1) / rings), black if k % 2 == 0 else dark, 6)
			horn = next
	mask.finish(head, "Face").layers = Mirror.HIDDEN
	for k in 4:
		var thigh := Forms.new()
		var shin := Forms.new()
		var hoof := Forms.new()
		thigh.rod(Vector3.ZERO, Vector3.DOWN * 0.43, 0.155, 0.080, snow if k % 2 == 0 else side, 7)
		shin.rod(Vector3.ZERO, Vector3.DOWN * 0.43, 0.082, 0.045, side, 6)
		hoof.rod(Vector3(0, 0.02, 0), Vector3(0.035, -0.106, 0), 0.056, 0.070, black)
		var hip := Vector3(0.475 if k < 2 else -0.475, 0.92, 0.17 if k % 2 else -0.17)
		var upper := thigh.finish(body, "Thigh", hip)
		upper.mesh = Fur.coat(upper.mesh, 210.0, 0.15, 0.028, Vector3(-0.3, -1.0, 0.0), index * 9 + k)
		goat.legs.append({hip=hip, upper=upper, lower=shin.finish(body, "Shin"), hoof=hoof.finish(body, "Hoof")})
		# The pond only shows the pale shape on the cliff, and a hoof's own shadow is less than a pixel.
		for part: MeshInstance3D in [goat.legs[k].lower, goat.legs[k].hoof]:
			part.layers = Mirror.HIDDEN
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		goat.feet.append({known=false, swinging=false, planted=Vector3.ZERO, from=Vector3.ZERO, to=Vector3.ZERO})
	# White wool is the last thing one can still make out on a mountain at night.
	Forms.glow(body, 0.62)
	return goat


func reset(t: float, hour: float) -> void:
	last = t
	clock = t
	var top := SHELVES.size() + BROWS.size()
	var starts := [top + 3, top + 1, top + 4, top + 7]
	for i in herd.size():
		var goat := herd[i]
		goat.here = starts[i]
		goat.way.clear()
		goat.at = places[goat.here].spot
		goat.yaw = rng.randf_range(-PI, PI)
		goat.aim = goat.yaw
		goat.leap = -1.0
		goat.gather = 0.0
		goat.speed = 0.0
		goat.mode = "look"
		goat.until = t + rng.randf_range(0.5, 5.0)
		goat.hunger = rng.randf_range(0.3, 0.7)
		goat.bold = rng.randf_range(0.5, 1.0)
		goat.tired = rng.randf_range(0.0, 0.4)
		goat.foe = null
		var sleepy := goat.hours.asleep(hour)
		goat.down = float(sleepy)
		goat.doze = float(sleepy)
		if sleepy:
			goat.mode = "rest"
		for foot in goat.feet:
			foot.known = false


func sample(t: float, day: int, eagle: Vector3, rough: float, hour: float, still: bool) -> void:
	for goat in herd:
		goat.body.visible = day >= FIRST_DAY
	if last < 0.0 or t < last:
		reset(t, hour)
	if day < FIRST_DAY:
		last = t
		return
	var dt := clampf(t - last, 0.0, 0.25)
	last = t
	if still:
		for goat in herd:
			var sleepy := goat.hours.asleep(hour)
			goat.down = float(sleepy)
			goat.doze = float(sleepy)
			goat.mode = "rest" if sleepy else "look"
			pose(goat, eagle)
		return
	var steps := maxi(1, ceili(dt / 0.05 - 0.001))
	for i in steps:
		clock += dt / steps
		referee(rough, herd[0].hours.asleep(hour) or herd[3].hours.asleep(hour))
		for goat in herd:
			think(goat, eagle, rough, goat.hours.asleep(hour) and not wakeful(goat), dt / steps)
			move(goat, dt / steps)
	for goat in herd:
		pose(goat, eagle)


## Goats nap in turns. For a while every few minutes one of them is up, looks round and has a mouthful.
func wakeful(goat: Goat) -> bool:
	return fposmod(clock * 0.0042 + 0.27 * herd.find(goat) + 0.31 * sin(clock * 0.0017), 1.0) < 0.17


func taken_by_others(goat: Goat) -> Array[int]:
	var taken: Array[int] = []
	for other in herd:
		if other == goat:
			continue
		taken.append(other.here)
		if not other.way.is_empty():
			taken.append(other.way[0])
			taken.append(other.way[-1])
	return taken


## Whether another goat stands at a place, is in the air on its way there or is nearer to it on foot.
func occupied(goat: Goat, place: int) -> bool:
	for other in herd:
		if other == goat:
			continue
		if other.here == place and (other.way.is_empty() or other.leap < 0.0):
			return true
		if not other.way.is_empty() and other.way[0] == place:
			if other.leap >= 0.0 or other.at.distance_to(places[place].spot) < goat.at.distance_to(places[place].spot):
				return true
	return false


func set_off(goat: Goat, place: int, direct := false) -> bool:
	var taken := taken_by_others(goat)
	if place in taken:
		return false
	var way := find_way(goat.here, place, taken, direct)
	if way.is_empty():
		ask_for_room(goat, place)
		return false
	goat.way = way
	goat.mode = "go"
	next_step(goat)
	return true


## The ledges beside the falls are a stair one goat wide. Whoever stands in the way there is stared at
## until it moves along.
func ask_for_room(goat: Goat, place: int) -> void:
	for step in find_way(goat.here, place, [] as Array[int], true):
		for other in herd:
			if other != goat and other.here == step and other.mode not in ["go", "butt"]:
				other.asked = true
				other.until = minf(other.until, clock + rng.randf_range(0.5, 2.5))


## Lines up the next hop or walk.
func next_step(goat: Goat) -> void:
	if goat.way.is_empty():
		return
	var place := places[goat.way[0]]
	goat.from = goat.at
	goat.to = place.spot
	if place.shelf or place.brow and places[goat.here].shelf:
		# Never quite the same landing twice, so no two leaps draw the same line.
		var aside := rng.randf_range(-0.42, 0.42)
		goat.to += Vector3(aside, place.lean * aside, rng.randf_range(-0.10, 0.08))
	var delta := goat.to - goat.at
	goat.aim = atan2(-delta.z, delta.x)


func hops(goat: Goat) -> bool:
	if goat.way.is_empty():
		return false
	return places[goat.here].shelf or places[goat.way[0]].shelf or goat.way[0] == places.size() - 1 or goat.here == places.size() - 1


func think(goat: Goat, eagle: Vector3, rough: float, sleepy: bool, dt: float) -> void:
	goat.hunger = clampf(goat.hunger + dt * (0.010 - 0.055 * goat.browse), 0.0, 1.0)
	goat.tired = clampf(goat.tired + dt * (0.004 + 0.006 * goat.speed - 0.03 * goat.down), 0.0, 1.0)
	var place := places[goat.here]
	# Nerve runs out on the wall and comes back on top.
	goat.bold = clampf(goat.bold + dt * (-0.014 if place.shelf else 0.016), 0.0, 1.0)
	var hunted := goat.kid and eagle.is_finite() and goat.at.distance_to(eagle) < 9.0
	if goat.mode == "go" or goat.mode == "butt":
		return
	if duel > 0.0 and goat.billy:
		# On its mark, staring the other one down.
		goat.mode = "look"
		goat.until = clock + 1.0
		var foe := herd[3] if goat == herd[0] else herd[0]
		goat.aim = atan2(-(foe.at.z - goat.at.z), foe.at.x - goat.at.x)
		return
	if hunted and goat.mode != "hide":
		# Under its mother's chin, as fast as it can.
		var mother := herd[2]
		if goat.down <= 0.0 and set_off(goat, beside(mother)):
			return
	if goat.mode == "rest":
		if goat.down >= 1.0 and not sleepy and clock > goat.until:
			goat.mode = "rise"
	elif goat.mode == "rise":
		if goat.down <= 0.0:
			goat.mode = "look"
			goat.tired = 0.0
			goat.until = clock + rng.randf_range(1.0, 3.0)
	elif clock > goat.until and goat.rear <= 0.0:
		decide(goat, rough, sleepy, place)


func beside(other: Goat) -> int:
	var best := other.here
	var gap := INF
	for j in places[other.here].links:
		var far := places[j].spot.distance_to(other.at)
		if far < gap and j not in taken_by_others(other):
			gap = far
			best = j
	return best


func decide(goat: Goat, rough: float, sleepy: bool, place: Place) -> void:
	# Mother and kid do not dawdle where the billies meet.
	if not goat.billy and goat.here >= SHELVES.size() + BROWS.size() + RING and goat.here < places.size() - 1 and not sleepy and leave(goat, rough):
		return
	if goat.asked and not sleepy:
		goat.asked = false
		if leave(goat, rough):
			return
	if sleepy or goat.tired > 0.75 and rng.randf() < 0.7:
		if goat.here != places.size() - 1:
			goat.mode = "rest"
			goat.until = clock + rng.randf_range(16.0, 40.0)
			return
	if goat.kid and rng.randf() < 0.72:
		# Wherever she is, that is the place to be.
		var mother := herd[2]
		if goat.here != mother.here and goat.here not in places[mother.here].links and mother.mode != "go" and set_off(goat, beside(mother)):
			return
	if goat.billy and clock > next_quarrel and rng.randf() < 0.8 and rough < 0.4 and quarrel(goat):
		return
	if goat.hunger > 0.35 and rng.randf() < 0.55:
		goat.mode = "browse"
		goat.until = clock + rng.randf_range(4.0, 9.0)
		goat.aim = goat.yaw + rng.randf_range(-0.9, 0.9)
		return
	if place.shelf and rng.randf() < 0.09:
		# Up on the hind legs against the wall, for the leaves nobody else can reach.
		goat.mode = "reach"
		goat.aim = PI * 0.5 + rng.randf_range(-0.3, 0.3)
		goat.until = clock + rng.randf_range(4.0, 7.0)
		return
	if (place.shelf or place.brow) and rng.randf() < 0.48:
		# Out to the lip, hooves together, to look down on everybody.
		goat.mode = "edge"
		goat.aim = -PI * 0.5 + rng.randf_range(-0.55, 0.55)
		goat.until = clock + rng.randf_range(5.0, 12.0)
		return
	if not leave(goat, rough):
		goat.mode = "look"
		goat.until = clock + rng.randf_range(1.5, 4.0)


## Off to somewhere else. Bold ones take the shelves, and nobody climbs in a gale.
func leave(goat: Goat, rough: float) -> bool:
	var best := -INF
	var chosen := -1
	for i in places.size():
		if i == goat.here or i == places.size() - 1:
			continue
		if duel > 0.0 and i >= SHELVES.size() + BROWS.size() + RING:
			continue
		var there := places[i]
		var value := rng.randf() * 0.9 - 0.045 * goat.at.distance_to(there.spot)
		value += (1.5 * goat.bold - 0.1 if there.shelf else (0.75 if there.brow else 0.45)) * (1.0 - 0.9 * rough)
		if goat.kid:
			value -= 0.14 * there.spot.distance_to(herd[2].at)
		if goat.billy and clock > next_quarrel and there.spot.x > -9.0:
			# With a quarrel in the air he keeps to the side of the falls where it will be settled.
			value -= 1.3
		if value > best and i not in taken_by_others(goat):
			best = value
			chosen = i
	return chosen >= 0 and set_off(goat, chosen)


## One billy has had enough of the other. Both make for the ring.
func quarrel(goat: Goat) -> bool:
	var other := herd[3] if goat == herd[0] else herd[0]
	if duel > 0.0 or other.mode in ["go", "rest", "rise", "butt"] or other.down > 0.0 or other.rear > 0.0:
		return false
	if goat.at.x > -9.0:
		# The ring is on the far side of the falls. He goes over there first, and looks for the other one then.
		return set_off(goat, SHELVES.size() + BROWS.size() + rng.randi_range(0, 3), true)
	if other.at.x > -9.0:
		return false
	next_quarrel = clock + rng.randf_range(20.0, 40.0)
	duel = clock + 45.0
	return true


## Sees both to their marks, lets them at it, and ends it when one has had enough.
func referee(rough: float, sleepy: bool) -> void:
	if duel <= 0.0:
		return
	var pair: Array[Goat] = [herd[0], herd[3]]
	var first := SHELVES.size() + BROWS.size() + RING
	if pair[0].mode == "butt":
		if clock > duel or rough > 0.6 or sleepy:
			for one in pair:
				one.bouts = 0
		return
	if clock > duel or rough > 0.6 or sleepy or pair[0].down > 0.0 or pair[1].down > 0.0:
		duel = 0.0
		return
	var ready := true
	# Whoever stands further west takes the western mark.
	var west := 0 if pair[0].at.x < pair[1].at.x else 1
	for i in 2:
		var mark := first + int(i != west)
		for other in herd:
			if other not in pair and other.here == mark and other.mode != "go":
				# The kid has settled on the very spot. They stare until it gets the message.
				other.asked = true
				other.until = minf(other.until, clock + 1.0)
		if pair[i].here == mark and pair[i].mode != "go" and not occupied(pair[i], mark):
			if pair[i].at.distance_to(places[mark].spot) < 0.8:
				ready = ready and absf(angle_difference(pair[i].yaw, pair[i].aim)) < 0.3
				continue
			# He gave up a few steps short of it a moment ago.
			pair[i].way = [mark] as Array[int]
			pair[i].mode = "go"
			next_step(pair[i])
		ready = false
		if pair[i].mode != "go" and pair[i].rear <= 0.0:
			set_off(pair[i], mark, true)
	if not ready:
		return
	var bouts := rng.randi_range(2, 4)
	duel = clock + 24.0
	for i in 2:
		pair[i].mode = "butt"
		pair[i].foe = pair[1 - i]
		pair[i].bouts = bouts
		pair[i].charge = 0.0
		pair[i].rear = 0.0


func move(goat: Goat, dt: float) -> void:
	goat.landed = maxf(0.0, goat.landed - dt * 2.6)
	if goat.mode not in ["reach", "butt"]:
		# Whatever called it away, it comes down onto four feet first.
		goat.rear = move_toward(goat.rear, 0.0, dt * 1.7)
	var wish := 0.0
	if goat.mode == "go" and goat.down <= 0.0:
		if goat.leap >= 0.0:
			fly(goat, dt)
			return
		if occupied(goat, goat.way[0]):
			# Somebody got there first.
			balk(goat, dt)
		elif hops(goat):
			# Turn to face the jump, sink onto the haunches, then go.
			if absf(angle_difference(goat.yaw, goat.aim)) < 0.12 and goat.landed <= 0.0:
				goat.gather = minf(1.0, goat.gather + dt * 2.3)
				if goat.gather >= 1.0:
					goat.leap = 0.0
					goat.gather = 0.0
					goat.from = goat.at
					var hangs := places[goat.here].shelf or places[goat.way[0]].shelf
					goat.clear = (0.34 + 0.08 * goat.from.distance_to(goat.to)) * float(hangs)
					# A real throw: up to a point above both ledges and down again under its own weight.
					var top := maxf(goat.from.y, goat.to.y) + rng.randf_range(0.20, 0.44) + 0.05 * goat.from.distance_to(goat.to)
					goat.climb = sqrt(2.0 * (top - goat.from.y) / WEIGHT)
					goat.flight = goat.climb + sqrt(2.0 * (top - goat.to.y) / WEIGHT)
		else:
			var left := Vector2(goat.to.x - goat.at.x, goat.to.z - goat.at.z).length()
			goat.aim = atan2(-(goat.to.z - goat.at.z), goat.to.x - goat.at.x) if left > 0.25 else goat.yaw
			wish = minf(0.95 * goat.size / 0.72, sqrt(2.0 * 0.9 * left))
			for other in herd:
				if other == goat:
					continue
				# Go round whoever is in the way.
				var gap := Vector2(other.at.x - goat.at.x, other.at.z - goat.at.z)
				var room := 1.15 * (goat.size + other.size)
				var side := angle_difference(goat.aim, atan2(-gap.y, gap.x))
				if gap.length() < room + 0.5 and gap.length() < left + 0.6 and absf(side) < 1.3:
					goat.aim -= (1.3 if side >= 0.0 else -1.3) * smoothstep(room + 0.5, room - 0.2, gap.length())
					if gap.length() < room * 0.72:
						wish = 0.0
			if wish < 0.05:
				balk(goat, dt)
			if left < 0.12:
				arrive(goat)
	elif goat.mode == "butt":
		wish = spar(goat, dt)
	elif goat.mode == "reach":
		goat.rear = move_toward(goat.rear, 0.82 * float(absf(angle_difference(goat.yaw, goat.aim)) < 0.15 and clock < goat.until - 0.9), dt * 1.1)
	elif goat.mode == "edge":
		# A few careful steps to the lip.
		var place := places[goat.here]
		var lip := Vector3(goat.at.x, place.spot.y, place.spot.z + 0.16)
		if absf(angle_difference(goat.yaw, goat.aim)) < 0.2:
			goat.at = goat.at.move_toward(lip, dt * 0.16)
	var error := angle_difference(goat.yaw, goat.aim)
	goat.spin = move_toward(goat.spin, clampf(error * 3.0, -2.2, 2.2) if goat.down <= 0.0 else 0.0, dt * 9.0)
	goat.yaw = wrapf(goat.yaw + goat.spin * dt, -PI, PI)
	wish *= smoothstep(1.0, 0.3, absf(error))
	goat.speed = move_toward(goat.speed, wish, dt * (1.6 if goat.mode != "butt" else (15.0 if wish > 1.5 else 5.0)))
	goat.at += Vector3(cos(goat.yaw), 0.0, -sin(goat.yaw)) * goat.speed * dt
	goat.at.y = level(goat, goat.at)
	var stride := 1.02 * goat.size
	goat.n += dt * maxf(goat.speed / stride, 1.15 * smoothstep(0.1, 0.8, absf(goat.spin)))
	goat.gait += (smoothstep(0.03, 0.35, goat.speed) - goat.gait) * (1.0 - exp(-dt * 8.0))
	goat.browse = move_toward(goat.browse, float(goat.mode == "browse" and absf(error) < 0.4), dt * 1.9)
	goat.down = move_toward(goat.down, float(goat.mode == "rest"), dt * (0.45 if goat.mode == "rest" else 0.65))
	goat.doze = move_toward(goat.doze, float(goat.mode == "rest" and goat.down >= 1.0 and sin(clock * 0.11 + goat.size * 40.0) < 0.75), dt * 0.5)


## Held up: wait a little, then think of something else.
func balk(goat: Goat, dt: float) -> void:
	goat.stuck += dt
	if goat.stuck < 2.5:
		return
	goat.stuck = 0.0
	goat.gather = 0.0
	goat.mode = "look"
	goat.until = clock + rng.randf_range(0.5, 2.0)
	goat.way.clear()
	if not places[goat.here].shelf and goat.here != places.size() - 1:
		var near := nearest_place(goat)
		if near not in taken_by_others(goat):
			goat.here = near


func arrive(goat: Goat) -> void:
	goat.stuck = 0.0
	goat.here = goat.way.pop_front()
	if goat.way.is_empty():
		goat.mode = "look"
		goat.until = clock + rng.randf_range(0.8, 3.2)
	else:
		next_step(goat)


func fly(goat: Goat, dt: float) -> void:
	goat.leap = minf(1.0, goat.leap + dt / goat.flight)
	var u := goat.leap
	var aloft := u * goat.flight
	goat.at = goat.from.lerp(goat.to, u)
	goat.at.y = goat.from.y + WEIGHT * aloft * (goat.climb - 0.5 * aloft)
	# Out from the wall and in again, clear of the creepers.
	goat.at.z += goat.clear * pow(sin(PI * u), 2.0)
	if goat.leap >= 1.0:
		goat.leap = -1.0
		goat.landed = 1.0
		goat.at = goat.to
		for foot in goat.feet:
			foot.known = false
		arrive(goat)


## One round: walk up, back off, rear and drop. Both keep time with each other.
func spar(goat: Goat, dt: float) -> float:
	var foe := goat.foe
	var to_foe := foe.at - goat.at
	goat.aim = atan2(-to_foe.z, to_foe.x)
	var gap := Vector2(to_foe.x, to_foe.z).length()
	var head_room := 1.13 * (goat.size + foe.size)
	if gap < head_room and goat.bouts > 0 and goat.charge > 0.9:
		# Skull on skull. Neither gives way by passing through the other.
		var back := Vector3(to_foe.x, 0.0, to_foe.z).normalized() * (head_room - gap) * 0.5
		goat.at -= back
		goat.speed = minf(goat.speed, 0.0)
	if goat.bouts <= 0:
		goat.rear = move_toward(goat.rear, 0.0, dt * 2.0)
		if goat.rear <= 0.0:
			goat.mode = "look"
			goat.here = nearest_place(goat)
			goat.until = clock + rng.randf_range(2.0, 5.0)
			goat.foe = null
			# The young one walks away from it, nearly always. The old one stays and looks out over his mountain.
			if duel > 0.0:
				duel = 0.0
				next_quarrel = clock + rng.randf_range(130.0, 300.0)
				if rng.randf() < 0.85:
					herd[3].until = clock + 0.5
					herd[3].hunger = 0.0
					herd[0].until = clock + rng.randf_range(6.0, 11.0)
				else:
					herd[0].until = clock + 0.5
		return 0.0
	if goat.charge <= 0.0 and gap > head_room + 0.75:
		return 1.0
	if absf(angle_difference(goat.yaw, goat.aim)) > 0.25 or foe.mode != "butt" or absf(angle_difference(foe.yaw, foe.aim)) > 0.25 or foe.charge <= 0.0 and Vector2(to_foe.x, to_foe.z).length() > head_room + 0.8:
		return 0.0
	goat.charge += dt
	var beat := goat.charge
	if beat < 0.53:
		goat.rear = smoothstep(0.02, 0.52, beat)
	elif beat < 1.0:
		# Down and forward with the whole weight behind the horns.
		goat.rear = 1.0 - smoothstep(0.52, 0.80, beat)
		if gap > head_room and beat < 0.92:
			return 3.6
		knocks += 1
		clashes.append((goat.at + foe.at) * 0.5 + Vector3.UP * 0.75 * (goat.size + foe.size))
		for one: Goat in [goat, foe]:
			one.charge = 1.0
			one.speed = 0.0
			one.thrown = false
	elif beat < 1.10:
		# Horn against horn. For a moment nothing moves but the shock running down their necks.
		goat.speed = 0.0
		goat.rear = 0.0
	elif beat < 1.7:
		if not goat.thrown:
			# Then it throws both back on their hocks, the lighter one further.
			goat.thrown = true
			goat.landed = 1.0
			goat.speed = -3.5 * clampf((goat.size + foe.size) / (2.0 * goat.size), 0.8, 1.25)
		goat.rear = 0.40 * smoothstep(1.10, 1.22, beat) * (1.0 - smoothstep(1.28, 1.66, beat))
	elif beat > 2.7:
		goat.charge = 0.02
		goat.bouts -= 1
	elif gap < head_room + 0.9:
		return -0.55
	return 0.0


func nearest_place(goat: Goat) -> int:
	var best := goat.here
	var gap := INF
	for i in range(SHELVES.size(), places.size() - 1):
		var far := places[i].spot.distance_to(goat.at)
		if far < gap:
			gap = far
			best = i
	return best


## --- Drawing ---

func pose(goat: Goat, eagle: Vector3) -> void:
	var t := clock
	var passed := clampf(t - goat.posed, 0.0, 0.1)
	goat.posed = t
	var body := goat.body
	var down := smoothstep(0.0, 1.0, goat.down)
	var doze := smoothstep(0.0, 1.0, goat.doze)
	var kneel := smoothstep(0.0, 0.7, down)
	var crouch := smoothstep(0.25, 1.0, down)
	var beat := goat.n * TAU
	var flying := goat.leap >= 0.0
	var u := clampf(goat.leap, 0.0, 1.0)
	# The legs give over a tenth of a second when it lands and push it up again. At the take-off they
	# straighten just as fast. Nothing about a heavy animal happens from one picture to the next.
	var give := smoothstep(1.0, 0.72, goat.landed) * smoothstep(0.0, 0.66, goat.landed)
	var sink := 0.34 * (smoothstep(0.0, 0.8, goat.gather) + float(flying) * smoothstep(0.16, 0.0, u)) + 0.36 * give
	var ahead := Vector3(cos(goat.yaw), 0.0, -sin(goat.yaw))
	var pitch := 0.0
	var roll := 0.0
	if flying:
		# The back lies along the line it flies: nose up from the throw, level at the top, nose down.
		var onward := Vector2(goat.to.x - goat.from.x, goat.to.z - goat.from.z).length() / goat.flight
		var line := atan2(WEIGHT * (goat.climb - u * goat.flight), maxf(onward, 1.6))
		pitch = lerpf(0.26, clampf(0.74 * line, -0.62, 0.95), smoothstep(0.0, 0.14, u))
	else:
		var reach := 0.43 * goat.size
		var nose := level(goat, goat.at + ahead * reach)
		var rump := level(goat, goat.at - ahead * reach)
		var flank := Vector3(-ahead.z, 0.0, ahead.x) * 0.24 * goat.size
		pitch = clampf(atan2(nose - rump, 2.0 * reach), -0.37, 0.37)
		roll = clampf(atan2(level(goat, goat.at - flank) - level(goat, goat.at + flank), 0.48 * goat.size), -0.27, 0.27)
		# Haunches down before it jumps, chest down when it lands.
		pitch += 0.26 * smoothstep(0.2, 1.0, goat.gather) + 1.02 * goat.rear - (0.46 * goat.landed * goat.landed if goat.mode != "butt" else 0.0)
	body.position = goat.at + Vector3.UP * (0.026 * goat.gait * cos(beat * 2.0) - sink * goat.size - 0.47 * goat.size * 0.5 * (kneel + crouch) + 0.34 * goat.rear * goat.size)
	body.position -= ahead * (0.20 * goat.rear + 0.13 * smoothstep(0.0, 0.8, goat.gather)) * goat.size
	body.rotation = Vector3(roll + 0.05 * goat.gait * sin(beat), goat.yaw, pitch + 0.035 * goat.gait * cos(beat * 2.0 - 0.8) - 0.42 * (kneel - crouch))
	goat.coat.position.y = 0.012 * sin(t * 2.05 + goat.size * 9.0)
	for k in 4:
		place_hoof(goat, k, kneel if k < 2 else crouch, u, flying)
	# The head. It nods with the walk, drops to the grass, leads a leap and tucks for a blow.
	var watch := 0.42 * sin(t * 0.63 + goat.size * 20.0) + 0.2 * sin(t * 1.41)
	var lift := 0.05 * sin(t * 1.1 + goat.size)
	if goat.mode == "edge":
		watch = 0.75 * sin(t * 0.8 + goat.size * 11.0)
		lift = -0.42 + 0.12 * sin(t * 0.55)
	if eagle.is_finite() and goat.at.distance_to(eagle) < 13.0:
		var sight := body.to_local(eagle)
		watch = clampf(atan2(-sight.z, sight.x), -1.1, 1.1)
		lift = 0.42
	var nod := -1.70 + 0.07 * sin(t * 1.41) + 0.035 * sin(t * 17.0 + goat.size)
	var pitch_head := lerpf(lift - 0.06 * goat.gait * cos(beat * 2.0), nod, goat.browse)
	if flying:
		pitch_head = lerpf(-0.30, 0.38, u)
		watch = 0.0
	pitch_head = lerpf(pitch_head, -0.55 - 0.35 * goat.rear, smoothstep(0.0, 0.3, maxf(goat.rear, float(goat.mode == "butt" and goat.charge > 0.05))))
	var shake := 0.0
	if goat.mode == "butt" and goat.charge >= 1.0:
		# Chins up from the blow, then a shake to clear it.
		pitch_head += 1.25 * goat.landed + 0.10 * float(goat.charge < 1.10) * sin(t * 95.0)
		shake = 0.40 * sin(t * 26.0) * smoothstep(1.40, 1.55, goat.charge) * (1.0 - smoothstep(1.85, 2.2, goat.charge))
	pitch_head = lerpf(pitch_head, -1.02 + 0.02 * sin(t * 1.3), doze)
	goat.tilt = lerpf(goat.tilt, pitch_head, 1.0 - exp(-12.0 * passed))
	goat.gaze = lerpf(goat.gaze, watch * (1.0 - goat.browse) * float(goat.mode != "butt") if doze < 0.5 else (-1.02 if sin(goat.yaw) > -0.2 else 1.02), 1.0 - exp(-5.7 * passed))
	goat.head.rotation = Vector3(0.0, goat.gaze + shake, goat.tilt)
	goat.head.position = Vector3(0.43, 1.16, 0.0)


func place_hoof(goat: Goat, index: int, tuck: float, u: float, flying: bool) -> void:
	var leg := goat.legs[index]
	var foot := goat.feet[index]
	var body := goat.body
	var hip: Vector3 = leg.hip
	var front := index < 2
	var heel: Vector3
	var swing := 0.0
	var neutral := goat.at + Vector3(hip.x + 0.02, 0.0, hip.z).rotated(Vector3.UP, goat.yaw) * goat.size
	neutral.y = level(goat, neutral)
	if flying or goat.rear > 0.08 and front:
		# Legs folded under the leap, forelegs reaching for the landing.
		var fold := Vector3(hip.x + (0.30 if front else -0.34), 0.30, hip.z)
		var stretch := Vector3(hip.x + (0.42 if front else -0.50), 0.02, hip.z)
		var open := smoothstep(0.62, 1.0, u) if front else 1.0 - smoothstep(0.0, 0.30, u)
		heel = fold.lerp(stretch, open if flying else 0.0)
		if not flying:
			heel = Vector3(hip.x + 0.25, 0.42 + 0.06 * sin(clock * 9.0 + index), hip.z)
		foot.known = false
	else:
		var delay: float = [0.0, 0.5, 0.75, 0.25][index]
		var phase := fposmod(goat.n - delay, 1.0)
		if not foot.known:
			foot.known = true
			foot.swinging = false
			foot.planted = neutral
		if phase < 0.62:
			if foot.swinging:
				foot.swinging = false
				foot.planted = foot.to
		else:
			if not foot.swinging:
				foot.swinging = true
				foot.from = foot.planted
			swing = (phase - 0.62) / 0.38
			var ahead := Vector3(cos(goat.yaw), 0.0, -sin(goat.yaw))
			foot.to = neutral + ahead * 1.02 * goat.size * ((1.0 - swing) * 0.38 + 0.31) * smoothstep(0.02, 0.3, goat.speed)
			foot.to.y = level(goat, foot.to)
		var spot: Vector3 = foot.planted
		if foot.swinging:
			spot = (foot.from as Vector3).lerp(foot.to, smoothstep(0.0, 1.0, swing))
			spot.y += 0.10 * goat.size * sin(PI * swing) * smoothstep(0.0, 0.12, (foot.from as Vector3).distance_to(foot.to))
		elif spot.distance_to(neutral) > 0.42 * goat.size:
			foot.planted = neutral
			spot = neutral
		heel = body.to_local(to_global(spot + Vector3.UP * 0.095 * goat.size))
		heel = heel.lerp(Vector3(hip.x + 0.27, heel.y, hip.z * 1.5), tuck)
	var length := hip.distance_to(heel)
	if length > 0.858:
		heel = hip + (heel - hip) * 0.858 / length
		length = 0.858
	var axis := (heel - hip).normalized()
	var bend := Vector3.RIGHT * (-1.0 if front else 1.0)
	var knee := hip.lerp(heel, 0.51) + (bend - axis * bend.dot(axis)).normalized() * sqrt(maxf(0.003, 0.43 * 0.43 - length * length * 0.25))
	bone(leg.upper, hip, knee)
	bone(leg.lower, knee, heel)
	leg.hoof.position = heel
	leg.hoof.rotation.z = -0.31 * sin(TAU * swing)


func bone(segment: Node3D, root: Vector3, tip: Vector3) -> void:
	var axis := tip - root
	segment.position = root
	segment.basis = Basis(Quaternion(Vector3.DOWN, axis.normalized())).scaled_local(Vector3(1, axis.length() / 0.43, 1))
