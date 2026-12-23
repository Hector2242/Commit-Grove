extends MeshInstance3D
## One opaque mesh per bank. Each leaf folds about its own attachment,
## each petal opens around the tip of its stem. No per-frame mesh rebuilds.
const Paint := preload("res://world/habitats/sprites.gd")
const Growth := preload("res://world/habitats/growth.gdshader")
const STEMS := [
	[Vector3i(-16, -3, 11), Vector3i(5, -3, 13), Vector3i(-5, -2, 17),
	 Vector3i(17, 0, 10), Vector3i(-11, 2, 11), Vector3i(9, 3, 12), Vector3i(0, 4, 11)],
	[Vector3i(-8, -3, 9), Vector3i(8, -2, 10), Vector3i(0, -1, 14),
	 Vector3i(-14, 0, 8), Vector3i(14, 2, 9), Vector3i(4, 4, 11), Vector3i(-5, 4, 10)],
	[Vector3i(-13, -3, 13), Vector3i(9, -3, 14), Vector3i(0, -1, 21),
	 Vector3i(17, 2, 12), Vector3i(-6, 3, 14), Vector3i(5, 5, 13)]
]
enum Part { STEM, LEAF, PETAL, HEART }
var zone: int
var paint := ShaderMaterial.new()
var perch := Vector3.ZERO
var roots := PackedVector3Array()
var tips := PackedVector3Array()
var builder := SurfaceTool.new()


func build(terrain: Node, bank: int, anchor: Vector3, border := false) -> void:
	zone = bank
	global_position = anchor
	paint.shader = Growth
	paint.set_shader_parameter("border",border)
	material_override = paint
	extra_cull_margin = 0.25
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	builder.set_custom_format(1, SurfaceTool.CUSTOM_RGBA_FLOAT)
	for i in STEMS[bank].size():
		var stem: Vector3i = STEMS[bank][i]
		var root := Vector3(stem.x * 0.044, 0.0, stem.y * 0.085)
		root.y = terrain.height_at(anchor.x + root.x, anchor.z + root.z) - anchor.y - 0.032
		roots.append(root)
		var phase := float((i + 5) % 7) / 6.0
		if border:
			phase = float(posmod(i-2,STEMS[bank].size())) / 6.0
		builder.set_custom(0, Color(root.x, root.y, root.z, phase))
		var tip := root + Vector3(stem.x * 0.007, stem.z * 0.064, sin(i * 3.5) * 0.065)
		tips.append(tip)
		if i == 2:
			perch = tip
		make_stem(root, tip, i)
		make_head(tip, i)
	mesh = builder.commit()
	builder.clear()


func palette(variant: int) -> void:
	var colors := PackedVector3Array()
	var ramp: String = Paint.GREENS + " " + Paint.FLOWERS[zone][variant]
	for hex in ramp.split(" "):
		var c := Color(hex)
		colors.append(Vector3(c.r, c.g, c.b))
	paint.set_shader_parameter("swatches", colors)


func pivot(point: Vector3, part: int) -> void:
	builder.set_custom(1, Color(point.x, point.y, point.z, part))


func face(a: Vector3, b: Vector3, c: Vector3, tone: int) -> void:
	builder.set_uv(Vector2(tone, 0))
	builder.add_vertex(a)
	builder.add_vertex(b)
	builder.add_vertex(c)


func ray(angle: float) -> Vector3:
	return Vector3(cos(angle), 0.0, sin(angle))


func make_stem(root: Vector3, tip: Vector3, index: int) -> void:
	pivot(root, Part.STEM)
	var middle := root.lerp(tip, 0.53) + ray(index * 2.3) * 0.055
	for segment in [[root, middle], [middle, tip]]:
		var a: Vector3 = segment[0]
		var b: Vector3 = segment[1]
		for edge in 5:
			var u := ray(edge * TAU / 5.0) * 0.018
			var v := ray((edge + 1) * TAU / 5.0) * 0.018
			var tone: int = [1, 2, 3, 1, 0][edge]
			face(a + u, b + u, a + v, tone)
			face(b + u, b + v, a + v, tone)
	for j in 9:
		var base := root if j < 6 else root.lerp(middle, (j - 5) * 0.33)
		pivot(base, Part.LEAF)
		var out := ray(index * 1.64 + j * 2.40)
		var reach := 0.19 + 0.10 * sin(0.97 * j + index)
		var rise := (0.36 if zone == 2 else 0.23) + 0.09 * cos(index + j * 1.3)
		if j >= 6:
			reach *= 0.69
			rise *= 0.62
		var end := base + out * reach + Vector3.UP * rise
		var rib := base.lerp(end, 0.54) + Vector3.UP * 0.058
		var width := 0.039 if zone == 2 else 0.071
		for side in [-1.0, 1.0]:
			var edge: Vector3 = rib + out.cross(Vector3.UP) * side * width - Vector3.UP * 0.034
			face(base, rib, edge, 1 if side < 0 else 5)
			face(edge, rib, end, 2 if side < 0 else (3 if j % 2 else 6))


func make_head(tip: Vector3, index: int) -> void:
	# White rays, a two-tiered clover, or three upright iris standards
	# alternating with three downward-curled falls.
	var count: int = [10, 12, 6][zone]
	var axis := Vector3(0.24 * sin(index * 4.4), 1.0, 0.32 + 0.2 * cos(index)).normalized()
	var tilt := Basis(Quaternion(Vector3.UP, axis))
	for j in count:
		var d := tilt * ray(TAU * j / count + index * 1.35)
		var side := d.cross(axis)
		var high := j % 2 == 0
		var length := 0.172 + 0.022 * sin(j * 35.1 + index)
		var lift := 0.042 if high else 0.004
		var width := 0.052
		if zone == 1:
			lift = 0.156 if high else 0.078
			length = 0.075 if high else 0.14
			width = 0.066
		elif zone == 2:
			lift = 0.246 if high else -0.038
			length = 0.086 if high else 0.191
			width = 0.071
		pivot(tip, Part.PETAL)
		var end := tip + d * length + axis * lift
		var ridge := tip.lerp(end, 0.56) + axis * (0.095 if zone == 2 and not high else 0.047)
		for direction in [-1.0, 1.0]:
			var edge: Vector3 = ridge + side * width * direction - axis * 0.024
			var lip: Vector3 = end + side * width * 0.48 * direction
			face(tip, edge, ridge, 9 if direction > 0 else 8)
			face(ridge, edge, lip, 10 if direction > 0 else 9)
			face(ridge, lip, end + axis * 0.012, 11 if high else 10)
		pivot(tip, Part.HEART)
		var apex := tip + axis * (0.13 if zone else 0.071)
		var start := tip + axis * 0.035
		face(start + d * 0.066, start + tilt * ray(TAU * (j + 1) / count + index * 1.35) * 0.066,
			apex, 12 if j % 3 == 0 else 13)
