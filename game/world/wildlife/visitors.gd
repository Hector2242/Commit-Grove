extends Node3D
## The profile's earned days are the only source of wildlife unlocks. This holds the bodies on
## screen. valley.gd holds their minds, and every animal on foot shares it, so they all know of
## each other and share the whole valley.
const Pond := preload("res://world/wildlife/pond.gd")
const Walker := preload("res://world/wildlife/walker.gd")
const Night := preload("res://world/wildlife/nocturnal.gd")
const Valley := preload("res://world/wildlife/valley.gd")
const Mirror := preload("res://world/water/mirror.gd")
const FROGS := 70
const BEAR := 160
const DEER := 200
const ELK := 300
const YOUNG := 320
const MILESTONES := {FROGS: "Frogs", BEAR: "Bear", DEER: "Deer",
	Night.OWL: "Owl", Night.SHORE: "Bats and raccoon", Night.WOLF: "Wolf"}
## Who lives here from which day, how big, whom they keep to, and how far they stray: a
## comfortable distance and the most they put up with.
const CAST := {
	"Bear": [BEAR, 0.211, "", Vector2.ZERO],
	"Doe": [DEER, 0.423, "", Vector2.ZERO],
	"Buck": [DEER, 0.486, "Doe", Vector2(4.6, 10.5)],
	"Elk": [ELK, 0.585, "", Vector2.ZERO],
	"Fawn": [YOUNG, 0.272, "Doe", Vector2(2.3, 6.0)],
	"Calf": [YOUNG, 0.325, "Elk", Vector2(2.7, 6.5)],
}
## A newcomer walks in from the woods.
const TREELINE := [Vector2(17.0, -19.5), Vector2(17.6, -14.0), Vector2(2.0, -23.5), Vector2(12.5, -23.8)]

var unlocked: Array[int] = []
var last_sample := -1.0
var looked := -INF
var reduced := false
var clock := 0.0
## Every launch is another day in the valley. The tests ask for the same day each time.
static var fixed_seed := -1
var session_seed: int = fixed_seed if fixed_seed >= 0 else RandomNumberGenerator.new().randi()
var world: Node3D
var far_frog: Pond
var near_frog: Pond
var ecology: Node3D
var night: Night
var valley: Valley
## Bodies and minds by kind.
var bodies := {}
var minds := {}
var bear: Walker
var buck: Walker
var doe: Walker
var elk: Walker
var fawn: Walker
var calf: Walker
var arrived := {}
var frozen_at := 0.0
var rustle := Vector2.ZERO
var rustle_time := -10.0
var last_strike := -INF
## When each of the raccoon's hands last came down.
var dabs := {}
var still_beds := {}
var opened := false


func _ready() -> void:
	world = get_parent()
	world.light_changed.connect(refresh_light)
	set_process(false)


func refresh_light(_daylight: float) -> void:
	if reduced or world.paused:
		if reduced and visible:
			settle_still()
		if night and visible:
			sync_visitors(clock)
		if ecology and ecology.visible:
			ecology.sample(world.time)


func sync_visitors(seconds: float) -> void:
	night.sample(maxf(0.0, seconds - arrived.get(Night.OWL, seconds)))


## Every animal keeps its own hours. The clock only says when it turns in.
func asleep(kind: String) -> bool:
	valley.hour = world.lighting.hour
	return valley.asleep(kind)


## Reduced motion shows still pictures. Set each animal where the hour would
## find it, without playing the walk in between.
func settle_still() -> void:
	valley.observe(world.time)
	for kind: String in bodies:
		var down := asleep(kind)
		if still_beds.get(kind) != down:
			still_beds[kind] = down
			valley.settle(minds[kind])
			bodies[kind].pose()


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
	var calmer := quiet and not reduced
	reduced = quiet
	rustle_time = -10.0
	set_process(visible and not reduced)
	if not valley:
		valley = Valley.new(world, session_seed)
	valley.survey()
	valley.observe(now)
	if earned >= Night.OWL and not night:
		night = Night.new()
		add_child(night)
	if night:
		night.valley = valley
		night.present(world, earned, session_seed)
	if earned >= 60 and not ecology:
		ecology = preload("res://world/ecology/ecosystem.gd").new()
		world.add_child(ecology)
	if ecology:
		valley.run = ecology.salmon
		ecology.configure(self,earned,quiet)
	gather(earned, calmer)
	if visible and not far_frog:
		# Build each group once. Switching profiles cannot duplicate residents.
		far_frog = Pond.new()
		near_frog = Pond.new()
		add_child(far_frog)
		add_child(near_frog)
		far_frog.setup(Vector2(-10.02, -2.20), Vector2(1.63, -0.47), 0.335, 8.3, session_seed)
		near_frog.setup(Vector2(-5.40, -1.16), Vector2(1.58, -0.26), 0.38, 9.7, session_seed)
	if not visible:
		return
	if night:
		night.ponds = [near_frog,far_frog]
	clock = now
	if reduced:
		still_beds.clear()
		settle_still()
	last_sample = -1.0
	sample(now)
	opened = true


## Brings in whoever has been earned and sends off whoever has not.
func gather(earned: int, resettle: bool) -> void:
	for kind: String in CAST:
		var entry: Array = CAST[kind]
		if earned < int(entry[0]):
			if bodies.has(kind):
				valley.remove(minds[kind])
				bodies[kind].queue_free()
				bodies.erase(kind)
				minds.erase(kind)
			continue
		if bodies.has(kind):
			if resettle:
				valley.settle(minds[kind])
			continue
		var mind = valley.add(kind, entry[1], minds.get(entry[2]), entry[3])
		var body := Walker.new()
		add_child(body)
		body.setup(world.terrain, mind.life, session_seed)
		if kind in ["Fawn", "Calf"] or kind == "Elk":
			for mat in body.layers:
				if mat.shader == Walker.Coat:
					mat.set_shader_parameter("elk" if kind == "Elk" else "calf", true)
		minds[kind] = mind
		bodies[kind] = body
		if kind == "Bear":
			body.school.run = ecology.salmon
		valley.settle(mind)
		if opened and not reduced and not valley.asleep(kind):
			walk_in(mind)
	bear = bodies.get("Bear")
	doe = bodies.get("Doe")
	buck = bodies.get("Buck")
	elk = bodies.get("Elk")
	fawn = bodies.get("Fawn")
	calf = bodies.get("Calf")


## It was earned a moment ago. It comes out from between the firs instead of appearing.
func walk_in(mind) -> void:
	var from: Vector2 = mind.leader.life.at + Vector2(1.2, -1.2) if mind.leader else TREELINE[mind.dice.randi() % TREELINE.size()]
	if mind.leader and not valley.land.fits(from, 0.4):
		from = valley.land.somewhere(mind.leader.life.at, 2.5, 0.5, mind.dice)
	if not from.is_finite():
		return
	var c: Vector2i = valley.land.nearest(from, valley.land.maps[mind.life.build.width])
	mind.life.place(valley.land.center(c.x, c.y), 0.0)
	mind.finish()
	if not mind.leader:
		mind.start("travel")


func _process(_delta: float) -> void:
	sample(world.time)


# The SubViewport supplies local pixel coordinates after desktop scaling.
# A click is a sound to investigate. Animals keep choosing their own paths.
func _unhandled_input(event: InputEvent) -> void:
	if reduced or not visible or world.paused or absf(clock - rustle_time) < 1.2:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var camera := get_viewport().get_camera_3d()
		var ray := camera.project_ray_normal(event.position)
		var point := touched_ground(camera.global_position, ray)
		if point.is_finite():
			rustle = Vector2(point.x, point.z)
			rustle_time = clock
			valley.make_noise(rustle, 9.0, true)
			if world.terrain.height_at(rustle.x, rustle.y) < -0.05:
				world.ripples.splash(rustle, 0.7)
				world.spray.burst(Vector3(rustle.x, 0.0, rustle.y), 0.5)


## Where a line of sight meets the hills, the meadow or the water.
func touched_ground(from: Vector3, way: Vector3) -> Vector3:
	var near := 0.0
	for step in 160:
		var far := near + 0.4
		var p := from + way * far
		if p.y < maxf(0.0, world.terrain.height_at(p.x, p.z)):
			for halving in 6:
				var middle := (near + far) * 0.5
				p = from + way * middle
				if p.y < maxf(0.0, world.terrain.height_at(p.x, p.z)):
					far = middle
				else:
					near = middle
			return from + way * far
		near = far
	return Vector3.INF


func interest(p: Vector2) -> float:
	var age := clock - rustle_time
	var response := smoothstep(0.04, 0.62, age) * (1.0 - smoothstep(1.52, 2.76, age))
	return response * (1.0 - smoothstep(2.0, 6.0, p.distance_to(rustle)))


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
	var moving: bool = not reduced and not world.paused
	if moving:
		valley.advance(seconds)
	if night:
		sync_visitors(seconds)
	if near_frog:
		for pond in [near_frog, far_frog]:
			var spot: Vector3 = pond.position
			var hop := maxf(0.0, clock - arrived[FROGS])
			pond.pose(hop + (5.2 if pond == far_frog else 0.0), interest(Vector2(spot.x, spot.z)))
			if pond.touched and moving:
				var pad: Vector3 = pond.pads[pond.hop_to].global_position
				world.ripples.splash(Vector2(pad.x, pad.z), 0.42)
				valley.make_noise(Vector2(pad.x, pad.z), 5.0)
	if bear:
		hunt_salmon()
	for kind: String in bodies:
		var body: Walker = bodies[kind]
		body.shake = shake_off(minds[kind].life.rank * 0.9)
		body.pose(0.9 * world.weather.thunder * (1.0 - minds[kind].life.bed))
	if ecology:
		ecology.sample(seconds)
		if moving:
			wet_feet()
	part_the_grass()
	if absf(clock - looked) > 0.3:
		looked = clock
		find_reflections()


## The pond draws the valley a second time, upside down. Whoever it cannot show is left out of that.
func find_reflections() -> void:
	for kind: String in bodies:
		Mirror.include(bodies[kind], 3.6 if kind == "Elk" else 2.6)
	if night:
		for prowler: Node3D in [night.wolf, night.raccoon]:
			if prowler:
				Mirror.include(prowler, 1.4)
	for goat in world.crag.herd:
		Mirror.include(goat.body, 1.2)


## The bear strikes from the bank whenever a fish strays under its nose.
func hunt_salmon() -> void:
	var mind = minds["Bear"]
	bear.school.fishing = mind.action == "fish" and mind.stage == 2 and mind.meals < 2 and absf(mind.life.yaw) < 0.95 and mind.life.speed < 0.1
	var attempt = bear.school.pass_by
	if attempt.hooked and attempt.strike != last_strike and clock >= attempt.strike:
		last_strike = attempt.strike
		mind.meals += 1
		mind.hunger = maxf(0.0, mind.hunger - 0.4)
		mind.until = maxf(mind.until, valley.time + 9.0)


## Legs in the shallows and lips at the edge leave rings too.
func wet_feet() -> void:
	for kind: String in bodies:
		var body: Walker = bodies[kind]
		var life = minds[kind].life
		if life.drinking and life.head_down() > 0.8 and not body.fur:
			var sip := body.muzzle()
			if world.terrain.height_at(sip.x, sip.z) < 0.07:
				ecology.shore.near_water.append({who=kind, at=Vector3(sip.x, 0.03, sip.z), push=0.24})
		if life.build.wades:
			for foot in 4:
				var mark: Vector3 = body.foot_positions[foot]
				if mark.y < 0.0 and world.terrain.height_at(mark.x, mark.z) < -0.02:
					ecology.shore.near_water.append({who="%s %d" % [kind, foot], at=mark, push=0.26})
	var washer = night.minds.get("Raccoon") if night else null
	if washer and valley.about(washer.life) and washer.life.drinking and washer.life.speed < 0.1:
		for side: float in [-0.09, 0.09]:
			var hand: Vector2 = washer.life.at + washer.life.forward() * 0.34 + washer.life.forward().orthogonal() * (side + 0.03 * sin(valley.time * 13.0))
			if world.terrain.height_at(hand.x, hand.y) < 0.0:
				ecology.shore.near_water.append({who="hand %.2f" % side, at=Vector3(hand.x, 0.02, hand.y), push=0.2})
				# Drops fly where a hand comes down. From across the pond that is what one sees of it.
				var beat := int(valley.time * 1.3 + (0.5 if side > 0.0 else 0.0))
				if beat != int(dabs.get(side, -1)) and ecology.salmon:
					dabs[side] = beat
					ecology.salmon.splashes.append(Vector4(hand.x, 0.0, hand.y, 0.33))


## Grass bends under whoever stands or lies in it.
func part_the_grass() -> void:
	var marks: Array[Vector4] = []
	for mind in valley.minds:
		if not valley.about(mind.life):
			continue
		var life = mind.life
		var ahead: Vector2 = life.forward()
		var girth: float = life.girth
		var weight := lerpf(0.55, 1.0, life.bed)
		var front: Vector2 = life.at + ahead * float(life.fore) * 0.8
		var back: Vector2 = life.at - ahead * float(life.aft) * 0.9
		marks.append(Vector4(front.x, front.y, girth * 1.25, weight))
		marks.append(Vector4(back.x, back.y, girth * 1.3, weight))
		if life.bed > 0.2 and mind.kind == "Bear":
			marks.append(Vector4(life.at.x, life.at.y, girth * 1.5, life.bed))
			# And under its chin and paws.
			var chin: Vector2 = life.at + ahead * 1.45
			marks.append(Vector4(chin.x, chin.y, girth, life.bed))
	if ecology and ecology.year.stag and ecology.year.stag.visible:
		var stag: Vector3 = ecology.year.stag.position
		marks.append(Vector4(stag.x, stag.z, 0.75, 0.5 * ecology.year.stag.visibility_amount))
	world.turf.press(marks)


## A short, hard shake a little while after the rain lets up. Each animal
## gets round to it in its own time.
func shake_off(delay: float) -> float:
	var age: float = world.weather.drying - delay
	return smoothstep(0.0, 0.16, age) * (1.0 - smoothstep(0.72, 1.24, age))


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and valley:
		valley.close()
