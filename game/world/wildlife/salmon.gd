extends Node3D
## The bear tracks live fish from the bank. Its paw can miss as fish turn or dive.
const Shoal := preload("res://world/wildlife/shoal.gd")
const Swimmer := preload("res://world/wildlife/swimmer.gd")
const WINDUP := 1.24
const PAD_REACH := 2.14
var swimmer: Swimmer
var waves := Node2D.new()
var shoal: Shoal
var run: Node3D
var pass_by := Shoal.Encounter.new()
var now := 0.0
var steer := 0.0
var plunge := 0.0
var focus := 0.0
var chew := 0.0
var lift := 0.0
var splash := 0.0
var mouth := Vector3.ZERO
var last_seen := Vector3.INF
var velocity := Vector3.ZERO
var resolved := false
var next_search := 0.0
var watch_origin := Vector3.ZERO
var grip_point := Vector3.ZERO


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	swimmer = Swimmer.new()
	add_child(swimmer)
	add_child(waves)
	waves.draw.connect(draw_water)
	visibility_changed.connect(func(): waves.visible = is_visible_in_tree())
	get_viewport().size_changed.connect(waves.queue_redraw)


func sample(t: float, leg, body: Node3D) -> void:
	if t < now or (not shoal.enabled and not resolved):
		pass_by = Shoal.Encounter.new()
		next_search = t
	var dt := t - now
	now = t
	var age := t - pass_by.strike
	var ready: float = leg.finish() - leg.pause
	var trail = body.get("trail")
	var hungry: bool = trail == null or trail.needs == null or trail.needs.meals < 2
	var can_watch: bool = run != null and shoal.enabled and leg.fishing and hungry and t >= ready and t < leg.finish() - WINDUP - 3.0
	var origin := Vector3(body.global_position.x, 0.0, body.global_position.z)
	watch_origin = origin
	if pass_by.selected < 0 or age > 3.12:
		if can_watch and t >= next_search:
			next_search = t + 0.14
			var facing := body.global_basis.z
			var target: int = run.prey_at(origin, PAD_REACH + 0.56, atan2(facing.x, facing.z))
			if target >= 0:
				pass_by = Shoal.Encounter.new()
				pass_by.selected = target
				pass_by.strike = t + WINDUP
				pass_by.target = run.prey_position(target)
				last_seen = pass_by.target
				velocity = Vector3.ZERO
				resolved = false
				age = -WINDUP
	elif age < -0.21:
		var live: Vector3 = run.prey_position(pass_by.selected)
		if live != Vector3.INF and dt > 0.0:
			velocity = velocity.lerp((live - last_seen).limit_length(dt * 2.5) / dt, 0.25)
			last_seen = live
			var anticipation := clampf(0.29 + age * 0.32, 0.0, 0.23)
			var expected := live + velocity * anticipation
			pass_by.target = origin + (expected - origin).limit_length(PAD_REACH)
			pass_by.target.y = maxf(0.035, pass_by.target.y)
	focus = smoothstep(-WINDUP, -0.53, age) * (1.0 - smoothstep(1.84, 3.12, age))
	var local := body.to_local(pass_by.target)
	steer = 0.68 * tanh(atan2(local.x, local.z) * 2.03)
	plunge = smoothstep(-0.32, 0.0, age) * (1.0 - smoothstep(0.14, 0.76, age))
	lift = smoothstep(0.11, 0.78, age) * (1.0 - smoothstep(2.56, 3.08, age))
	chew = 0.0
	if pass_by.hooked and age > 1.29 and age < 2.92:
		chew = (0.5 - 0.5 * cos(12.4 * (age - 1.29))) * (1.0 - smoothstep(2.36, 2.92, age))
	splash = smoothstep(-0.025, 0.072, age) * (1.0 - smoothstep(0.10, 0.69, age))


func present() -> void:
	waves.queue_redraw()
	var age := now - pass_by.strike
	if run and age >= 0.0 and pass_by.selected >= 0 and not resolved:
		resolved = true
		var live: Vector3 = run.prey_position(pass_by.selected)
		if live != Vector3.INF and live.y > -0.19 and watch_origin.distance_to(live) <= PAD_REACH:
			pass_by.hooked = run.take_prey(pass_by.selected, mouth, 0.37)
			if pass_by.hooked:
				grip_point = live
		run.startle(pass_by.target)
		next_search = now + 4.0
	swimmer.visible = pass_by.hooked and age >= 0.0 and age < 2.49
	if swimmer.visible:
		var grip := grip_point.lerp(mouth, smoothstep(0.0, 0.14, age))
		swimmer.swim(grip, velocity, age, 1.0 - smoothstep(1.44, 2.48, age), true, chew)


func draw_water() -> void:
	var camera := get_viewport().get_camera_3d()
	var age := now - pass_by.strike
	if not camera:
		return
	var grid := preload("res://world/pixel_view.gd").detail_scale(camera)
	waves.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * grid)
	if run and shoal.enabled:
		for actor in run.fish:
			var fish := actor as Swimmer
			var point := fish.position
			if fish.visible and fish.wake_strength > 0.0 and Vector2(point.x, point.z).distance_squared_to(run.center) < 6.5:
				var mark := camera.unproject_position(Vector3(point.x, 0.06, point.z)) / grid
				wake(mark, 6.0, fish.wake_strength * 0.76)
	if not resolved or age < 0.0 or age >= 1.17:
		return
	var origin := camera.unproject_position(Vector3(pass_by.target.x, 0.055, pass_by.target.z)) / grid
	for i in 11:
		if i in [4, 5, 6]:
			continue
		var u := (age - 0.04) / (0.38 + 0.053 * (i % 7))
		if u >= 0.0 and u <= 1.0:
			var p := origin + Vector2((i - 5) * (2.0 + 1.54 * u), -4.0 * u * (1.0 - u) * (4 + i * 3 % 7))
			waves.draw_rect(Rect2(p.round(), Vector2(1, 1 + i % 2)), Color("dbfff1"))
	wake(origin, 9.0 + 11.0 * age, (1.0 - age / 1.17) * 0.76)


func wake(point: Vector2, width: float, alpha: float) -> void:
	var color := Color(0.75, 1.0, 0.94, alpha)
	for side: float in [-1.0, 1.0]:
		for i in 4:
			var offset := Vector2(side * width * (0.56 + i * 0.15), 1.0 + i * 0.41 + 0.7 * sin(now * 7.0))
			waves.draw_rect(Rect2((point + offset).round(), Vector2(2, 1)), color)
