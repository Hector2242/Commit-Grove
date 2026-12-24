extends MultiMeshInstance3D
## The fireflies of the whole meadow. lanterns.gd keeps the few that light the grass and that the
## bat hunts. These fill the dark between them, one draw call, moved by the graphics card.
const COUNT := 130
const World := preload("res://world/world.gd")
var paint := ShaderMaterial.new()


func setup(terrain: Node) -> void:
	name = "Swarm"
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	paint.shader = preload("res://world/sky/swarm.gdshader")
	paint.render_priority = 4
	material_override = paint
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = QuadMesh.new()
	multimesh.instance_count = COUNT
	var rng := RandomNumberGenerator.new()
	rng.seed = 902
	var placed := 0
	while placed < COUNT:
		var spot := Vector2(rng.randf_range(-17.0, 21.0), rng.randf_range(-17.0, 11.5))
		var ground: float = terrain.height_at(spot.x, spot.y)
		# They keep to the grass, the edge of the firs and the banks, and leave the cliff alone.
		if ground < 0.12 or ground > 4.6 or terrain.steepness_at(spot.x, spot.y) > 0.4:
			continue
		multimesh.set_instance_transform(placed, Transform3D(Basis.IDENTITY, Vector3(spot.x, ground + rng.randf_range(0.45, 1.9), spot.y)))
		multimesh.set_instance_custom_data(placed, Color(rng.randf(), rng.randf(), 0.0, 0.0))
		placed += 1
	custom_aabb = AABB(Vector3(-30.0, -2.0, -30.0), Vector3(60.0, 14.0, 50.0))


## `darkness` is 1 at night. They stay down in the wet, in the cold and in a gale.
func show_swarm(darkness: float, days: int, foul: float) -> void:
	var strength := smoothstep(0.45, 0.95, darkness) * (1.0 - smoothstep(0.05, 0.45, foul))
	visible = strength > 0.01 and days >= 6
	if visible:
		multimesh.visible_instance_count = roundi(COUNT * smoothstep(0.0, 140.0, days))
		paint.set_shader_parameter("strength", strength)
