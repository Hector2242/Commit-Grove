extends Node
## Every ring on the pond. Whatever touches the water drops one here: a paddling foot, a rising
## fish, a muzzle, a raindrop. The rings spread and cross each other in a small picture of the
## water's height, and lake.gdshader bends its light and reflections with it. A swimmer drops a
## ring every few centimeters, and together those draw its wake, the way they do in a real pond.

## The water this picture covers, as world x and z.
const AREA := Rect2(-14.0, -15.0, 24.0, 21.0)
const METER := 30.0
const COUNT := 900
const ROUND := 32.0
const LONGEST := 7.0

var picture := SubViewport.new()
var rings := MultiMesh.new()
var paint := ShaderMaterial.new()
var clock := 0.0
var next := 0
var oldest := 0
var alive := 0
var born := PackedFloat64Array()
## Where each swimmer dropped its last ring.
var paths := {}
var dice := RandomNumberGenerator.new()
var shower := 0.0
var sweep := 0.0


func _ready() -> void:
	picture.size = Vector2i(AREA.size * METER)
	picture.transparent_bg = true
	picture.disable_3d = true
	picture.gui_disable_input = true
	picture.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(picture)
	var square := QuadMesh.new()
	square.size = Vector2.ONE * 2.0
	rings.transform_format = MultiMesh.TRANSFORM_2D
	rings.use_colors = true
	rings.use_custom_data = true
	rings.mesh = square
	rings.instance_count = COUNT
	born.resize(COUNT)
	born.fill(-100.0)
	for i in COUNT:
		rings.set_instance_transform_2d(i, Transform2D(0.0, Vector2.ZERO))
		rings.set_instance_custom_data(i, Color(0.0, 0.0, 0.01, 0.0))
	paint.shader = preload("res://world/water/ripples.gdshader")
	paint.set_shader_parameter("meter", METER)
	var field := MultiMeshInstance2D.new()
	field.multimesh = rings
	field.material = paint
	picture.add_child(field)
	RenderingServer.canvas_item_set_custom_rect(field.get_canvas_item(), true, Rect2(Vector2.ZERO, AREA.size * METER))


## The rings of the last few seconds belong to another day or another profile.
func clear() -> void:
	for i in COUNT:
		rings.set_instance_custom_data(i, Color(0.0, 0.0, 0.01, 0.0))
	alive = 0
	oldest = next
	paths.clear()
	sweep = 0.0


func advance(seconds: float) -> void:
	var step := seconds - clock
	clock = seconds
	if step < 0.0 or step > LONGEST:
		clear()
	paint.set_shader_parameter("clock", fposmod(clock, ROUND))
	if clock >= sweep:
		# Forget swimmers that have not touched the water for a while.
		sweep = clock + 8.0
		for who in paths.keys():
			if clock - float(paths[who][1]) > 8.0:
				paths.erase(who)
	# The clock in the shader starts over, so an old ring has to go before it could come back.
	while alive > 0 and clock - born[oldest] > LONGEST:
		rings.set_instance_custom_data(oldest, Color(0.0, 0.0, 0.01, 0.0))
		oldest = (oldest + 1) % COUNT
		alive -= 1


## One ring. `height` is 1 for a strong splash, `wave` the length of its waves in meters. With
## `whole` below 1 only the parts that make the arms of a wake along `course` are left of it.
func ring(at: Vector2, height := 0.4, wave := 0.34, speed := 0.45, life := 2.0, radius := 0.03, course := 0.0, whole := 1.0) -> void:
	if not AREA.has_point(at):
		return
	rings.set_instance_transform_2d(next, Transform2D(0.0, (at - AREA.position) * METER))
	rings.set_instance_color(next, Color(wave, radius, course, whole))
	rings.set_instance_custom_data(next, Color(fposmod(clock, ROUND), speed, minf(life, LONGEST), height))
	born[next] = clock
	next = (next + 1) % COUNT
	if alive == COUNT:
		oldest = next
	else:
		alive += 1


## Something fell in, or jumped out: a few rings chase each other outward.
func splash(at: Vector2, force := 1.0) -> void:
	var small := minf(force, 1.1)
	ring(at, 0.76 * small, 0.62, 0.85, 2.1)
	ring(at + Vector2(dice.randf_range(-0.09, 0.09), dice.randf_range(-0.09, 0.09)) * force, 0.52 * small, 0.40, 0.58, 1.9)
	ring(at, 0.42 * small, 0.26, 0.34, 1.6)
	# Something heavy churns the place up. Its waves come from all over and get in each other's way.
	for i in roundi(9.0 * maxf(0.0, force - 1.1)):
		var off := Vector2.from_angle(dice.randf() * TAU) * dice.randf_range(0.15, 0.62) * force * 0.55
		ring(at + off, dice.randf_range(0.35, 0.75), dice.randf_range(0.28, 0.60), dice.randf_range(0.40, 0.75), dice.randf_range(1.4, 2.8))


## A swimmer's wake. Call it every frame with where the animal is now.
func swim(who: Variant, at: Vector2, height := 0.2, wave := 0.44, spacing := 0.27) -> void:
	if not paths.has(who):
		paths[who] = [at, clock, at, clock, 0.0]
		return
	var last: Array = paths[who]
	var from: Vector2 = last[0]
	var gap := from.distance_to(at)
	if gap > 1.2:
		paths[who] = [at, clock, at, clock, 0.0]
		return
	# Someone in a hurry outruns its own rings. Then they have to lie close together, or they show as
	# a chain. Close together they add up to the two long arms of a wake.
	if clock > last[3]:
		last[4] = lerpf(last[4], (last[2] as Vector2).distance_to(at) / (clock - float(last[3])), minf(1.0, 6.0 * (clock - float(last[3]))))
		last[2] = at
		last[3] = clock
	var hurry := smoothstep(0.65, 1.5, float(last[4]))
	spacing = lerpf(spacing, 0.070, hurry)
	# No loop where it takes off, and arms that come and go the way broken water does.
	height *= lerpf(1.0, 0.24, hurry) * (1.0 - 0.75 * smoothstep(0.02, 0.35, hurry) * smoothstep(1.0, 0.6, hurry))
	height *= lerpf(1.0, 0.35 + 1.1 * smoothstep(-0.2, 0.7, sin(clock * 7.3) + 0.5 * sin(clock * 12.1 + 1.0)), hurry)
	wave *= lerpf(1.0, 0.80, hurry)
	# They only cancel out between the arms if they are all alike.
	var loose := 1.0 - 0.94 * hurry
	var course := (at - from).angle()
	while gap >= spacing:
		from = from.move_toward(at, spacing)
		gap -= spacing
		ring(from + Vector2(dice.randf_range(-0.05, 0.05), dice.randf_range(-0.05, 0.05)) * loose, height * (1.0 + dice.randf_range(-0.3, 0.15) * loose),
			wave * (1.0 + dice.randf_range(-0.2, 0.2) * loose), 0.40 + dice.randf_range(-0.06, 0.06) * loose + 0.10 * hurry, 2.2, 0.03, course, 1.0 - hurry)
		last[1] = clock
	last[0] = from
	# A floating animal still rocks the water a little. That ring starts at its sides and is a thin one.
	if clock - float(last[1]) > 0.95:
		ring(at + Vector2(dice.randf_range(-0.06, 0.06), dice.randf_range(-0.06, 0.06)), height * 0.55, wave * 0.60, 0.36, 2.4, 0.20)
		last[1] = clock + dice.randf_range(0.0, 0.5)


## Raindrops land wherever they like. Nothing here repeats.
func rain(amount: float, dt: float) -> void:
	shower += amount * dt * 210.0
	while shower >= 1.0:
		shower -= 1.0
		var at := AREA.position + Vector2(dice.randf(), dice.randf()) * AREA.size
		ring(at, dice.randf_range(0.30, 0.78), dice.randf_range(0.18, 0.28), dice.randf_range(0.30, 0.50), dice.randf_range(0.7, 1.3))


func area_vector() -> Vector4:
	return Vector4(AREA.position.x, AREA.position.y, AREA.size.x, AREA.size.y)
