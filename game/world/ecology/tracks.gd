extends MultiMeshInstance3D
## Footprints in the snow, each where a hoof or a paw came down. They stay for a minute or two, so
## that one can read from them who went where, and fill up again.
const COUNT := 560
const LASTS := 110.0
const ROUND := 1024.0

var paint := ShaderMaterial.new()
var next := 0
var oldest := 0
var alive := 0
var born := PackedFloat64Array()


func setup(terrain: Node) -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	paint.shader = preload("res://world/ecology/tracks.gdshader")
	paint.set_shader_parameter("heights", terrain.height_texture)
	paint.set_shader_parameter("area", terrain.area_vector())
	paint.set_shader_parameter("round_time", ROUND)
	paint.set_shader_parameter("lasts", LASTS)
	var patch := PlaneMesh.new()
	patch.size = Vector2.ONE
	patch.subdivide_depth = 1
	patch.subdivide_width = 1
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = patch
	multimesh.instance_count = COUNT
	born.resize(COUNT)
	material_override = paint
	custom_aabb = AABB(Vector3(-40.0, -1.0, -60.0), Vector3(80.0, 20.0, 80.0))
	clear()


func clear() -> void:
	for i in COUNT:
		multimesh.set_instance_transform(i, Transform3D(Basis(), Vector3(0.0, -50.0, 0.0)))
		multimesh.set_instance_custom_data(i, Color(0.0, 0.0, 0.0, 0.0))
	next = 0
	oldest = 0
	alive = 0


## A print at `at`, `size` wide and long, pointing along `heading`.
func press(at: Vector3, heading: float, size: Vector2, now: float) -> void:
	multimesh.set_instance_transform(next, Transform3D(Basis(Vector3.UP, heading).scaled_local(Vector3(size.x, 1.0, size.y)), at))
	multimesh.set_instance_custom_data(next, Color(fposmod(now, ROUND), 1.0, 0.0, 0.0))
	born[next] = now
	next = (next + 1) % COUNT
	if alive == COUNT:
		oldest = next
	else:
		alive += 1


func show_at(now: float, cover: float) -> void:
	# The clock in the shader starts over, so a print that has filled up has to go before it could
	# come back.
	while alive > 0 and now - born[oldest] > LASTS:
		multimesh.set_instance_custom_data(oldest, Color(0.0, 0.0, 0.0, 0.0))
		oldest = (oldest + 1) % COUNT
		alive -= 1
	visible = cover > 0.2
	paint.set_shader_parameter("clock", fposmod(now, ROUND))
	paint.set_shader_parameter("cover", cover)
