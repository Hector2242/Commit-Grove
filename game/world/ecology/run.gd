extends Node3D
## The school in the pond. The same live fish are hunted by the bear, drawn, and counted as breeders.
## They cruise the whole pond as one loose shoal, deep enough to be shadows, rise to sip at the
## surface and now and then leap clear of it. When the brook calls, one after another leaves for it.
const Brook := preload("res://world/ecology/brook.gd")
const Lake := preload("res://world/ecology/lake_swim.gd")
const Fish := preload("res://world/wildlife/swimmer.gd")
const Shoal := preload("res://world/wildlife/shoal.gd")
const STEP := 0.05
const SIZE := 7
const YOUNG := 4
const FRY_DELAY := 14.0
## The shallow shelf under the bear's bank, where the school comes to feed.
const SHELF := Vector2(1.31, -9.35)
const LAKE_WATER := Rect2(-10.6, -9.6, 16.4, 13.4)
## A fish needs this much water under it to feel safe.
const DRAFT := 0.42
const LEAP_TIME := 0.62
## The deep water under the falls. Now and then the whole school remembers what it is there for.
const FALLS_FOOT := Vector2(-8.3, -9.1)

class Migrant:
	var id := -1
	var at := Vector3.ZERO
	var previous := Vector3.ZERO
	var waterline := 0.0
	var velocity := Vector2.ZERO
	var previous_velocity := Vector2.ZERO
	var threat := Vector2.INF
	var scare := 0.0
	var reserve := 0.7
	var strength := 1.0
	var urge := 0.0
	var size := 1.0
	var lane := 0.0
	var channel := 0.0
	var mode := "feeding"
	var previous_mode := "feeding"
	var leap := 0.0
	var leap_speed := 0.0
	var lift := 0.0
	var visibility := 0.0
	## Where it likes to swim, in meters below the surface, and what it is doing instead.
	var depth := 0.4
	var sip := 0.0
	var next_sip := 0.0
	var jump := 0.0
	var jump_from := -0.1
	var jump_height := 0.6
	var jump_time := LEAP_TIME
	var next_jump := 0.0
	## What is left of the way between where it was and where the next stretch of water begins.
	var drift := Vector3.ZERO
	## Tail beats so far, and beats per second.
	var beat := 0.0
	var pace := 1.0

class Juvenile:
	var at := Vector3.ZERO
	var previous := Vector3.ZERO
	var velocity := Vector2.ZERO
	var previous_velocity := Vector2.ZERO
	var channel := float(Brook.STEPS)
	var age := -FRY_DELAY
	var lane := 0.0

var fish: Array[Fish] = []
var fry: Array[Fish] = []
var population: Array[Migrant] = []
var spawned: Array[Juvenile] = []
var shoal: Shoal
var seed_value := 0
var rng := RandomNumberGenerator.new()
var terrain: Node
var next_id := 0
var misses := 0
var adults := 0
var juveniles := 0
## Splashes since the last look, as x, y, z and force. ecosystem.gd turns them into rings and spray.
var splashes: Array[Vector4] = []
var density := 0
var center := SHELF
var interest := 0.0
var last_time := -1.0
var accumulated := 0.0
var swim_clock := 0.0
var available := true
var feed := SHELF
var next_feed := 0.0
## How long the bear has stood still on its bank. The longer it does, the more of them forget it.
var patience := 0.0
## Where the rest of the school looks for food.
var range_feed := Vector2(-3.0, -2.5)
var next_range := 0.0
## When the school next throws itself at the falls, and until when.
var next_rush := 70.0
var rush_until := 0.0
var high_leaps := 0


func setup(session: int) -> void:
	seed_value = session
	shoal = Shoal.new(session)
	var habitat := get_parent()
	if habitat and habitat.get_parent():
		terrain = habitat.get_parent().get_node_or_null("Terrain")
	for i in SIZE + YOUNG:
		var actor := Fish.new()
		add_child(actor)
		(fish if i < SIZE else fry).append(actor)
	reset()


func reset() -> void:
	rng.seed = seed_value
	spawned.clear()
	population.clear()
	splashes.clear()
	misses = 0
	adults = 0
	juveniles = 0
	density = 0
	center = SHELF
	interest = 0.0
	next_id = 0
	feed = SHELF
	next_feed = 0.0
	patience = 0.0
	last_time = -1.0
	accumulated = 0.0
	swim_clock = 0.0
	next_rush = rng.randf_range(45.0, 110.0)
	rush_until = 0.0


func sample(t: float, migrate: bool, bear, light: float) -> void:
	if t < last_time:
		reset()
	var dt := minf(maxf(t - last_time, 0.0), 0.5) if last_time >= 0.0 else 0.0
	last_time = t
	if population.is_empty():
		feed = SHELF if migrate else Vector2(-3.1, -4.62)
		next_feed = 9.0
		for i in SIZE:
			population.append(recruit(true))
	var waits: bool = bear != null and bear.life != null and bear.life.speed < 0.05 and bear.life.wants_sniff > 0.2 and bear.life.at.y < -10.4 and bear.life.at.x < 4.0
	if waits and patience < 9.0 and patience + dt >= 9.0:
		next_feed = 0.0
	patience = patience + dt if waits else 0.0
	available = shoal.enabled and (bear == null or bear.school.shoal.enabled)
	accumulated += dt
	while accumulated >= STEP:
		if available:
			swim_clock += STEP
			update_water(migrate, light)
		accumulated -= STEP
	if not available:
		density = 0
		interest = 0.0
	show_fish(light if available else 0.0)


func recruit(first: bool) -> Migrant:
	var swimmer := Migrant.new()
	next_id += 1
	swimmer.id = next_id
	var inlet := Vector2(-3.4, -5.2)
	for attempt in 24:
		var spot := (feed if first else Vector2(-2.0, -3.0)) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.6, 3.4)
		if Lake.water(terrain, spot, DRAFT) and LAKE_WATER.has_point(spot):
			inlet = spot
			break
	swimmer.depth = rng.randf_range(0.24, 0.50)
	swimmer.at = Vector3(inlet.x, -swimmer.depth, inlet.y)
	swimmer.previous = swimmer.at
	swimmer.velocity = (feed - inlet).limit_length(1.0) * 0.6 + Vector2(0.05, 0.0)
	swimmer.previous_velocity = swimmer.velocity
	swimmer.size = rng.randf_range(0.74, 1.08)
	swimmer.reserve = rng.randf_range(0.48, 0.93)
	swimmer.strength = rng.randf_range(0.76, 1.52)
	swimmer.urge = rng.randf_range(0.10, 0.60) if first else rng.randf_range(0.0, 0.25)
	swimmer.lane = rng.randf_range(-0.45, 0.45)
	swimmer.next_sip = swim_clock + rng.randf_range(1.0, 9.0)
	swimmer.next_jump = swim_clock + rng.randf_range(8.0, 60.0)
	return swimmer


func update_water(migrate: bool, light: float) -> void:
	if swim_clock >= next_feed:
		# Insects drift, so the best water moves. The shoal works one patch, then the next.
		next_feed = swim_clock + rng.randf_range(11.0, 24.0)
		var anchor := SHELF
		if patience < 9.0 and (not migrate or rng.randf() > 0.80):
			anchor = LAKE_WATER.position + Vector2(rng.randf(), rng.randf()) * LAKE_WATER.size
		feed = Lake.forage(terrain, anchor, 1.3 if anchor == SHELF else 3.0, 0.34 if anchor == SHELF else 0.62, rng, LAKE_WATER)
	if swim_clock >= next_rush:
		rush_until = swim_clock + rng.randf_range(26.0, 42.0)
		next_rush = rush_until + rng.randf_range(200.0, 420.0)
	if swim_clock >= next_range:
		next_range = swim_clock + rng.randf_range(9.0, 21.0)
		range_feed = Lake.forage(terrain, LAKE_WATER.position + Vector2(rng.randf(), rng.randf_range(0.18, 1.0)) * LAKE_WATER.size, 3.0, 0.62, rng, LAKE_WATER)
	for swimmer in population:
		swimmer.previous = swimmer.at
		swimmer.previous_velocity = swimmer.velocity
		swimmer.previous_mode = swimmer.mode
		swimmer.beat += STEP * swimmer.pace
		swimmer.pace = 0.55 + 0.95 * swimmer.velocity.length() if swimmer.mode in ["feeding", "seeking brook"] else 1.25
	for i in population.size():
		var swimmer := population[i]
		swimmer.scare = maxf(0.0, swimmer.scare - STEP)
		swimmer.visibility = minf(1.0, swimmer.visibility + STEP * 0.9)
		match swimmer.mode:
			"spent", "caught":
				swimmer.visibility -= STEP * 3.5
				if swimmer.visibility < 0.05:
					population[i] = recruit(false)
			"brook", "retreat":
				update_brook(swimmer)
			_:
				update_lake(swimmer, migrate, light)
	for i in range(spawned.size() - 1, -1, -1):
		var young := spawned[i]
		young.age += STEP
		young.previous = young.at
		young.previous_velocity = young.velocity
		if young.age >= 19.0:
			spawned.remove_at(i)
		elif young.age > 0.0:
			update_fry(young)
	update_senses()


func update_lake(swimmer: Migrant, migrate: bool, light: float) -> void:
	var point := Vector2(swimmer.at.x, swimmer.at.z)
	var mouth := Vector2(Brook.POOLS[0].x, Brook.POOLS[0].z)
	var to_mouth := point.distance_to(mouth)
	var arrival := swimmer.mode == "seeking brook"
	var nearby := Vector2.ZERO
	var alignment := Vector2.ZERO
	var separation := Vector2.ZERO
	var count := 0
	for other in population:
		if other == swimmer or other.previous_mode not in ["feeding", "seeking brook"]:
			continue
		var offset := Vector2(other.previous.x, other.previous.z) - point
		var distance := offset.length()
		if distance < 0.95 and distance > 0.001:
			separation -= offset / distance * (0.95 - distance)
		if distance < 3.4 and other.previous_mode == swimmer.mode:
			count += 1
			nearby += offset
			alignment += other.previous_velocity
	if count > 0:
		nearby /= count
		alignment /= count
	# Two or three keep to the food on the shelf. The others range over the open pond.
	var patch := feed if swimmer.id % 3 == 0 or patience > 9.0 and swimmer.id % 3 == 1 else range_feed
	var rushing := migrate and light > 0.35 and swim_clock < rush_until and not arrival and swimmer.id % 6 != 0
	if rushing:
		patch = FALLS_FOOT
	var on_shelf := patch.distance_to(SHELF) < 1.8
	var feeding := point.distance_to(patch) < 2.4 and swimmer.scare < 0.1
	swimmer.reserve = clampf(swimmer.reserve + STEP * (0.09 if feeding else 0.029), 0.0, 1.0)
	if migrate and not arrival and swimmer.scare < 0.2:
		swimmer.urge += STEP * (0.011 + 0.012 * light) * swimmer.reserve
		if swimmer.urge >= 1.0 and swimmer.reserve > 0.56:
			swimmer.mode = "seeking brook"
			arrival = true
	if arrival and to_mouth < 0.34:
		swimmer.mode = "brook"
		swimmer.channel = 0.0
		swimmer.jump = 0.0
		swimmer.at = Vector3(point.x, -0.056, point.y)
		swimmer.drift = swimmer.at - (Brook.channel(0, 0.0) + Brook.across(0, 0.0) * swimmer.lane + Vector3.DOWN * 0.063)
		return
	var ahead := swimmer.velocity.normalized()
	var pull := Vector2.ZERO
	if arrival:
		pull = (mouth - point).limit_length(1.0) * 1.3
	else:
		# Over good water the shoal circles. Elsewhere it travels, each fish a little to its own side.
		pull = (patch - point).limit_length(1.0) * (0.35 if feeding else 0.95)
		pull += nearby.limit_length(1.0) * 0.30 + alignment * 0.62
		pull += ahead.orthogonal() * (0.34 * sin(swim_clock * (0.31 + 0.07 * swimmer.lane) + swimmer.id * 1.9) + (0.30 * signf(swimmer.lane) if feeding else 0.0))
	pull += separation * 2.6
	if swimmer.scare > 0.0:
		pull += (point - swimmer.threat).normalized() * swimmer.scare * 2.6
	var draft := 0.10 if arrival else DRAFT
	if not arrival and feeding and on_shelf:
		draft = 0.24
	if arrival and to_mouth < 2.2:
		draft = -0.14
	# Look well ahead and curve away from the bank long before reaching it.
	var course := (ahead + pull * 0.9).normalized() if pull.length() > 0.01 else ahead
	course = Lake.heading(terrain, point, course, draft, 1.05)
	if course == Vector2.ZERO:
		course = (Vector2(-2.0, -3.0) - point).normalized()
	var speed := 0.52 + 0.16 * sin(swim_clock * 0.6 + swimmer.id * 2.4) + (0.55 if arrival else 0.0) + swimmer.scare * 1.5
	if not feeding and not arrival:
		speed += 0.22
	var turned := ahead.slerp(course, 1.0 - exp(-STEP * (3.0 + 5.0 * minf(1.0, swimmer.scare)))) if ahead != Vector2.ZERO and absf(ahead.angle_to(course)) < 3.1 else course
	swimmer.velocity = turned * move_toward(swimmer.velocity.length(), speed, STEP * (4.5 if swimmer.scare > 0.0 else 0.9))
	var next := point + swimmer.velocity * STEP
	if Lake.water(terrain, next, minf(draft, 0.16)):
		point = next
	var floor_y: float = terrain.height_at(point.x, point.y) + 0.17 if terrain else -1.0
	var goal := -swimmer.depth - 0.30 * minf(1.0, swimmer.scare)
	if arrival:
		goal = -0.10
	elif feeding and on_shelf:
		goal = -0.075
	swimmer.sip = maxf(0.0, swimmer.sip - STEP / 0.9)
	if swimmer.jump > 0.0:
		swimmer.jump += STEP / swimmer.jump_time
		if swimmer.jump >= 1.0:
			swimmer.jump = 0.0
			swimmer.at.y = -0.10
			splashes.append(Vector4(point.x, 0.0, point.y, 0.95 if swimmer.jump_height < 0.9 else 1.35))
		else:
			point += turned * STEP * 0.75
			# Up from wherever it swam, and only then out into the air.
			var from := lerpf(swimmer.jump_from, -0.10, smoothstep(0.0, 0.30, swimmer.jump))
			swimmer.at = Vector3(point.x, from + 4.0 * swimmer.jump * (1.0 - swimmer.jump) * swimmer.jump_height, point.y)
			return
	elif rushing and point.distance_to(FALLS_FOOT) < 1.7 and swimmer.scare <= 0.0:
		if swim_clock > swimmer.next_jump or swimmer.next_jump > swim_clock + 5.0:
			# Straight at the white water, higher than it will ever need to in the brook.
			swimmer.next_jump = swim_clock + rng.randf_range(1.6, 4.6)
			swimmer.jump = 0.001
			swimmer.jump_from = swimmer.at.y
			swimmer.jump_height = rng.randf_range(0.9, 1.9)
			swimmer.jump_time = 2.0 * sqrt(2.0 * swimmer.jump_height / 9.8)
			swimmer.velocity = Vector2(rng.randf_range(-0.35, 0.2), -1.0).normalized() * 1.1
			high_leaps += 1
			splashes.append(Vector4(point.x, 0.0, point.y, 0.8))
	elif swimmer.scare <= 0.0 and not arrival and light > 0.35:
		if swim_clock > swimmer.next_jump and goal < -0.2:
			swimmer.next_jump = swim_clock + rng.randf_range(24.0, 90.0)
			swimmer.jump = 0.001
			swimmer.jump_from = swimmer.at.y
			swimmer.jump_height = 0.42 + 0.22 * swimmer.strength
			swimmer.jump_time = LEAP_TIME
			splashes.append(Vector4(point.x, 0.0, point.y, 0.45))
		elif swim_clock > swimmer.next_sip:
			# Nose to the surface for a fly. Only a ring gives it away.
			swimmer.next_sip = swim_clock + rng.randf_range(5.0, 17.0)
			swimmer.sip = 1.0
			splashes.append(Vector4(point.x, 0.0, point.y, 0.16))
	goal = lerpf(goal, 0.0, sin(PI * swimmer.sip) if swimmer.sip > 0.0 else 0.0)
	swimmer.waterline = 0.0
	swimmer.at = Vector3(point.x, lerpf(swimmer.at.y, maxf(goal, floor_y), 1.0 - exp(-STEP * 2.6)), point.y)


func update_brook(swimmer: Migrant) -> void:
	var step := mini(floori(swimmer.channel), Brook.STEPS - 1)
	var u := swimmer.channel - step
	var lip: float = Brook.LIPS[step]
	if swimmer.mode == "retreat":
		swimmer.channel = maxf(0.0, swimmer.channel - STEP * 0.45)
		if swimmer.channel <= 0.0:
			swimmer.mode = "feeding"
			swimmer.urge = 0.18
			swimmer.threat = Vector2(Brook.POOLS[0].x, Brook.POOLS[0].z)
			swimmer.scare = 0.65
			swimmer.waterline = 0.0
	elif swimmer.leap > 0.0:
		swimmer.leap += STEP / 0.60
		var forward := clampf(swimmer.leap, 0.0, 1.0)
		var failed := swimmer.leap_speed < 0.44
		var origin := lip - 0.237
		var distance := swimmer.leap_speed * forward
		if failed:
			distance = (0.09 + 0.21 * sin(PI * forward)) * sin(PI * forward * 0.5)
		swimmer.channel = step + origin + distance
		var from := Brook.channel(step, origin).y
		var to := Brook.channel(step, origin + (0.09 if failed else swimmer.leap_speed)).y
		var surface := lerpf(from, to, forward)
		swimmer.lift = surface - 0.063 + 4.0 * forward * (1.0 - forward) * (0.57 + swimmer.strength * 0.42)
		if forward >= 1.0:
			if failed:
				misses += 1
				swimmer.mode = "retreat"
				# A missed lip changes the next approach. Allow the fish to
				# build stronger bursts between runs instead of failing forever.
				swimmer.strength = move_toward(swimmer.strength, 1.56, 0.064)
			swimmer.leap = 0.0
			var fell := Brook.channel(step, swimmer.channel - step)
			splashes.append(Vector4(fell.x, fell.y, fell.z, 0.8))
	else:
		var speed := 0.44 + swimmer.reserve * 0.21 - step * 0.045
		swimmer.channel += STEP * speed
		if u <= lip - 0.237 and swimmer.channel - step > lip - 0.237:
			swimmer.leap = 0.001
			swimmer.channel = step + lip - 0.237
			swimmer.lift = Brook.channel(step, lip - 0.237).y - 0.063
			var drop: float = Brook.POOLS[step + 1].y - Brook.POOLS[step].y
			var impetus := swimmer.strength * (0.74 + 0.42 * swimmer.reserve)
			var required := 0.80 + drop * 0.32 + absf(swimmer.lane) * 0.05
			swimmer.leap_speed = 0.449 if impetus >= required else 0.25 + 0.12 * impetus / required
			swimmer.reserve = maxf(0.0, swimmer.reserve - 0.16 - 0.11 * drop)
		else:
			swimmer.reserve = minf(1.0, swimmer.reserve + STEP * 0.068)
		if swimmer.channel >= Brook.STEPS:
			swimmer.channel = Brook.STEPS
			swimmer.mode = "spent"
			adults += 1
			if spawned.size() < 12:
				var young := Juvenile.new()
				young.at = Brook.POOLS[Brook.STEPS]
				young.previous = young.at
				young.lane = -swimmer.lane
				spawned.append(young)
	step = mini(floori(swimmer.channel), Brook.STEPS - 1)
	u = swimmer.channel - step
	var pool := Brook.channel(step, u)
	swimmer.waterline = pool.y
	swimmer.at = pool + Brook.across(step, u) * (swimmer.lane + 0.06 * sin(u * TAU))
	swimmer.at.y = swimmer.lift if swimmer.leap > 0.0 else pool.y - 0.063
	swimmer.at += swimmer.drift
	swimmer.drift *= exp(-STEP * 3.4)


func update_fry(young: Juvenile) -> void:
	if young.channel > 0.0:
		young.channel = maxf(0.0, young.channel - STEP * (0.50 + young.lane * 0.17))
		var step := mini(floori(young.channel), Brook.STEPS - 1)
		var u := young.channel - step
		young.at = Brook.channel(step, u) + Brook.across(step, u) * (young.lane * 0.54 + 0.08 * sin(young.age * 3.1))
		young.at.y -= 0.05
		return
	var point := Vector2(young.at.x, young.at.z)
	var desire := Vector2(1.0, 0.12 + 0.23 * sin(young.age * 1.5 + young.lane)).normalized()
	var heading := Lake.heading(terrain, point, desire, 0.06, 0.38)
	young.velocity = young.velocity.move_toward(heading * 0.57, STEP * 1.56)
	var next := point + young.velocity * STEP
	if Lake.water(terrain, next, 0.06):
		young.at = Vector3(next.x, -0.042 + 0.014 * sin(young.age * 5.0), next.y)


func update_senses() -> void:
	density = 0
	var school := Vector2.ZERO
	for swimmer in population:
		var p := Vector2(swimmer.at.x, swimmer.at.z)
		if swimmer.mode in ["feeding", "seeking brook"] and p.distance_to(SHELF) < 2.9:
			density += 1
			school += p
	if density > 0:
		center = center.lerp(school / density, STEP * 3.0)
	interest = move_toward(interest, smoothstep(0.0, 3.0, density), STEP * 1.8)


func fishing_spot() -> Vector2:
	return Vector2(clampf(center.x, 0.25, 2.55), -11.54)


func prey_at(origin: Vector3, reach: float, facing: float) -> int:
	if not available:
		return -1
	var result := -1
	var best := reach * reach
	for swimmer in population:
		if swimmer.mode not in ["feeding", "seeking brook"] or swimmer.visibility < 0.42:
			continue
		var delta := render_point(swimmer) - origin
		var distance := delta.length_squared()
		if distance < best and absf(angle_difference(facing, atan2(delta.x, delta.z))) < 0.78:
			best = distance
			result = swimmer.id
	return result


func prey_position(id: int) -> Vector3:
	if not available:
		return Vector3.INF
	for swimmer in population:
		if swimmer.id == id and swimmer.mode in ["feeding", "seeking brook"]:
			return render_point(swimmer)
	return Vector3.INF


func take_prey(id: int, origin: Vector3, reach: float) -> bool:
	if not available:
		return false
	for swimmer in population:
		if swimmer.id == id and swimmer.mode in ["feeding", "seeking brook"] and render_point(swimmer).distance_to(origin) <= reach:
			swimmer.mode = "caught"
			swimmer.visibility = 0.1
			return true
	return false


func startle(origin: Vector3) -> void:
	for swimmer in population:
		if swimmer.at.distance_to(origin) < 3.5 and swimmer.mode in ["feeding", "seeking brook"]:
			swimmer.scare = 1.32
			swimmer.threat = Vector2(origin.x, origin.z)


func render_point(swimmer: Migrant) -> Vector3:
	return swimmer.previous.lerp(swimmer.at, accumulated / STEP)


func show_fish(light: float) -> void:
	var fraction := accumulated / STEP
	for i in fish.size():
		var swimmer := population[i]
		var course := swimmer.previous_velocity.lerp(swimmer.velocity, fraction)
		var climb := (swimmer.at.y - swimmer.previous.y) / STEP
		var fade := light * swimmer.visibility
		fish[i].visible = swimmer.mode != "caught" and fade > 0.003
		if fish[i].visible:
			fish[i].swim(render_point(swimmer), Vector3(course.x, climb, course.y), swimmer.beat + accumulated * swimmer.pace + swimmer.id * 0.27, fade, false, 0.0, swimmer.waterline, swimmer.size)
	for actor in fry:
		actor.hide()
	juveniles = 0
	if light <= 0.0:
		return
	for young in spawned:
		if young.age <= 0.0 or juveniles >= fry.size():
			continue
		var fade := smoothstep(0.0, 0.85, young.age) * smoothstep(19.0, 17.5, young.age)
		var p := young.previous.lerp(young.at, fraction)
		var course := (young.at - young.previous) / STEP
		fry[juveniles].swim(p, course, last_time + young.lane, fade * light, false, 0.0, p.y + 0.03, 0.36)
		juveniles += 1
