extends CPUParticles3D
## Cherry petals. Every few seconds a handful let go of real blossom positions, drift downwind and
## shrink away before they reach the ground. Petals are small pink cards, so they never read as seeds,
## which are brown with a white tuft.
const World := preload("res://world/world.gd")
const SURFACE := preload("res://world/shaders/surface.gdshader")
const BLOSSOM := 7

var rng := RandomNumberGenerator.new()
var wait := 1.5


## `blossoms` is the crown mesh; petals start from its corners.
func setup(blossoms: Mesh) -> void:
	var corners := blossoms.get_faces()
	var points := PackedVector3Array()
	for i in range(0, corners.size(), 9):
		points.append(corners[i])
	emission_shape = EMISSION_SHAPE_POINTS
	emission_points = points
	amount = 5
	lifetime = 5.0
	one_shot = true
	explosiveness = 0.75
	randomness = 0.5
	local_coords = false
	var wind := Vector3(World.WIND_DIRECTION.x, 0.0, World.WIND_DIRECTION.y)
	direction = wind + Vector3.UP * 0.3
	spread = 40.0
	initial_velocity_min = 0.1
	initial_velocity_max = 0.3
	gravity = wind * 0.35 + Vector3.DOWN * 0.32
	scale_amount_curve = Curve.new()
	scale_amount_curve.add_point(Vector2(0.0, 1.0))
	scale_amount_curve.add_point(Vector2(0.75, 1.0))
	scale_amount_curve.add_point(Vector2(1.0, 0.0))
	var card := QuadMesh.new()
	card.size = Vector2(0.16, 0.16)
	var pink := ShaderMaterial.new()
	pink.shader = SURFACE
	pink.set_shader_parameter("ramp", BLOSSOM)
	pink.set_shader_parameter("shade", 4)
	card.material = pink
	mesh = card
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emitting = false


func _ready() -> void:
	rng.randomize()
	var world := get_tree().get_first_node_in_group("world")
	set_process(world == null or not world.paused)


## Stops new bursts while the world clock is paused, so captures stay repeatable.
func set_paused(value: bool) -> void:
	set_process(not value)


func _process(delta: float) -> void:
	wait -= delta
	if wait <= 0.0:
		restart()
		wait = rng.randf_range(6.0, 12.0)
