extends Node3D
## The same live fish are tracked by predators, rendered, and counted as breeders.
const Brook := preload("res://world/ecology/brook.gd")
const Lake := preload("res://world/ecology/lake_swim.gd")
const Fish := preload("res://world/wildlife/swimmer.gd")
const Shoal := preload("res://world/wildlife/shoal.gd")
const STEP := 0.05
const SIZE := 4
const FRY_DELAY := 14.0
const SHELF := Vector2(1.31, -9.88)
const SHELF_WATER := Rect2(0.08, -9.99, 2.53, 1.14)
const LAKE_WATER := Rect2(-10.9, -9.5, 13.3, 8.1)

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

class Juvenile:
	var at := Vector3.ZERO
	var previous := Vector3.ZERO
	var velocity := Vector2.ZERO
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
var splash_points: Array[Vector3] = []
var splash_age: Array[float] = []
var density := 0
var center := SHELF
var interest := 0.0
var last_time := -1.0
var accumulated := 0.0
var swim_clock := 0.0
var available := true
var feed := SHELF
var feed_pressure := 0.0


func setup(session: int) -> void:
	seed_value = session
	shoal = Shoal.new(session)
	var habitat := get_parent()
	if habitat and habitat.get_parent():
		terrain = habitat.get_parent().get_node_or_null("Terrain")
	for group in [fish, fry]:
		for i in SIZE:
			var actor := Fish.new()
			add_child(actor)
			group.append(actor)
	reset()


func reset() -> void:
	rng.seed = seed_value
	spawned.clear()
	population.clear()
	splash_points.clear()
	splash_age.clear()
	misses = 0
	adults = 0
	juveniles = 0
	density = 0
	center = SHELF
	interest = 0.0
	next_id = 0
	feed = SHELF
	feed_pressure = 0.0
	last_time = -1.0
	accumulated = 0.0
	swim_clock = 0.0


func sample(t: float, migrate: bool, bear, light: float) -> void:
	if t < last_time:
		reset()
	var dt := minf(maxf(t - last_time, 0.0), 0.5) if last_time >= 0.0 else 0.0
	last_time = t
	if population.is_empty():
		feed = SHELF if migrate else Vector2(-3.1, -4.62)
		for i in SIZE:
			population.append(recruit(i, migrate, true))
	available = shoal.enabled and (bear == null or bear.trail.shoal.enabled)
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


func recruit(i: int, migrate: bool, first: bool) -> Migrant:
	var swimmer := Migrant.new()
	next_id += 1
	swimmer.id = next_id
	var inlet := SHELF + Vector2(-1.7 - i * 0.6, 1.5 + i * 0.43)
	if not migrate:
		inlet = Vector2(-5.0 - i * 0.55, -5.0 + i * 0.38)
	if not first:
		inlet = Lake.forage(terrain, Vector2(-3.5, -5.7), 3.5, 0.29, rng, LAKE_WATER)
	if not Lake.water(terrain, inlet, 0.22):
		inlet = Vector2(-3.5, -5.7)
	swimmer.at = Vector3(inlet.x, -0.05, inlet.y)
	swimmer.previous = swimmer.at
	swimmer.velocity = (feed - inlet).normalized() * 0.74
	swimmer.size = rng.randf_range(0.78, 1.08)
	swimmer.reserve = rng.randf_range(0.48, 0.93)
	swimmer.strength = rng.randf_range(0.76, 1.52)
	swimmer.urge = rng.randf_range(0.15, 0.63) if first else rng.randf_range(0.03, 0.31)
	swimmer.lane = rng.randf_range(-0.45, 0.45)
	return swimmer


func update_water(migrate: bool, light: float) -> void:
	for i in range(splash_age.size() - 1, -1, -1):
		splash_age[i] += STEP / 0.54
		if splash_age[i] >= 1.0:
			splash_age.remove_at(i)
			splash_points.remove_at(i)
	var feeding := 0
	for swimmer in population:
		if swimmer.mode == "feeding" and Vector2(swimmer.at.x, swimmer.at.z).distance_to(feed) < 1.55:
			feeding += 1
	if feeding >= 2:
		# Concentrated foraging exhausts the patch. A new patch emerges only
		# once it has been worked down, with open water connected to the shelf.
		feed_pressure += STEP * feeding
		if feed_pressure > 10.8:
			var habitat := SHELF_WATER if migrate else LAKE_WATER
			var radius := 1.45 if migrate else 3.7
			var anchor := SHELF if migrate else Vector2(-3.1, -4.62)
			feed = Lake.forage(terrain, anchor, radius, 0.22 if migrate else 0.32, rng, habitat)
			feed_pressure = 0.0
	for swimmer in population:
		swimmer.previous = swimmer.at
		swimmer.previous_velocity = swimmer.velocity
		swimmer.previous_mode = swimmer.mode
	for i in population.size():
		var swimmer := population[i]
		swimmer.scare = maxf(0.0, swimmer.scare - STEP)
		swimmer.visibility = minf(1.0, swimmer.visibility + STEP * 1.7)
		match swimmer.mode:
			"spent", "caught":
				swimmer.visibility -= STEP * 3.5
				if swimmer.visibility < 0.05:
					population[i] = recruit(i, migrate, false)
			"brook", "retreat":
				update_brook(swimmer)
			_:
				update_lake(swimmer, migrate, light)
	for i in range(spawned.size() - 1, -1, -1):
		var young := spawned[i]
		young.age += STEP
		young.previous = young.at
		if young.age >= 19.0:
			spawned.remove_at(i)
		elif young.age > 0.0:
			update_fry(young)
	update_senses()


func update_lake(swimmer: Migrant, migrate: bool, light: float) -> void:
	var point := Vector2(swimmer.at.x, swimmer.at.z)
	var mouth := Vector2(Brook.POOLS[0].x, Brook.POOLS[0].z)
	var distance_to_mouth := point.distance_to(mouth)
	var arrival := swimmer.mode == "seeking brook"
	var neighbors := Vector2.ZERO
	var alignment := Vector2.ZERO
	var separation := Vector2.ZERO
	var count := 0
	for other in population:
		if other == swimmer or other.previous_mode != swimmer.mode:
			continue
		var offset := Vector2(other.previous.x, other.previous.z) - point
		var distance := offset.length()
		if distance < 2.8 and distance > 0.001:
			count += 1
			neighbors += offset
			alignment += other.previous_velocity
			separation -= offset.normalized() * maxf(0.0, 1.05 - distance)
	if count > 0:
		neighbors /= count
		alignment /= count
	var feeding := point.distance_to(feed) < 2.1 and swimmer.scare < 0.1
	swimmer.reserve = clampf(swimmer.reserve + STEP * (0.09 if feeding else 0.029), 0.0, 1.0)
	if migrate and not arrival and swimmer.scare < 0.2:
		swimmer.urge += STEP * (0.033 + 0.033 * light + 0.018 * count) * swimmer.reserve
		if swimmer.urge >= 1.0 and swimmer.reserve > 0.56:
			swimmer.mode = "seeking brook"
			arrival = true
	if arrival and distance_to_mouth < 0.27:
		swimmer.mode = "brook"
		swimmer.channel = 0.0
		swimmer.at = Brook.POOLS[0] - Vector3.UP * 0.056
		return
	var goal := mouth if arrival else feed
	var pull := (goal - point).limit_length(1.25)
	if not arrival:
		# Fish follow a shifting shoal while milling and feeding. Separation
		# remains active when gathering and when startled.
		pull += neighbors * 0.17 + alignment * 0.22
		if feeding:
			pull += Vector2(-swimmer.velocity.y, swimmer.velocity.x).normalized() * (0.51 + swimmer.lane * 0.31)
	if swimmer.scare > 0.0:
		pull += (point - swimmer.threat).normalized() * swimmer.scare * 1.9
	var split := smoothstep(0.3, 1.8, distance_to_mouth) if arrival else 1.0
	pull += separation * (1.76 * split)
	var speed := (1.12 + 0.38 * light) if arrival else (0.87 + minf(0.53, point.distance_to(feed) * 0.23))
	if arrival:
		speed *= lerpf(0.45, 1.0, smoothstep(0.28, 1.75, distance_to_mouth))
	speed += swimmer.scare * 0.46
	var depth := 0.16 if not arrival else 0.11
	if arrival and distance_to_mouth < 1.65:
		depth = -0.14
	var heading := Lake.heading(terrain, point, pull.normalized(), depth, 0.55)
	swimmer.velocity = swimmer.velocity.move_toward(heading * speed, STEP * (3.5 if swimmer.scare > 0.0 else 2.35))
	var next := point + swimmer.velocity * STEP
	if Lake.water(terrain, next, depth):
		point = next
	else:
		swimmer.velocity *= 0.4
	var rise := 0.061 if feeding else -0.049
	rise -= swimmer.scare * 0.12
	var surface := lerpf(swimmer.at.y, rise + 0.033 * sin(swim_clock * 3.4 + swimmer.id), STEP * 4.0)
	swimmer.at = Vector3(point.x, surface, point.y)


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
			splash_points.append(Brook.channel(step, swimmer.channel - step))
			splash_age.append(0.0)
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
		if swimmer.mode in ["feeding", "seeking brook"] and p.distance_to(SHELF) < 3.2:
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
		var delta := swimmer.at - swimmer.previous
		if delta.length_squared() < 0.000001:
			delta = Vector3(swimmer.velocity.x, 0.0, swimmer.velocity.y)
		var fade := light * swimmer.visibility
		fish[i].visible = swimmer.mode != "caught" and fade > 0.003
		if fish[i].visible:
			fish[i].swim(render_point(swimmer), delta, last_time + swimmer.id * 0.27, fade, false, 0.0, swimmer.waterline, swimmer.size)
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
		fry[juveniles].swim(p, young.at - young.previous, last_time + young.lane, fade * light, false, 0.0, p.y + 0.03, 0.36)
		juveniles += 1
