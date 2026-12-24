extends MultiMeshInstance3D
## Drops thrown up by a splash. Each one flies its own arc and is gone when it falls back in.
const COUNT := 620
## Where the falls come down, and how far to either side.
const PLUNGE := Vector3(-8.6, 0.10, -11.35)
const ROUND := 32.0
const LONGEST := 1.6

var paint := ShaderMaterial.new()
var clock := 0.0
var next := 0
var born := PackedFloat64Array()
var oldest := 0
var alive := 0
var dice := RandomNumberGenerator.new()
var pouring := 0.0


func _ready() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	paint.shader = preload("res://world/water/spray.gdshader")
	var square := QuadMesh.new()
	square.size = Vector2.ONE
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = square
	multimesh.instance_count = COUNT
	born.resize(COUNT)
	for i in COUNT:
		multimesh.set_instance_transform(i, Transform3D(Basis(), Vector3(0.0, -50.0, 0.0)))
	material_override = paint
	custom_aabb = AABB(Vector3(-30.0, -1.0, -20.0), Vector3(50.0, 12.0, 40.0))


func advance(seconds: float) -> void:
	if seconds < clock or seconds > clock + LONGEST:
		while alive > 0:
			retire()
	clock = seconds
	paint.set_shader_parameter("clock", fposmod(clock, ROUND))
	while alive > 0 and clock - born[oldest] > LONGEST:
		retire()
	# The falls never stop throwing water about.
	if clock >= pouring or pouring > clock + 1.0:
		pouring = clock + dice.randf_range(0.05, 0.12)
		var across := dice.randf_range(-1.0, 1.0)
		throw(PLUNGE + Vector3(across * 1.05, 0.0, dice.randf_range(-0.15, 0.40)), dice.randf_range(0.45, 1.15) * (1.15 - 0.5 * absf(across)), 7)


func retire() -> void:
	multimesh.set_instance_transform(oldest, Transform3D(Basis(), Vector3(0.0, -50.0, 0.0)))
	oldest = (oldest + 1) % COUNT
	alive -= 1


## A splash at `at`. A force of 1 throws drops about knee high to a deer.
func burst(at: Vector3, force: float) -> void:
	if force >= 0.4:
		throw(at, force, roundi(6.0 + 12.0 * force + 40.0 * maxf(0.0, force - 1.0)))
	elif force >= 0.3:
		# Two small hands.
		throw(at, force, 4, 0.36)


func throw(at: Vector3, force: float, many: int, bulk := 1.0) -> void:
	for i in many:
		var out := Vector2.from_angle(dice.randf() * TAU) * dice.randf_range(0.10, 0.62) * force
		# Most of it stays low and a few drops go high.
		var up := (1.0 + 1.9 * dice.randf() * dice.randf() + 0.6 * dice.randf()) * sqrt(force) * (1.0 + 0.16 * maxf(0.0, force - 1.0))
		var size := dice.randf_range(0.7, 1.0 + 0.5 * maxf(0.0, force - 0.8))
		# Something heavy tears whole lumps of water loose. They hang together on a shorter arc.
		if force > 1.3 and dice.randf() < 0.42:
			size *= dice.randf_range(1.6, 2.9)
			out *= 0.62
			up *= dice.randf_range(0.55, 0.95)
		multimesh.set_instance_transform(next, Transform3D(Basis() * (size * bulk), at + Vector3(out.x, 0.0, out.y) * (0.18 if bulk == 1.0 else 0.5)))
		multimesh.set_instance_custom_data(next, Color(fposmod(clock, ROUND), out.x, up, out.y))
		born[next] = clock
		next = (next + 1) % COUNT
		if alive == COUNT:
			oldest = next
		else:
			alive += 1
