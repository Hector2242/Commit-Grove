extends Node3D
## The trunk of a fir that died long before the first commit. The bear scratches its back on it and
## the owl looks out from its broken top. Everything grows around it, and moss and mushrooms on it.
const Forms := preload("res://world/nest/forms.gd")
const SPOT := Vector2(6.2, -12.1)
const HEIGHT := 4.35
const SIDES := 14
## Radius for the animals' map.
const GIRTH := 0.44

var top := Vector3.ZERO


## The middle of the trunk at a height, with the lean it grew into.
static func heart(y: float) -> Vector3:
	return Vector3(0.11 * sin(y * 0.8) + 0.035 * y, y, -0.05 * sin(y * 1.1))


static func girth(y: float, angle: float) -> float:
	var roots := 0.34 * exp(-y * 2.6) * (0.55 + 0.45 * cos(angle * 5.0 + 0.7))
	return lerpf(0.46, 0.27, y / HEIGHT) + roots + 0.030 * sin(angle * 3.0 + y * 1.7) + 0.016 * sin(angle * 7.0 - y * 0.9)


func stand(terrain: Node) -> void:
	position = Vector3(SPOT.x, terrain.height_at(SPOT.x, SPOT.y) - 0.12, SPOT.y)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[PackedVector3Array] = []
	for level in 14:
		var ring := PackedVector3Array()
		for k in SIDES:
			var angle := TAU * k / SIDES
			var y := HEIGHT * level / 13.0
			if level == 13:
				# The storm that took the crown tore one side out further than the other.
				y += 0.42 * cos(angle - 2.4) + 0.24 * sin(angle * 4.0 + 1.0) + 0.12 * sin(angle * 7.0)
			ring.append(heart(y) + Vector3(cos(angle), 0.0, sin(angle)) * girth(y, angle))
		rings.append(ring)
	for level in 13:
		for k in SIDES:
			var next := (k + 1) % SIDES
			face(tool, rings[level][k], rings[level + 1][k], rings[level + 1][next], rings[level][next])
	# The hollow inside the broken end.
	var pit := heart(HEIGHT - 0.55)
	for k in SIDES:
		var next := (k + 1) % SIDES
		face(tool, rings[13][next], rings[13][k], pit, pit)
	for limb: Array in [[2.55, 0.35, 0.50, 0.105], [3.05, 2.75, 0.85, 0.125], [3.55, -0.55, 0.36, 0.085], [2.05, 3.6, 0.22, 0.075]]:
		var out := Vector3(cos(limb[1]), 0.34, sin(limb[1])).normalized()
		var root := heart(limb[0]) + out * 0.20
		stub(tool, root, root + out * (0.12 + limb[2]), limb[3])
	tool.generate_normals()
	var wood := MeshInstance3D.new()
	wood.name = "Wood"
	wood.mesh = tool.commit()
	var bark: ShaderMaterial = preload("res://world/plants/materials/oak_wood.tres").duplicate()
	bark.set_shader_parameter("furrow", Vector3(0.285, 0.215, 0.175))
	bark.set_shader_parameter("ridge", Vector3(0.640, 0.545, 0.440))
	bark.set_shader_parameter("sway", 0.0)
	bark.set_shader_parameter("mossy", 1.35)
	wood.material_override = bark
	add_child(wood)
	var shelves := Forms.new()
	for shelf: Array in [[0.95, 1.25, 0.21], [1.22, 1.05, 0.17], [1.42, 1.38, 0.12], [2.55, 1.9, 0.15], [2.74, 1.72, 0.10]]:
		var out := Vector3(cos(shelf[1]), 0.0, sin(shelf[1]))
		var at := heart(shelf[0]) + out * (girth(shelf[0], shelf[1]) - 0.02)
		shelves.oval(at, Vector3(shelf[2], 0.055, shelf[2] * 0.85), Color("d08a4a"), 9)
		shelves.oval(at - Vector3(0.0, 0.035, 0.0) + out * 0.02, Vector3(shelf[2] * 0.93, 0.040, shelf[2] * 0.80), Color("f0dcb4"), 9)
	shelves.finish(self, "Shelves")
	top = position + heart(HEIGHT) + Vector3(-0.18, 0.40, 0.16)


func stub(tool: SurfaceTool, a: Vector3, b: Vector3, r: float) -> void:
	var axis := (b - a).normalized()
	var v := axis.cross(Vector3.UP).normalized()
	var u := axis.cross(v)
	for k in 6:
		var one := cos(TAU * k / 6.0) * v + sin(TAU * k / 6.0) * u
		var two := cos(TAU * (k + 1) / 6.0) * v + sin(TAU * (k + 1) / 6.0) * u
		var ragged := 0.10 * sin(k * 2.6)
		var ragged_too := 0.10 * sin(((k + 1) % 6) * 2.6)
		face(tool, a + one * r * 1.35, b + one * r * 0.62 + axis * ragged, b + two * r * 0.62 + axis * ragged_too, a + two * r * 1.35)
		face(tool, b + two * r * 0.62 + axis * ragged_too, b + one * r * 0.62 + axis * ragged, b - axis * 0.05, b - axis * 0.05)


func face(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for p: Vector3 in [a, c, b]:
		tool.set_color(Color.WHITE)
		tool.add_vertex(p)
	if c != d:
		for p: Vector3 in [a, d, c]:
			tool.set_color(Color.WHITE)
			tool.add_vertex(p)
