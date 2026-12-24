extends MultiMeshInstance3D
## The white water that leaps back up under the falls.
const COUNT := 34
const FOOT := Vector3(-8.72, 0.02, -11.42)


func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var square := QuadMesh.new()
	square.size = Vector2.ONE * 2.0
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = square
	multimesh.instance_count = COUNT
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	for i in COUNT:
		var across := (i + dice.randf()) / COUNT * 2.0 - 1.0
		var size := dice.randf_range(0.17, 0.42) * (1.15 - 0.35 * absf(across))
		multimesh.set_instance_transform(i, Transform3D(Basis() * size, FOOT + Vector3(across * 1.12, 0.0, dice.randf_range(-0.10, 0.34))))
		multimesh.set_instance_color(i, Color.WHITE)
		multimesh.set_instance_custom_data(i, Color(dice.randf(), dice.randf_range(0.52, 0.86), across, dice.randf()))
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://world/water/boil.gdshader")
	material_override = paint
	custom_aabb = AABB(FOOT - Vector3(3.5, 1.0, 2.0), Vector3(7.0, 5.0, 5.0))
