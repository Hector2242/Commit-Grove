extends MultiMeshInstance3D
## Tapered shins, ankle joints and webbed feet for the otherwise folded
## sculpt. The four contact and flight poses share a single draw call.
const LimbShader := preload("res://world/wildlife/frog.gdshader")


func _init() -> void:
	var bone := CylinderMesh.new()
	bone.radial_segments = 6
	bone.rings = 0
	bone.top_radius = 0.62
	bone.bottom_radius = 1.0
	bone.height = 1.0
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = bone
	multimesh.instance_count = 14
	var material := ShaderMaterial.new()
	material.shader = LimbShader
	material.set_shader_parameter("limbs", true)
	material_override = material
	for index in 2:
		var joint := 8 + index * 3
		multimesh.set_instance_color(joint, Color(0, 1, 1))
		multimesh.set_instance_color(joint + 1, Color(0, 0, 1))
		multimesh.set_instance_color(joint + 2, Color(1, 0, 1))
	for i in 8:
		multimesh.set_instance_color(i, Color(1.0 if i % 4 == 3 else 0.0, 1.0 if i % 4 <= 1 else 0.0, 0.0))


func pose(kick: float, fold: float, facing: float, reach: float, squash: float) -> void:
	for index in 2:
		var side := 1.0 if index == 0 else -1.0
		var far := side * facing
		foreleg(index, side, reach, squash, kick)
		var tucked := Vector3(0.24 * side, 0.18, -0.18)
		var knee := tucked + Vector3(0.043 * side, -0.104, -0.095) * kick
		var heel := knee + Vector3(0.089 * side, 0.125 + 0.052 * far, -0.379 + 0.054 * far) * kick
		heel += Vector3(0.12 * side, 0.033, -0.245) * fold
		var ankle := heel + Vector3(0.03 * side, -0.163 + 0.015 * far, -0.254 - 0.040 * far) * kick
		ankle += Vector3(0.04 * side, -0.153, -0.045) * fold
		var toes := ankle + Vector3(0.03 * side, 0.015, -0.148) * kick
		toes += Vector3(-0.045 * side, -0.038, 0.044) * fold
		var hip := Vector3(0.168 * side, 0.295, -0.105)
		segment(index * 4, hip, knee, 0.144, 0.118)
		segment(index * 4 + 1, knee, heel, 0.132, 0.107)
		segment(index * 4 + 2, heel, ankle, 0.090, 0.072)
		segment(index * 4 + 3, ankle, toes, 0.10, 0.060)


# The wrist comes down before the chest settles. The outside elbow
# stays wide, leaving the forearm and the little hand separately visible.
func foreleg(index: int, side: float, reach: float, squash: float, kick: float) -> void:
	var i := 8 + index * 3
	var shoulder := Vector3(0.18 * side, 0.29 - 0.086 * squash, 0.14)
	var elbow := Vector3(0.365 * side, 0.21 - 0.103 * squash, 0.055 + 0.16 * reach)
	var wrist := Vector3(0.303 * side, 0.044 + 0.132 * kick, 0.285 + 0.32 * reach - 0.20 * kick)
	var toes := wrist + Vector3(0.065 * side, -0.025, 0.107)
	segment(i, shoulder, elbow, 0.092, 0.088)
	segment(i + 1, elbow, wrist, 0.074, 0.070)
	segment(i + 2, wrist, toes, 0.110, 0.054)


func segment(i: int, a: Vector3, b: Vector3, width: float, depth: float) -> void:
	if a.is_equal_approx(b):
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.001), a))
		return
	var axis := (b - a).normalized()
	var normal := Vector3.RIGHT.cross(axis).normalized()
	var basis := Basis(axis.cross(normal) * width, axis * (a.distance_to(b) + 0.063), normal * depth)
	multimesh.set_instance_transform(i, Transform3D(basis, (a + b) * 0.5))
