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
	var sleep := false
	var drinking := false
	var reverse_step := 0.0
	const SEGMENTS := 24
	var distances := PackedFloat32Array()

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
			# Lead with a support step. Rotate more on the push off and
			# less as each new pair of feet takes the weight.
			var block := steps * u
			var transfer := u - 0.17 * sin(2.0 * TAU * block) / (2.0 * TAU * steps)
			var yaw := facing + arc * smoothstep(begin, 1.0, transfer)
			var pos := turn_at(yaw, smoothstep(0.0, 0.41, u))
			return Vector3(pos.x, pos.y, yaw)
		return path_point(parameter_at(progress(t - turn)))

	# Parameter speed on a Bezier is uneven, especially on the last bend
	# down to the pond. Budget some travel time for rotating the shoulders
	# so the outside feet still have time to land on a tight curve.
	func parameter_at(fraction: float) -> float:
		if distances.is_empty():
			var last := path_point(0.0)
			distances.append(0.0)
			for i in range(1, SEGMENTS + 1):
				var p := path_point(float(i) / SEGMENTS)
				var delta := Vector2(p.x - last.x, p.y - last.y)
				var rotation := angle_difference(last.z, p.z)
				distances.append(distances[-1] + sqrt(delta.length_squared() + 0.36 * rotation * rotation))
				last = p
		var d := fraction * distances[-1]
		var hi := clampi(distances.bsearch(d), 1, SEGMENTS)
		var within := (d - distances[hi - 1]) / maxf(0.000001, distances[hi] - distances[hi - 1])
		return (hi - 1 + within) / SEGMENTS

	func path_point(u: float) -> Vector3:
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
var shelf_rock := Vector3.INF
var shoal: Shoal
var contacts := {}
# Resume the same route search across frames, preserving RNG order on seeks.
var candidate: Outing
var next_attempt := 0
var next_sample := 0
const LOOKAHEAD := 1.46
const PLAN_USEC := 480
const Needs := preload("res://world/wildlife/needs.gd")
var needs: Needs
var intent: Needs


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
	if bear:
		var water := Vector2(1.31,-11.54)
		for rock in obstacles:
			if rock.x>water.x and Vector2(rock.x,rock.y).distance_squared_to(water)<Vector2(shelf_rock.x,shelf_rock.y).distance_squared_to(water):
				shelf_rock = rock
	if not bear:
		for bank in preload("res://world/habitats/habitats.gd").BANKS:
			obstacles.append(Vector3(bank.x, bank.y, 1.05))
	reset()


func reset() -> void:
	rng.seed = kind.hash() ^ variation
	if bear:
		if not shoal:
			shoal = Shoal.new(variation)
		shoal.seed_value = variation
	# Pick a patch inside this animal's habitat. The first trip is planned
	# after the senses have sampled the live scene, just like later trips.
	var low := Vector2(-2.39,-12.26) if bear else Vector2(-7.9,6.46)
	var high := Vector2(-1.43,-11.74) if bear else Vector2(-5.93,8.46)
	if kind=="Doe":
		low = Vector2(-2.56,6.17)
		high = Vector2(4.76,8.04)
	var start := (low+high)*0.5
	var yaw := rng.randf_range(1.22,1.82)
	for i in 14:
		var p := Vector2(rng.randf_range(low.x,high.x),rng.randf_range(low.y,high.y))
		if passable(p,0.034) and footing(p,yaw,0.05) and (bear or room_to_turn(p)):
			start = p
			break
	relocate(start,yaw,0.)


func relocate(start: Vector2,yaw: float,clock: float) -> void:
	outings.clear()
	intent = null
	contacts.clear()
	candidate = null
	next_attempt = 0
	next_sample = 0
	var first := Outing.new()
	first.origin = start
	first.goal = start
	first.control = start
	first.departure = start
	first.facing = yaw
	first.start = clock
	first.pause = rng.randf_range(1.62,3.15)
	first.alert = bear
	outings.append(first)


# A shelf is a destination, not a stored approach. Aim the final stride
# at the observed fish, and bend the walk around any intervening rock.
func approach_bank(leg: Outing, last: Outing, cast: bool) -> bool:
	var bank := intent.water if intent else Vector2(1.31,-11.54)
	var x := clampf(lerpf(1.31,bank.x,0.35)+rng.randf_range(-0.21,0.21),0.95,1.54)
	leg.goal = Vector2(x,clampf(bank.y+rng.randf_range(-0.09,0.05),-11.71,-11.48))
	var toward := leg.goal-leg.origin
	if toward.length()<1.7:
		return false
	var flow := clampf((bank.x-x)*0.41, -0.39,0.27)
	var yaw := rng.randf_range(0.03,0.45)+flow
	var aim := Vector2(sin(yaw),cos(yaw))
	var initial := atan2(toward.x,toward.y)
	if leg.origin.x<bank.x:
		initial += rng.randf_range(0.05,0.38)
		leg.approach = leg.goal-aim*rng.randf_range(0.57,1.11)
	else:
		# Clearance follows the dry side of the boulder beside the shelf.
		var rock := shelf_rock
		var depth := rock.y-rock.z-1.47
		initial = atan2(-0.48*toward.length(),depth-leg.origin.y+rng.randf_range(-0.55,0.83))
		leg.approach = leg.goal-aim*clampf((leg.goal.y-depth)/aim.y,2.1,3.5)
	leg.arc = angle_difference(leg.facing,initial)
	leg.radius = signf(leg.arc)*rng.randf_range(0.05,0.28) if last.travel>0. else 0.
	leg.departure = leg.turn_at(initial)
	leg.control = leg.departure+Vector2(sin(initial),cos(initial))*toward.length()*rng.randf_range(0.34,0.58)
	leg.steps = ceilf(absf(leg.arc)/1.05)
	leg.turn = leg.steps*1.02
	leg.fishing = cast
	leg.drinking = not cast
	leg.pause = rng.randf_range(10.3,17.8) if cast else rng.randf_range(3.6,6.4)
	return passable(leg.goal,0.026) and footing(leg.goal,yaw,0.04)


func leave_bank(leg: Outing) -> bool:
	var restful := intent and intent.action in ["rest","shade","shelter"]
	var shade := intent.home if intent else Vector2(7.72,-11.37)
	var area := Vector2(0.65,0.61) if restful else Vector2(1.98,1.6)
	leg.goal = shade+Vector2(rng.randf_range(-area.x,area.x),rng.randf_range(-area.y,area.y))
	if not passable(leg.goal,0.16) or not room_to_turn(leg.goal):
		return false
	var yaw := rng.randf_range(2.14,2.73)
	leg.arc = angle_difference(leg.facing,yaw)
	leg.radius = rng.randf_range(0.32,0.56)
	leg.reverse_step = rng.randf_range(0.59,0.84)
	leg.steps = ceilf(absf(leg.arc)/0.81)+1.
	leg.turn = 1.05*leg.steps
	leg.departure = leg.turn_at(yaw)
	var bend := (leg.departure.y-shelf_rock.y+shelf_rock.z+1.91)/maxf(0.24,-cos(yaw))
	leg.control = leg.departure+Vector2(sin(yaw),cos(yaw))*clampf(bend,2.8,4.2)
	leg.sleep = intent and intent.meals>=2
	leg.alert = not leg.sleep
	leg.pause = rng.randf_range(19.,26.) if leg.sleep else rng.randf_range(1.86,4.36)
	return true


func match_stride(leg: Outing) -> void:
	leg.parameter_at(0.)
	var length := leg.distances[-1]
	leg.strides = maxf(2.,roundf(length/1.22))
	leg.travel = maxf(leg.strides*rng.randf_range(1.16,1.42),RAMP+length/1.58)


func propose(other: Outing, deadline: int) -> Outing:
	var last := outings.back() as Outing
	var leg := Outing.new()
	leg.origin = last.goal
	leg.facing = last.sample(last.finish()).z
	leg.start = last.finish()
	leg.base = last.cycles()
	var leaving := bear and last.goal.distance_to(Vector2(1.31,-11.54))<1.55
	var pursuing := bear and shoal.enabled and intent and intent.hunger>0.23 and intent.action=="feed" and intent.attraction>0.04
	var thirsty := bear and intent and intent.action=="drink"
	# Try several approach bearings, sharing the terrain budget with the
	# rest of the planner. If the shoreline is blocked, explore another patch.
	if bear and (leaving or pursuing or thirsty) and next_attempt<32:
		while next_attempt<32:
			if deadline and Time.get_ticks_usec()>=deadline:
				return null
			next_attempt += 1
			var feasible := leave_bank(leg) if leaving else approach_bank(leg,last,pursuing)
			if feasible:
				match_stride(leg)
				return leg
		leg = Outing.new()
		leg.origin = last.goal
		leg.facing = last.sample(last.finish()).z
		leg.start = last.finish()
		leg.base = last.cycles()
	# Prefer a few forward choices before considering the full circle.
	for attempt in range(next_attempt, 120):
		if deadline and Time.get_ticks_usec() >= deadline:
			return null
		next_attempt = attempt + 1
		var angle := 1.24 if attempt < 5 else PI
		leg.arc = rng.randf_range(-angle, angle)
		var aim := Vector2.INF
		if intent:
			aim = intent.destination()
			if intent.action=="sun":
				aim = Vector2(4.4,-9.7) if bear else Vector2(-3.4,7.66)
			if intent.action=="follow" or (bear and thirsty):
				aim = Vector2.INF
			if leg.origin.distance_squared_to(aim)<2.2:
				aim = Vector2.INF
		var directed := aim!=Vector2.INF and attempt<22
		if directed:
			var vector := aim-leg.origin
			leg.arc = angle_difference(leg.facing,atan2(vector.x,vector.y))+rng.randf_range(-0.28,0.28)
		elif pursuing and attempt < 48:
			var scent := intent.water-leg.origin
			leg.arc = angle_difference(leg.facing, atan2(scent.x, scent.y))+rng.randf_range(-0.6,0.6)
		if intent and intent.companion!=Vector2.INF and not directed and attempt < (12 if intent.action=="follow" else 5):
			# Sometimes follow a few strides behind. If the other deer
			# crosses our path, the clearance check sends us off to forage instead.
			var toward := intent.companion+intent.companion_speed*0.72-leg.origin
			var along := intent.companion_speed.normalized() if intent.companion_speed.length()>0.12 else toward.normalized()
			var side := signf(along.cross(-toward))
			var alongside := along.rotated(PI * 0.5) * side
			var offset := alongside * 3.65 - along * 1.6
			var beside := toward + offset * (1.0 - smoothstep(4.2, 10.0, toward.length()))
			leg.arc = angle_difference(leg.facing, atan2(beside.x, beside.y)) + rng.randf_range(-0.4, 0.4)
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
		if directed:
			leg.goal = aim + Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(0.,0.45)
			distance = leg.departure.distance_to(leg.goal)
			if distance<1.25:
				continue
			leg.control = leg.departure+direction*distance*0.46
		if intent and attempt<13 and intent.action=="explore":
			if leg.start-intent.reached.get(Vector2i(leg.goal.round()),-100.)<36.:
				continue
		if not passable(leg.goal, 0.34 if attempt < 42 else 0.12):
			continue
		leg.steps = ceilf(absf(leg.arc) / 1.03)
		leg.turn = leg.steps * (1.22 if bear else 0.96)
		var stride := 1.36 if bear else (1.08 if kind == "Buck" else 0.97)
		leg.strides = roundf(distance / stride + 0.45)
		var cadence := rng.randf_range(1.15, 1.51) if bear else rng.randf_range(0.78, 1.02)
		if other:
			var gap := leg.origin.distance_to(other.goal)
			# Make up ground if the other deer would get too far ahead.
			cadence *= lerpf(1.06, 0.90, smoothstep(4.1, 9.1, gap))
		# A short two-stride curve still needs room to accelerate and brake.
		leg.travel = maxf(leg.strides * cadence,RAMP+distance/1.82)
		leg.alert = rng.randf() < 0.40
		leg.sleep = directed and bear and intent.action=="rest"
		leg.drinking = directed and intent.action=="drink"
		if intent and (intent.action=="feed" or leg.drinking):
			leg.alert = false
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
		if leg.sleep:
			leg.pause = 21.
		elif directed and intent.action in ["rest","shade","shelter"]:
			leg.pause = rng.randf_range(7.5,11.4)
		# The shallow camera compresses depth. Prefer stops side by side,
		# but never forbid walking behind a companion to reach open ground.
		if other and attempt < 36:
			var arrival := leg.finish() - leg.pause
			var companion := other.sample(arrival)
			if absf(companion.x - leg.goal.x) < 2.62:
				continue
		if can_stop(leg, other):
			return leg
	# If boxed in, stay alert and look for a new opening after a short wait.
	next_attempt = 0
	leg.departure = leg.origin
	leg.goal = leg.origin
	leg.control = leg.origin
	leg.steps = 0.0
	leg.turn = 0.0
	leg.strides = 0.0
	leg.travel = 0.0
	leg.pause = 2.0
	leg.sleep = false
	leg.drinking = false
	leg.alert = true
	return leg


func grazed(point: Vector2, when: float) -> bool:
	for stop in outings:
		if not stop.alert and when - stop.finish() < 43.0 and stop.goal.distance_squared_to(point) < 2.4 * 2.4:
			return true
	return false


func passable(p: Vector2, margin := 0.0) -> bool:
	if kind=="Elk":
		if p.x < -2.0+margin or p.x > 14.0-margin or p.y < -22.7+margin or p.y > -10.6-margin:
			return false
	elif bear:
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


func can_stop(leg: Outing, companion: Outing) -> bool:
	if companion:
		var near := companion.sample(leg.finish())
		if leg.goal.distance_squared_to(Vector2(near.x, near.y)) < HERD_SPACE * HERD_SPACE:
			return false
	return room_to_turn(leg.goal)


func clear_step(leg: Outing, companion: Outing, t: float) -> bool:
	var p := leg.sample(t)
	var spot := Vector2(p.x, p.y)
	if companion:
		var other := companion.sample(t)
		if spot.distance_squared_to(Vector2(other.x, other.y)) < HERD_SPACE * HERD_SPACE:
			return false
	if t > leg.finish() - leg.pause:
		return true
	return passable(spot, 0.015) and footing(spot, p.z, 0.037)


func extend(other: Outing, deadline := 0) -> void:
	# A search may span several frames. Keep one observation for all its
	# alternatives so a faster monitor cannot change the decision midway.
	if not intent and needs:
		intent = Needs.new(needs.species,variation)
		intent.home = needs.home
		intent.water = needs.water
		intent.hunger = needs.hunger
		intent.action = needs.action
		intent.meals = needs.meals
		intent.attraction = needs.attraction
		intent.companion = needs.companion
		intent.companion_speed = needs.companion_speed
		intent.reached = needs.reached.duplicate()
	while true:
		if not candidate:
			candidate = propose(other, deadline)
			if not candidate:
				return
			next_sample = 0
		# Test every new curve, including the fishing approach and backstep.
		if next_attempt > 0:
			var duration := candidate.turn + candidate.travel
			if other:
				duration = maxf(duration, minf(candidate.finish(),other.finish()) - candidate.start)
			var samples := maxi(1,ceili(duration * 11.0))
			while next_sample <= samples:
				if deadline and Time.get_ticks_usec() >= deadline:
					return
				# Reject a blocked middle or endpoint before spending the
				# budget sampling the unobstructed start of a curve.
				var index := next_sample
				var middle := samples/2
				if next_sample==0:
					index = middle
				elif next_sample==middle:
					index = 0
				var t := candidate.start + duration * index / samples
				if not clear_step(candidate, other, t):
					candidate = null
					break
				next_sample += 1
			if not candidate:
				continue
		outings.append(candidate)
		intent = null
		candidate = null
		next_attempt = 0
		if outings.size() > HISTORY:
			outings.pop_front()
		return


# Reserve the earliest departure first. A companion plans around that
# entire outing. One budget serves both deer, including simultaneous turns.
func plan_next(companion: RefCounted, deadline := 0) -> void:
	var ready := outings[-1].finish()
	var other_time: float = companion.outings[-1].finish() if companion else INF
	if other_time < ready or (other_time == ready and kind == "Buck"):
		companion.extend(outings[-1], deadline)
	else:
		extend(companion.outings[-1] if companion else null, deadline)


func prepare(time: float) -> void:
	var companion: RefCounted = herd.get_ref() if herd else null
	# A paw needs the next print up to 0.7 cycles before departure.
	# Long stationary poses have slower cycles, so start validation sooner.
	var first := outings[-1].finish()-outings[-1].pause*0.24
	if companion:
		first = minf(first, companion.outings[-1].finish()-companion.outings[-1].pause*0.24)
	if first < time + LOOKAHEAD:
		plan_next(companion, Time.get_ticks_usec() + PLAN_USEC)


func outing(value: float, by_stride := false) -> Outing:
	var companion: RefCounted = herd.get_ref() if herd else null
	if value < (outings[0].base if by_stride else outings[0].start) and outings[0].start > 0.0:
		reset()
		if companion:
			companion.reset()
	while value >= (outings[-1].cycles() if by_stride else outings[-1].finish()):
		# Large seeks finish any remaining checks synchronously.
		plan_next(companion)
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
	if t < leg.travel and leg.travel>0.:
		return leg.base + leg.steps + leg.strides * t / leg.travel
	return leg.cycles() - REST_CYCLES * (leg.finish() - time) / leg.pause


func time_at(n: float) -> float:
	var leg := outing(n, true)
	var u := n - leg.base
	if u < leg.steps and leg.steps > 0.0:
		return leg.start + leg.turn * u / leg.steps
	u -= leg.steps
	if u < leg.strides and leg.strides>0.:
		return leg.start + leg.turn + leg.travel * u / leg.strides
	return leg.finish() - leg.pause * (leg.cycles() - n) / REST_CYCLES


func print_at(n: float, offset: Vector2) -> Vector4:
	# One footprint is used throughout stance and on both sides of a
	# swing. Reuse it instead of sampling the same terrain each frame.
	var key := Vector3(offset.x,offset.y,snappedf(n,0.0001))
	if contacts.has(key):
		return contacts[key]
	var t := time_at(n)
	var leg := outing(t)
	var sample := leg.sample(t)
	# Broaden the base of support during a change of direction.
	var facing := pow(cos(sample.z), 4)
	if bear:
		offset.x *= 1.0 + 0.12 * facing
		if leg.turn > 0.0 and t < leg.start + leg.turn and offset.y < 0.0:
			var u := (t - leg.start) / leg.turn
			var backstep := smoothstep(0.12, 0.56, u) * (1.0 - smoothstep(0.89, 1.0, u))
			offset.x *= 1.0 + 0.28 * backstep
			offset.y -= 0.19 * signf(offset.x * leg.arc) * backstep
	else:
		# Reach into the final step and keep that same footprint
		# throughout the graze. The doe and buck lead with opposite feet.
		if not leg.alert and offset.y > 0.0:
			var lead_foot := 0.114 if kind == "Buck" else -0.152
			offset.y += signf(offset.x) * lead_foot * smoothstep(-0.69, 0.0, t - leg.start - leg.turn - leg.travel)
		# Place the forefeet just outside the hind tracks for the
		# crossing step so the two pairs don't stack in projection.
		offset.x *= 1.0 + (0.25 if offset.y > 0.0 else 0.06) * facing
		if leg.turn > 0.0 and t < leg.start + leg.turn:
			var arc := sin(PI * (t - leg.start) / leg.turn) ** 2
			var lead := signf(leg.arc) * arc * smoothstep(0.0, 1.4, absf(leg.arc))
			offset.x += (0.10 if offset.y > 0.0 else -0.046) * lead
			if offset.y < 0.0:
				offset.x *= 1.0 + 0.49 * absf(lead)
				offset.y -= 0.067 * signf(offset.x) * lead
	var p := Vector2(sample.x, sample.y) + offset.rotated(-sample.z)
	var result := Vector4(p.x, terrain.height_at(p.x, p.y), p.y, sample.z)
	if contacts.size()>=48:
		contacts.clear()
	contacts[key] = result
	return result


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
	var sweep := swing - (0.019 if bear else 0.014) * sin(PI * swing)
	var target := planted.lerp(next, smoothstep(0.0, 1.0, sweep))
	target.w = lerp_angle(planted.w, next.w, smoothstep(0.0, 1.0, swing))
	var distance := Vector2(planted.x - next.x, planted.z - next.z).length()
	var lift := sin(PI * swing)
	var outward := signf(offset.x) * (0.055 if bear else 0.024) * lift * lift * smoothstep(0.0, 0.45, distance)
	target.x += cos(target.w) * outward
	target.z -= sin(target.w) * outward
	# Lift early to clear the ground, then reach forward on a flatter
	# trajectory. Both vertical velocity and forward velocity end at zero.
	var arc := 1.0 - pow(2.0 * swing - 1.0, 2)
	if bear and offset.y < 0.0:
		# Clear the other hock when changing heading on a short step.
		var change := absf(angle_difference(planted.w, next.w))
		clearance += 0.060 * smoothstep(0.13, 0.59, change)
	target.y += clearance * smoothstep(0.0, 0.48, distance) * arc * arc * (1.24 - 0.48 * swing)
	return target
