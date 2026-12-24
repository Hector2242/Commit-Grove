extends RefCounted
## Small faceted meshes with per-face color. All measurements are in grove units.
const Paint := preload("res://world/nest/paint.gdshader")
var tool := SurfaceTool.new()


func _init() -> void:
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)


func finish(parent: Node3D, title: String, at := Vector3.ZERO) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = title
	var mat := ShaderMaterial.new()
	mat.shader = Paint
	tool.set_material(mat)
	part.mesh = tool.commit()
	parent.add_child(part)
	part.position = at
	return part


## A little light of its own in the dark for everything painted under this node.
static func glow(body: Node, amount: float) -> void:
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			var paint := part.mesh.surface_get_material(i) as ShaderMaterial
			if paint and paint.shader == Paint:
				paint.set_shader_parameter("night_lift", amount)


func triangle(a: Vector3, b: Vector3, c: Vector3, paint: Color) -> void:
	var normal := (b - a).cross(c - a)
	if normal.length_squared() < 0.00000000001:
		return
	tool.set_normal(normal.normalized())
	tool.set_color(paint)
	tool.add_vertex(a)
	tool.add_vertex(b)
	tool.add_vertex(c)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, paint: Color) -> void:
	triangle(a, b, c, paint)
	triangle(a, c, d, paint)


# Tapered sections for bark, twigs, legs and pin feathers.
func rod(a: Vector3, b: Vector3, r: float, tip: float, paint: Color, sides := 5) -> void:
	var axis := (b - a).normalized()
	var v := axis.cross(Vector3.UP if absf(axis.y) < 0.96 else Vector3.FORWARD).normalized()
	var u := axis.cross(v)
	var prev := v
	for i in range(1, sides + 1):
		var angle := i * TAU / sides
		var next := cos(angle) * v + sin(angle) * u
		quad(a + r * prev, a + r * next, b + tip * next, b + tip * prev, paint)
		prev = next


# Rings along the bill axis. The four profile values are x, height, vertical and lateral radii.
func loft(profile: Array, plumage: Array, sides := 12, z := 0.0) -> void:
	for ring in range(1, profile.size()):
		var a: Vector4 = profile[ring - 1]
		var b: Vector4 = profile[ring]
		var colors: Array = plumage[mini(ring - 1, plumage.size() - 1)]
		for k in sides:
			var angle := TAU * k / sides
			var next := TAU * (k + 1) / sides
			var band := mini(k, sides - 1 - k) * colors.size() / ((sides + 1) / 2)
			quad(vertex(a, angle, z), vertex(a, next, z), vertex(b, next, z), vertex(b, angle, z), colors[band])


func vertex(p: Vector4, angle: float, z: float) -> Vector3:
	return Vector3(p.x, p.y + p.z * cos(angle), z + p.w * sin(angle))


func oval(at: Vector3, radius: Vector3, paint: Color, sides := 8) -> void:
	var profile := []
	for i in 7:
		var angle := PI * i / 6.0
		profile.append(Vector4(at.x - radius.x * cos(angle), at.y, radius.y * sin(angle), radius.z * sin(angle)))
	loft(profile, [[paint]], sides, at.z)


# An asymmetric vane with a light edge and a darker leading half.
func feather(a: Vector3, b: Vector3, width: Vector3, paint: Color, edge: Color) -> void:
	var center := a.lerp(b, 0.40)
	var end := a.lerp(b, 0.88)
	quad(a, center + width, end + width * 0.48, b, paint)
	quad(a, b, end - width * 0.62, center - width, edge)
