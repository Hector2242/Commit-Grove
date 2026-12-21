extends RefCounted
## Each outing starts with a stepping turn, then a curved walk and a pause.
## Time and stride count are both continuous so a foot may span two outings.
const Shoal := preload("res://world/wildlife/shoal.gd")
const Rocks := preload("res://world/rocks/rocks.gd")
const REST_CYCLES := 3.0
const RAMP := 0.58
const HISTORY := 12
const HERD_SPACE := 2.75

class Outing:
	var start := 0.0
	var turn := 0.0
	var travel: float
	var pause: float
	var base := 0.0
	var steps := 0.0
	var strides: float
	var origin: Vector2
	var departure: Vector2
	var control: Vector2
	var approach := Vector2.INF
	var goal: Vector2
	var facing: float
	var arc := 0.0
	var radius := 0.0
	var alert := false
	var fishing := false
	var returning := false
	var reverse_step := 0.0

	func finish() -> float:
		return start + turn + travel + pause

	func cycles() -> float:
		return base + steps + strides + REST_CYCLES

	func turn_at(yaw: float, progress_back := 1.0) -> Vector2:
		var point := origin + radius * Vector2(cos(facing) - cos(yaw), sin(yaw) - sin(facing))
		if reverse_step > 0.0:
			# Back away from the water before passing the boulder.
			point -= Vector2(sin(facing), cos(facing)) * reverse_step * progress_back
		return point

	# Integrate an eased speed ramp, with constant cruise speed in between.
	func progress(t: float) -> float:
		if t > travel * 0.5:
			return 1.0 - progress(travel - t)
		var u := clampf(t / RAMP, 0.0, 1.0)
		return (RAMP * u * u * u * (1.0 - u * 0.5) + maxf(0.0, t - RAMP)) / (travel - RAMP)

	func sample(time: float) -> Vector3:
		var t := time - start
		if travel == 0.0:
			return Vector3(origin.x, origin.y, facing)
		if t < turn and turn > 0.0:
			var u := clampf(t / turn, 0.0, 1.0)
			# Keep the forequarters facing the water for the first backstep,
			# then roll into the turn while the second paw takes the load.
			var begin := 0.18 if reverse_step > 0.0 else 0.0
			var yaw := facing + arc * smoothstep(begin, 1.0, u)
			var pos := turn_at(yaw, smoothstep(0.0, 0.41, u))
			return Vector3(pos.x, pos.y, yaw)
		var u := progress(t - turn)
		var a := departure.lerp(control, u)
		var b := control.lerp(goal, u)
		if approach != Vector2.INF:
			var mid := control.lerp(approach, u)
			a = a.lerp(mid, u)
			b = mid.lerp(approach.lerp(goal, u), u)
		var point := a.lerp(b, u)
		return Vector3(point.x, point.y, atan2(b.x - a.x, b.y - a.y))


var terrain: Node
var kind: String
var bear: bool
var herd: WeakRef
var outings: Array[Outing] = []
var rng := RandomNumberGenerator.new()
var obstacles: Array[Vector3] = []
var body_width: float
var variation := 0
var next_run := 0.0
var shoal: Shoal


func _init(ground: Node, species: String, companion: RefCounted = null, session := 0) -> void:
	terrain = ground
	kind = species
	variation = session
	bear = kind == "Bear"
	body_width = 0.56 if bear else 0.35
	if companion:
		herd = weakref(companion)
		companion.herd = weakref(self)
	for rock in Rocks.PLACED:
		obstacles.append(Vector3(rock[1], rock[2], rock[3] * 0.43))
	if not bear:
		for bank in preload("res://world/habitats/habitats.gd").BANKS:
			obstacles.append(Vector3(bank.x, bank.y, 1.05))
	reset()


func reset() -> void:
	outings.clear()
	rng.seed = kind.hash() ^ variation
	if bear:
		if not shoal:
			shoal = Shoal.new(variation)
		shoal.seed_value = variation
	var first := Outing.new()
	match kind:
		"Bear":
			first.origin = Vector2(-2.41, -11.66)
			first.control = Vector2(-1.15, -11.67)
			first.approach = Vector2(0.79, -12.34)
			first.goal = Vector2(1.31, -11.54)
			first.travel = 4.93
			first.strides = 4.0
			first.pause = 9.70
			first.fishing = true
		"Doe":
			first.origin = Vector2(-3.02, 6.10)
			first.control = Vector2(1.2, 8.88)
			first.goal = Vector2(6.18, 7.13)
			first.travel = 7.82
			first.strides = 10.0
			first.pause = 5.85
		"Buck":
			first.origin = Vector2(-7.27, 7.72)
			first.control = Vector2(-2.38, 8.49)
			first.goal = Vector2(0.09, 6.55)
			first.travel = 7.33
			first.strides = 8.0
			first.pause = 4.66
	# Vary the cadence of the first crossing too, before the animals
	# start choosing new stops. The two deer do not start in lockstep.
	var rhythm := sin(float(variation % 8191) * (1.7 if kind == "Doe" else 0.43))
	first.travel *= 1.0 + rhythm * 0.074
	first.pause *= 1.0 - rhythm * 0.108
	first.departure = first.origin
	outings.append(first)


func next_outing(other: Outing) -> Outing:
	var last := outings.back() as Outing
	var leg := Outing.new()
	leg.origin = last.goal
	leg.facing = last.sample(last.finish()).z
	leg.start = last.finish()
	leg.base = last.cycles()
	# The bear rounds the boulder behind the falls to reach the woods.
	if bear and last.fishing:
		var ate := shoal.survey(last).hooked
		next_run = leg.start + (62.0 if ate else 16.0) + rng.randf_range(0.0, 16.0)
		leg.arc = angle_difference(leg.facing, 2.36)
		leg.radius = 0.58 if last.start == 0.0 else 0.42
		leg.reverse_step = 0.72
		leg.turn = 3.71
		leg.steps = 4.0
		var yaw := leg.facing + leg.arc
		leg.departure = leg.turn_at(yaw)
		leg.control = leg.departure + Vector2(sin(yaw), cos(yaw)) * 3.10
		leg.goal = Vector2(7.72, -11.37)
		leg.travel = 8.24
		leg.strides = 7.0
		leg.pause = 2.06
		leg.alert = true
		return leg
	# The return crosses the saddle behind the boulder before the
	# final approach to the shallows. Keep the forepaws on dry ground.
	if bear and last.returning:
		leg.arc = angle_difference(leg.facing, -2.0685)
		leg.turn = 2.8
		leg.steps = 3.0
		leg.departure = leg.origin
		leg.control = leg.origin + Vector2(-3.0, -1.63)
		leg.approach = Vector2(0.28, -14.30)
		leg.goal = Vector2(1.31, -11.54)
		leg.travel = 9.5
		leg.strides = 7.0
		leg.pause = rng.randf_range(9.4, 13.4)
		leg.fishing = true
		return leg
	# Prefer a few forward choices before considering the full circle.
	for attempt in 120:
		var angle := 1.24 if attempt < 5 else PI
		leg.arc = rng.randf_range(-angle, angle)
		var return_trip := bear and leg.start >= next_run and attempt < 32
		if return_trip:
			var landing := Vector2(7.72, -11.37) - leg.origin
			leg.arc = angle_difference(leg.facing, atan2(landing.x, landing.y)) + rng.randf_range(-0.6, 0.6)
		elif bear and attempt < 12 and leg.origin.x > 6.7:
			# Catch a scent along the open shore instead of lingering behind
			# the oak canopy. Vary the approach around the rocks.
			var scent := Vector2(4.5, rng.randf_range(-13.2, -8.7)) - leg.origin
			leg.arc = angle_difference(leg.facing, atan2(scent.x, scent.y))
		if other and attempt < 5:
			# Sometimes follow a few strides behind. If the other deer
			# crosses our path, the clearance check sends us off to forage instead.
			var target: Vector3 = other.sample(leg.start + 3.0)
			var toward := Vector2(target.x, target.y) - leg.origin
			# A close companion draws us alongside its path. A distant one
			# leaves a trail to follow, with room for the other animal to stop.
			var side := signf(Vector2(sin(target.z), cos(target.z)).cross(-toward))
			var along := Vector2(sin(target.z), cos(target.z))
			var alongside := along.rotated(PI * 0.5) * side
			var offset := alongside * 3.65 - along * 1.6
			var aim := toward + offset * (1.0 - smoothstep(4.2, 10.0, toward.length()))
			leg.arc = angle_difference(leg.facing, atan2(aim.x, aim.y)) + rng.randf_range(-0.4, 0.4)
		if attempt >= 96:
			# Retrace the approach when the clearing is too tight to turn wide.
			leg.arc = PI + rng.randf_range(-0.65, 0.65)
		leg.arc = wrapf(leg.arc, -PI, PI)
		leg.radius = signf(leg.arc) * (0.55 if bear else 0.44)
		if attempt >= 42:
			leg.radius *= 0.24 if attempt < 96 else 0.0
		var yaw := leg.facing + leg.arc
		leg.departure = leg.turn_at(yaw)
		var direction := Vector2(sin(yaw), cos(yaw))
		var distance := rng.randf_range(2.6, 9.4) if attempt < 36 else rng.randf_range(1.85, 4.6)
		leg.control = leg.departure + direction * distance * 0.5
		leg.goal = leg.control + direction.rotated(rng.randf_range(-1.30, 1.30)) * distance * 0.5
		if return_trip:
			leg.goal = Vector2(7.72, -11.37)
			distance = leg.goal.distance_to(leg.departure)
			if distance < 1.45:
				continue
			leg.control = leg.departure + direction * distance * 0.45
		if not passable(leg.goal, 0.34 if attempt < 42 else 0.12):
			continue
		leg.steps = ceilf(absf(leg.arc) / 1.03)
		leg.turn = leg.steps * (1.22 if bear else 0.96)
		var stride := 1.16 if bear else (1.08 if kind == "Buck" else 0.97)
		leg.strides = roundf(distance / stride + 0.45)
		var cadence := rng.randf_range(1.15, 1.51) if bear else rng.randf_range(0.78, 1.02)
		if other:
			var gap := leg.origin.distance_to(other.goal)
			# Make up ground if the other deer would get too far ahead.
			cadence *= lerpf(1.06, 0.90, smoothstep(4.1, 9.1, gap))
		leg.travel = leg.strides * cadence
		leg.alert = rng.randf() < 0.40
		if not bear and not leg.alert:
			# Both deer remember recent meals. Leave the cropped grass to
			# recover, or take a short lookout stop if space is limited.
			var arrival := leg.start + leg.turn + leg.travel
			var companion: RefCounted = herd.get_ref() if herd else null
			if grazed(leg.goal, arrival) or (companion and companion.grazed(leg.goal, arrival)):
				if attempt < 36:
					continue
				leg.alert = true
		leg.pause = rng.randf_range(1.3, 3.2) if leg.alert else rng.randf_range(4.2, 7.7)
		# The shallow camera compresses depth. Prefer stops side by side,
		# but never forbid walking behind a companion to reach open ground.
		if other and attempt < 36:
			var arrival := leg.finish() - leg.pause
			var companion := other.sample(arrival)
			if absf(companion.x - leg.goal.x) < 2.62:
				continue
		if clear_path(leg, other):
			if return_trip:
				leg.returning = true
			return leg
	# If boxed in, stay alert and look for a new opening after a short wait.
	leg.departure = leg.origin
	leg.goal = leg.origin
	leg.control = leg.origin
	leg.steps = 0.0
	leg.turn = 0.0
	leg.strides = 0.0
	leg.travel = 0.0
	leg.pause = 2.0
	leg.alert = true
	return leg


func grazed(point: Vector2, when: float) -> bool:
	for stop in outings:
		if not stop.alert and when - stop.finish() < 43.0 and stop.goal.distance_squared_to(point) < 2.4 * 2.4:
			return true
	return false


func passable(p: Vector2, margin := 0.0) -> bool:
	if bear:
		if p.x < -2.52 + margin or p.x > 14.0 - margin or p.y < -13.4 + margin or p.y > -4.0 - margin:
			return false
	elif p.x < -10.7 + margin or p.x > 10.9 - margin or p.y < 1.9 + margin or p.y > 9.05 - margin:
		return false
	for rock in obstacles:
		if p.distance_squared_to(Vector2(rock.x, rock.y)) < (rock.z + body_width + margin) ** 2:
			return false
	if margin > 0.0:
		for side in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			var edge: Vector2 = p + side * margin
			if terrain.height_at(edge.x, edge.y) < 0.38 or terrain.steepness_at(edge.x, edge.y) >= 0.36:
				return false
	return terrain.height_at(p.x, p.y) > 0.38 and terrain.steepness_at(p.x, p.y) < 0.36


# Test the rotated stance as well as the center. This lets a bear pass
# a boulder lengthwise without planting a front paw in the water.
func footing(p: Vector2, yaw: float, margin := 0.0) -> bool:
	var axis := Vector2(sin(yaw), cos(yaw))
	var width := axis.orthogonal() * (0.55 if bear else 0.21)
	var front := p + axis * (0.91 if bear else 0.57)
	var back := p - axis * (0.76 if bear else 0.57)
	for foot: Vector2 in [front + width, front - width, back + width, back - width]:
		if terrain.height_at(foot.x, foot.y) < 0.14 + margin:
			return false
		for rock in obstacles:
			if foot.distance_squared_to(Vector2(rock.x, rock.y)) < (rock.z + margin) ** 2:
				return false
	return true


# Check that the next outing can start with a turn in either direction.
func room_to_turn(p: Vector2) -> bool:
	var radius := 1.15 if bear else 0.68
	for rock in obstacles:
		if p.distance_squared_to(Vector2(rock.x, rock.y)) < (rock.z + radius) ** 2:
			return false
	for i in 20:
		var edge := p + Vector2.from_angle(i * TAU / 20.0) * radius
		if terrain.height_at(edge.x, edge.y) < 0.22:
			return false
	return true


func clear_path(leg: Outing, companion: Outing) -> bool:
	if companion:
		var near := companion.sample(leg.finish())
		if leg.goal.distance_squared_to(Vector2(near.x, near.y)) < HERD_SPACE * HERD_SPACE:
			return false
	if not room_to_turn(leg.goal):
		return false
	# Reserve space during the entire stop as well as during the approach.
	var duration := leg.finish() - leg.start
	if companion:
		duration = maxf(duration, companion.finish() - leg.start)
	var samples := ceili(duration * 14.0)
	for i in range(samples + 1):
		var t := leg.start + duration * i / samples
		var p := leg.sample(t)
		var spot := Vector2(p.x, p.y)
		if companion:
			var other := companion.sample(t)
			if spot.distance_squared_to(Vector2(other.x, other.y)) < HERD_SPACE * HERD_SPACE:
				return false
		if t <= leg.finish() - leg.pause:
			if not passable(spot, 0.015) or not footing(spot, p.z, 0.037):
				return false
	return true


func extend(other: Outing) -> void:
	outings.append(next_outing(other))
	if outings.size() > HISTORY:
		outings.pop_front()


func outing(value: float, by_stride := false) -> Outing:
	var companion: RefCounted = herd.get_ref() if herd else null
	if value < (outings[0].base if by_stride else outings[0].start) and outings[0].start > 0.0:
		reset()
		if companion:
			companion.reset()
	while value >= (outings[-1].cycles() if by_stride else outings[-1].finish()):
		# Whoever is ready first picks a destination. The other treats
		# that planned walk and the final resting place as occupied.
		var ready := outings[-1].finish()
		var other_time: float = companion.outings[-1].finish() if companion else INF
		if other_time < ready or (other_time == ready and kind == "Buck"):
			companion.extend(outings[-1])
		else:
			extend(companion.outings[-1] if companion else null)
	for i in range(outings.size() - 1, -1, -1):
		if value >= (outings[i].base if by_stride else outings[i].start):
			return outings[i]
	return outings[0]


func route(time: float) -> Vector3:
	return outing(time).sample(time)


func cycle(time: float) -> float:
	var leg := outing(time)
	var t := time - leg.start
	if t < leg.turn and leg.turn > 0.0:
		return leg.base + leg.steps * t / leg.turn
	t -= leg.turn
	if t < leg.travel:
		return leg.base + leg.steps + leg.strides * t / leg.travel
	return leg.cycles() - REST_CYCLES * (leg.finish() - time) / leg.pause


func time_at(n: float) -> float:
	var leg := outing(n, true)
	var u := n - leg.base
	if u < leg.steps and leg.steps > 0.0:
		return leg.start + leg.turn * u / leg.steps
	u -= leg.steps
	if u < leg.strides:
		return leg.start + leg.turn + leg.travel * u / leg.strides
	return leg.finish() - leg.pause * (leg.cycles() - n) / REST_CYCLES


func print_at(n: float, offset: Vector2) -> Vector4:
	var t := time_at(n)
	var leg := outing(t)
	var sample := leg.sample(t)
	# Broaden the base of support during a change of direction.
	var facing := pow(cos(sample.z), 4)
	if bear:
		offset.x *= 1.0 + 0.26 * facing
	else:
		# Place the forefeet just outside the hind tracks for the
		# crossing step so the two pairs don't stack in projection.
		offset.x *= 1.0 + (0.43 if offset.y > 0.0 else 0.06) * facing
		if leg.turn > 0.0 and t < leg.start + leg.turn:
			var arc := sin(PI * (t - leg.start) / leg.turn)
			var lead := signf(leg.arc) * arc * smoothstep(0.0, 1.4, absf(leg.arc))
			offset.x += (0.123 if offset.y > 0.0 else -0.072) * lead
	var p := Vector2(sample.x, sample.y) + offset.rotated(-sample.z)
	return Vector4(p.x, terrain.height_at(p.x, p.y), p.y, sample.z)


## A paw stays fixed in world space until its swing. Only lift it when
## the next footprint is different, so no stepping in place during rests.
func foot(n: float, offset: Vector2, delay: float, support: float, clearance: float) -> Vector4:
	var phase := fposmod(n - delay, 1.0)
	var middle := n - phase + support * 0.5
	var planted := print_at(middle, offset)
	if phase <= support:
		return planted
	var next := print_at(middle + 1.0, offset)
	var swing := (phase - support) / (1.0 - support)
	# Roll off the toe, fold underneath the body and reach for contact.
	# The paw swings clear of its planted neighbour on a tight turn.
	var sweep := swing - (0.045 if bear else 0.025) * sin(PI * swing)
	var target := planted.lerp(next, smoothstep(0.0, 1.0, sweep))
	target.w = lerp_angle(planted.w, next.w, smoothstep(0.0, 1.0, swing))
	var distance := Vector2(planted.x - next.x, planted.z - next.z).length()
	var lift := sin(PI * swing)
	var outward := signf(offset.x) * (0.128 if bear else 0.035) * lift * lift * smoothstep(0.0, 0.45, distance)
	target.x += cos(target.w) * outward
	target.z -= sin(target.w) * outward
	target.y += clearance * smoothstep(0.0, 0.40, distance) * lift * lift * (1.23 - 0.46 * swing)
	return target
