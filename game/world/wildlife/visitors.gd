extends Node3D
## The profile's earned days are the only source of wildlife unlocks.
const Pond := preload("res://world/wildlife/pond.gd")
const Walker := preload("res://world/wildlife/walker.gd")
const FROGS := 70
const BEAR := 160
const DEER := 200
const MILESTONES := {FROGS: "Frogs", BEAR: "Bear", DEER: "Deer"}
const FPS := 30.0

var unlocked: Array[int] = []
var last_sample := -1.0
var reduced := false
var clock := 0.0
var session_seed := RandomNumberGenerator.new().randi()
var world: Node3D
var far_frog: Pond
var near_frog: Pond
var bear: Walker
var buck: Walker
var doe: Walker
var arrived := {}
var frozen_at := 0.0
var rustle := Vector2.ZERO
var rustle_time := -10.0


func _ready() -> void:
	world = get_parent()
	set_process(false)


func present(earned: int, quiet: bool) -> void:
	# A newly earned animal starts now. Skip the hours the wallpaper
	# spent on another profile or with reduced motion enabled.
	var now: float = world.time
	if reduced:
		for day in arrived:
			arrived[day] += now - frozen_at
	frozen_at = now
	unlocked.clear()
	for milestone in MILESTONES:
		if earned >= milestone:
			unlocked.append(milestone)
			if not arrived.has(milestone):
				arrived[milestone] = now
		else:
			arrived.erase(milestone)
	visible = FROGS in unlocked
	# Subpixel coverage keeps fine tines and moving toes from blinking out.
	get_viewport().msaa_3d = Viewport.MSAA_2X if visible else Viewport.MSAA_DISABLED
	reduced = quiet
	rustle_time = -10.0
	set_process(visible and not reduced)
	if not visible:
		return
	# Build each group once. Switching profiles cannot duplicate residents.
	if not far_frog:
		far_frog = Pond.new()
		near_frog = Pond.new()
		add_child(far_frog)
		add_child(near_frog)
		far_frog.setup(Vector2(-10.02, -2.20), Vector2(1.63, -0.47), 0.93, 8.3, session_seed)
		near_frog.setup(Vector2(-5.40, -1.16), Vector2(1.58, -0.26), 1.03, 9.7, session_seed)
	if BEAR in unlocked and not bear:
		bear = Walker.new()
		add_child(bear)
		bear.setup(world.terrain, "Bear", 0.211, null, session_seed)
	if DEER in unlocked and not buck:
		buck = Walker.new()
		doe = Walker.new()
		add_child(buck)
		add_child(doe)
		doe.setup(world.terrain, "Doe", 0.423, null, session_seed)
		buck.setup(world.terrain, "Buck", 0.486, doe.trail, session_seed)
	if bear:
		bear.visible = BEAR in unlocked
	if buck:
		buck.visible = DEER in unlocked
		doe.visible = buck.visible
	last_sample = -1.0
	sample(now)


func _process(_delta: float) -> void:
	sample(world.time)


# The SubViewport supplies local pixel coordinates after desktop scaling.
# A click is a sound to investigate. Animals keep choosing their own paths.
func _unhandled_input(event: InputEvent) -> void:
	if reduced or not visible or world.paused or clock - rustle_time < 2.8:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var camera := get_viewport().get_camera_3d()
		var ray := camera.project_ray_normal(event.position)
		var point = Plane(Vector3.UP, 0.65).intersects_ray(camera.global_position, ray)
		if point != null:
			rustle = Vector2(point.x, point.z)
			rustle_time = clock


func interest(p: Vector2) -> float:
	var age := clock - rustle_time
	var response := smoothstep(0.04, 0.62, age) * (1.0 - smoothstep(1.52, 2.76, age))
	return response * (1.0 - smoothstep(2.0, 6.0, p.distance_to(rustle)))


func sample(seconds: float) -> void:
	if seconds == last_sample:
		return
	last_sample = seconds
	clock = seconds
	for pond in [near_frog, far_frog]:
		var spot: Vector3 = pond.position
		var hop := maxf(0.0, clock - arrived[FROGS])
		pond.pose(hop + (5.2 if pond == far_frog else 0.0), interest(Vector2(spot.x, spot.z)))
	if BEAR in unlocked:
		var t := maxf(0.0, clock - arrived[BEAR])
		var splash := near_frog.frog.global_position
		var p := bear.trail.route(t)
		var listen := interest(Vector2(p.x, p.y))
		var noise := near_frog.splash * glance(p, Vector2(splash.x, splash.z), 16.0)
		bear.pose(t, lerpf(noise * 0.65, glance(p, rustle, 7.0), listen), listen)
	if DEER in unlocked:
		var t := maxf(0.0, clock - arrived[DEER])
		var a := doe.trail.route(t)
		var b := buck.trail.route(t)
		observe(doe, t, a, b)
		observe(buck, t, b, a)


func observe(deer: Walker, time: float, pose: Vector3, companion: Vector3) -> void:
	var spot := Vector2(pose.x, pose.y)
	var target := Vector2(companion.x, companion.y)
	var watch := glance(pose, target, 7.5)
	var click := interest(spot)
	var listen := 0.0
	var close := 1.0 - smoothstep(2.8, 4.6, spot.distance_to(target))
	# One deer can interrupt the other mid-bite. Take the bearing when
	# the sound starts so an animal crossing behind cannot flip the ears.
	var other := buck if deer == doe else doe
	var cue := herd_cue(other.trail, time)
	if cue.y > 0.0:
		var previous := deer.trail.route(cue.x)
		var friend := other.trail.route(cue.x)
		var delta := Vector2(friend.x - previous.x, friend.y - previous.y)
		var toward := angle_difference(previous.z, atan2(delta.x, delta.y))
		# On a near reversal, look over the shoulder that will turn first.
		var follow := deer.trail.outing(cue.x + 2.4)
		if absf(toward) > 2.32 and follow.start > cue.x and absf(follow.arc) > 2.0:
			var through := angle_difference(follow.facing, pose.z)
			toward = signf(follow.arc) * maxf(0.0, absf(follow.arc) - absf(through)) * 1.18
		var notice := cue.y * (1.0 - smoothstep(6.6, 10.5, delta.length()))
		watch = lerpf(watch, clampf(toward, -2.10, 2.10), notice)
		listen = maxf(listen, notice)
	# At the water's edge a strike interrupts feeding. The more distant
	# deer only swivels an ear, while the closer deer raises its head.
	if bear and bear.visible:
		var delay: float = clock - arrived[BEAR] - bear.school.pass_by.strike
		var startled := smoothstep(0.16, 0.66, delay) * (1.0 - smoothstep(0.89, 1.68, delay))
		var fish: Vector3 = bear.school.pass_by.target
		var shore := Vector2(fish.x, fish.z)
		var sound := startled * (1.0 - smoothstep(12.0, 19.0, spot.distance_to(shore)))
		watch = lerpf(watch, glance(pose, shore, 25.0), sound)
		listen = maxf(listen, sound * 0.36)
	deer.pose(time, lerpf(watch, glance(pose, rustle, 7.0), click), maxf(maxf(listen, close), click))


# Return the time and strength of the companion's latest footfall cue.
# A departure gets a longer look than the last step into a grazing stop.
func herd_cue(trail, time: float) -> Vector2:
	var delay := 0.29 if trail.kind == "Buck" else 0.46
	var leg = trail.outing(time - delay)
	if leg.travel == 0.0:
		return Vector2.ZERO
	var stop: float = leg.start + leg.turn + leg.travel
	var leaving := time < stop + delay
	if leaving and leg.start == 0.0:
		return Vector2.ZERO
	var event: float = leg.start if leaving else stop
	var age := time - delay - event
	var duration: float = minf(5.35, stop - leg.start) if leaving else minf(1.96, leg.pause)
	var look := smoothstep(0.0, 0.67, age) * (1.0 - smoothstep((0.65 if leaving else 0.53) * duration, duration, age))
	return Vector2(event, look * (0.94 if leaving else 0.42))


## Notice movement in front or to the side. Fade attention near the blind
## spot so the head never whips across when a companion passes behind.
func glance(observer: Vector3, target: Vector2, reach: float) -> float:
	var toward := target - Vector2(observer.x, observer.y)
	var angle := angle_difference(observer.z, atan2(toward.x, toward.y))
	var notice := 1.0 - smoothstep(reach * 0.5, reach, toward.length())
	return clampf(angle, -0.68, 0.68) * smoothstep(0.0, 1.1, toward.length()) * notice * (1.0 - smoothstep(1.65, 2.68, absf(angle)))
