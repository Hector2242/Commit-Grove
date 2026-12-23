extends Node3D
## The profile's earned days are the only source of wildlife unlocks.
const Pond := preload("res://world/wildlife/pond.gd")
const Walker := preload("res://world/wildlife/walker.gd")
const Night := preload("res://world/wildlife/nocturnal.gd")
const Needs := preload("res://world/wildlife/needs.gd")
const FROGS := 70
const BEAR := 160
const DEER := 200
const MILESTONES := {FROGS: "Frogs", BEAR: "Bear", DEER: "Deer",
	Night.OWL: "Owl", Night.SHORE: "Bats and raccoon", Night.WOLF: "Wolf"}
const FPS := 30.0

var unlocked: Array[int] = []
var last_sample := -1.0
var reduced := false
var clock := 0.0
var session_seed := RandomNumberGenerator.new().randi()
var world: Node3D
var far_frog: Pond
var near_frog: Pond
var ecology: Node3D
var night: Night
var last_light_sample := -1.0
var bear: Walker
var buck: Walker
var doe: Walker
var arrived := {}
var frozen_at := 0.0
var rustle := Vector2.ZERO
var rustle_time := -10.0
var instincts := {}
var mind_time := -1.


func _ready() -> void:
	world = get_parent()
	world.light_changed.connect(refresh_light)
	set_process(false)


func refresh_light(_daylight: float) -> void:
	if reduced or world.paused:
		if night and visible:
			sync_visitors(clock)
		if ecology and ecology.visible:
			ecology.sample(world.time)
			if ecology.day >= 300:
				ecology.encounter.sample(self,clock,ecology.day,world.weather.rain,world.weather.storm)


func sync_visitors(seconds: float) -> void:
	night.sample(maxf(0.0, seconds - arrived.get(Night.OWL, seconds)))
	# Leave an overlap around both twilights, when the herd can hear
	# the wolf. Older groves keep their original residents all day.
	var daylight: float = world.lighting.phase.x
	if night.visible:
		# Put each route on hold while its owner is away. Planning hours
		# of invisible footfalls at the first frame of dawn stalls the desktop.
		var elapsed := maxf(0.0, seconds - last_light_sample) if last_light_sample >= 0.0 else 0.0
		if not bear.visible:
			arrived[BEAR] += elapsed
		if not buck.visible:
			arrived[DEER] += elapsed
		bear.emerge(smoothstep(0.55, 0.77, daylight) * (1.-smoothstep(0.56,0.98,world.weather.storm)))
		buck.emerge(smoothstep(0.24, 0.42, daylight))
		doe.emerge(buck.visibility_amount)
	else:
		bear.emerge(1.-smoothstep(0.56,0.98,world.weather.storm) if BEAR in unlocked else 0.0)
		buck.emerge(1.0 if DEER in unlocked else 0.0)
		doe.emerge(buck.visibility_amount)
	last_light_sample = seconds


func present(earned: int, quiet: bool) -> void:
	# A newly earned animal starts now. Skip the hours the wallpaper
	# spent on another profile or with reduced motion enabled.
	var now: float = world.time
	if reduced:
		for day in arrived:
			arrived[day] += now - frozen_at
	frozen_at = now
	last_light_sample = -1.0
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
	if earned >= Night.OWL and not night:
		night = Night.new()
		add_child(night)
	if night:
		night.present(world, earned, session_seed)
	if earned >= 60 and not ecology:
		ecology = preload("res://world/ecology/ecosystem.gd").new()
		world.add_child(ecology)
	if ecology:
		ecology.configure(self,earned,quiet)
	if bear:
		bear.visible = BEAR in unlocked
		if not bear.visible and instincts.has(bear):
			bear.trail.needs = null
			bear.trail.reset()
			instincts.erase(bear)
	if buck:
		buck.visible = DEER in unlocked
		doe.visible = buck.visible
		if not buck.visible and instincts.has(buck):
			for deer in [buck,doe]:
				deer.trail.needs = null
				deer.trail.reset()
			instincts.erase(buck)
			instincts.erase(doe)
	mind_time = -1.
	if not visible:
		return
	# Build each group once. Switching profiles cannot duplicate residents.
	if not far_frog:
		far_frog = Pond.new()
		near_frog = Pond.new()
		add_child(far_frog)
		add_child(near_frog)
		far_frog.setup(Vector2(-10.02, -2.20), Vector2(1.63, -0.47), 0.335, 8.3, session_seed)
		near_frog.setup(Vector2(-5.40, -1.16), Vector2(1.58, -0.26), 0.38, 9.7, session_seed)
	if night:
		night.ponds = [near_frog,far_frog]
	if BEAR in unlocked and not bear:
		bear = Walker.new()
		add_child(bear)
		bear.setup(world.terrain, "Bear", 0.211, null, session_seed)
		bear.school.run = ecology.salmon
	if DEER in unlocked and not buck:
		buck = Walker.new()
		doe = Walker.new()
		add_child(buck)
		add_child(doe)
		doe.setup(world.terrain, "Doe", 0.423, null, session_seed)
		buck.setup(world.terrain, "Buck", 0.486, doe.trail, session_seed)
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


func consider(actor: Walker, friend: Walker, t: float) -> void:
	if not actor or not actor.visible:
		return
	var fishing := actor==bear
	if not instincts.has(actor):
		var kind := "Bear" if fishing else ("Doe" if actor==doe else "Buck")
		var animal := Needs.new(kind,session_seed)
		animal.home = Vector2(7.72,-11.37) if fishing else (Vector2(8.5,4.05) if actor==doe else Vector2(6.1,3.63))
		animal.water = Vector2(1.31,-11.54) if fishing else (Vector2(-5.98,5.45) if actor==doe else Vector2(0.97,5.35))
		instincts[actor] = animal
	var mind: Needs = instincts[actor]
	actor.trail.needs = mind
	var age := maxf(0.,t-arrived[BEAR if fishing else DEER])
	var leg = actor.trail.outing(age)
	var moving: bool = age<leg.finish()-leg.pause
	var spot: Vector2 = Vector2(actor.position.x,actor.position.z) if age>0. else leg.origin
	if fishing and ecology.salmon.density>0:
		mind.water = ecology.salmon.fishing_spot()
	var gap := Vector2.INF
	if friend and friend.visible:
		gap = Vector2(friend.position.x,friend.position.z) if age>0. else friend.trail.outings[0].origin
	var threat: float = world.weather.storm
	if not fishing and night and night.hunting and night.wolf and night.wolf.visible:
		threat = maxf(threat,1.-smoothstep(3.8,9.2,actor.position.distance_to(night.wolf.position)))
	mind.sleeping = leg.sleep and not moving
	var eating: bool = not fishing and not moving and not leg.alert and not leg.drinking
	mind.review(t,spot,moving,eating,threat,world.lighting.phase.x,world.weather.rain,world.weather.snow,gap,ecology.salmon.interest if fishing else 0.)
	if fishing:
		if leg==actor.trail.outings[-1] and not actor.trail.candidate and not leg.sleep and mind.meals>=2 and leg.goal.distance_to(mind.home)<1.15:
			leg.sleep = true
			leg.pause = 22.
		if mind.sleeping and leg==actor.trail.outings[-1] and not actor.trail.candidate:
			var elapsed: float = age-leg.start-leg.turn-leg.travel
			var sky = world.lighting
			if threat>0.5 or sky.hour>=16.5:
				leg.pause = minf(leg.pause,elapsed+1.8)
			elif sky.mode in ["local","fast"] and sky.hour>=11.:
				# Keep a rolling reservation until evening. Fixed lighting
				# presets instead give a normal short nap.
				leg.pause = maxf(leg.pause,(elapsed+9.)/0.75)


func sample(seconds: float, refresh := false) -> void:
	if not refresh and seconds == last_sample:
		return
	# A lighting probe only needs the current visibility. Never advance
	# feeding, contacts or navigation while warming a shader.
	if refresh:
		if night:
			sync_visitors(clock)
		return
	last_sample = seconds
	clock = seconds
	if night:
		sync_visitors(seconds)
	for pond in [near_frog, far_frog]:
		var spot: Vector3 = pond.position
		var hop := maxf(0.0, clock - arrived[FROGS])
		pond.pose(hop + (5.2 if pond == far_frog else 0.0), interest(Vector2(spot.x, spot.z)))
	if BEAR in unlocked and not night:
		bear.emerge(1.-smoothstep(0.56,0.98,world.weather.storm))
	if not reduced and not world.paused and (mind_time<0. or seconds<mind_time or seconds-mind_time>=0.19):
		mind_time = seconds
		if BEAR in unlocked:
			consider(bear,null,seconds)
		if DEER in unlocked and ecology.encounter.fleeing.is_empty() and not ecology.encounter.hidden:
			consider(doe,buck,seconds)
			consider(buck,doe,seconds)
	if BEAR in unlocked and bear.visible:
		var t := maxf(0.0, clock - arrived[BEAR])
		if not reduced and not world.paused:
			bear.trail.prepare(t)
		var splash := near_frog.frog.global_position
		var p := bear.trail.route(t)
		var listen := interest(Vector2(p.x, p.y))
		var noise := near_frog.splash * glance(p, Vector2(splash.x, splash.z), 16.0)
		var look := lerpf(noise * 0.65, glance(p, rustle, 7.0), listen)
		var bank: Vector2 = ecology.salmon.center
		var lure: float = ecology.salmon.interest * (1.0 - smoothstep(4.0, 12.0, Vector2(p.x, p.y).distance_to(bank)))
		if bear.trail.shoal.enabled and lure > 0.0:
			look = lerpf(look, glance(p, bank, 15.0), lure)
			listen = maxf(listen, lure * 0.52)
		bear.pose(t, look, listen)
		var attempt = bear.school.pass_by
		if not reduced and instincts.has(bear) and attempt.hooked and t>=attempt.strike+0.18 and t<attempt.strike+2.6:
			instincts[bear].catch_fish(attempt.strike)
	var interrupted: bool = ecology.encounter.sample(self,seconds,ecology.day,world.weather.rain,world.weather.storm)
	if DEER in unlocked and buck.visible and not interrupted:
		var t := maxf(0.0, clock - arrived[DEER])
		if not reduced and not world.paused:
			doe.trail.prepare(t)
		var a := doe.trail.route(t)
		var b := buck.trail.route(t)
		observe(doe, t, a, b)
		observe(buck, t, b, a)
	if ecology:
		ecology.sample(seconds)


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
		var follow := deer.trail.outings[-1]
		if absf(toward) > 2.32 and follow.start > cue.x and absf(follow.arc) > 2.0:
			var through := angle_difference(follow.facing, pose.z)
			toward = signf(follow.arc) * maxf(0.0, absf(follow.arc) - absf(through)) * 1.18
		var notice := cue.y * (1.0 - smoothstep(6.6, 10.5, delta.length()))
		var ear_lead := 1.0 - (1.0 - notice) * (1.0 - notice)
		watch = lerpf(watch, clampf(toward, -2.10, 2.10), ear_lead)
		# A familiar, quiet stop draws an ear toward the other deer.
		# Reserve a full head lift for a departure or nearby disturbance.
		if is_equal_approx(cue.x, other.trail.outing(cue.x).start):
			listen = maxf(listen, notice)
	# At the water's edge a strike interrupts feeding. The more distant
	# deer only swivels an ear, while the closer deer raises its head.
	if bear and bear.visible:
		var delay: float = clock - arrived[BEAR] - bear.school.pass_by.strike
		var lag := 0.0 if deer == buck else 0.47
		var startled := smoothstep(0.12, 0.52, delay-lag) * (1.0 - smoothstep(1.37, 2.32, delay-lag))
		var fish: Vector3 = bear.school.pass_by.target
		var shore := Vector2(fish.x, fish.z)
		var sound := startled * (1.0 - smoothstep(15.0, 22.5, spot.distance_to(shore)))
		watch = lerpf(watch, glance(pose, shore, 25.0), sound)
		listen = maxf(listen, sound * (0.98 if deer == buck else 0.54))
	if night and night.hunting:
		var wolf := night.wolf.position
		var predator := Vector2(wolf.x, wolf.z)
		var awareness := (1.0 - smoothstep(15.0, 24.0, spot.distance_to(predator))) * night.wolf_strength
		watch = lerpf(watch, glance(pose, predator, 26.0), awareness)
		listen = maxf(listen, awareness)
	deer.pose(time, lerpf(watch, glance(pose, rustle, 7.0), click), maxf(maxf(listen, close), click))


# Return the time and strength of the companion's latest footfall cue.
# A departure gets a longer look than the last step into a grazing stop.
func herd_cue(trail, time: float) -> Vector2:
	var delay := 0.48 if trail.kind == "Buck" else 0.55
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
	var look := smoothstep(0.0, 0.84 if leaving else 0.67, age) * (1.0 - smoothstep((0.65 if leaving else 0.53) * duration, duration, age))
	return Vector2(event, look * (0.94 if leaving else 0.42))


## Notice movement in front or to the side. Fade attention near the blind
## spot so the head never whips across when a companion passes behind.
func glance(observer: Vector3, target: Vector2, reach: float) -> float:
	var toward := target - Vector2(observer.x, observer.y)
	var angle := angle_difference(observer.z, atan2(toward.x, toward.y))
	var notice := 1.0 - smoothstep(reach * 0.5, reach, toward.length())
	return clampf(angle, -0.68, 0.68) * smoothstep(0.0, 1.1, toward.length()) * notice * (1.0 - smoothstep(1.65, 2.68, absf(angle)))
