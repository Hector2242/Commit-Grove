extends RefCounted
## One animal on the ground: where it stands, how it gets about, and where each foot is. Its mind
## (mind.gd) hands it a place to go and a posture to take. It finds the way, keeps clear of every
## other body, leans into its turns, speeds up and brakes, and puts each foot down once and leaves
## it there until the next step. Everything runs on the frame's own time step, so it moves as
## smoothly as the screen can show it.
const Land := preload("res://world/wildlife/land.gd")

## width: which path map it fits. fore, aft, girth: the two circles that stand for its body, as
## meters ahead of and behind its middle and their radius. walk, trot, run: meters per second.
## stride: meters per walking stride, and leap: per bound. rank: who steps aside for whom.
const BUILDS := {
	"Bear": {width=2, fore=0.98, aft=0.62, girth=0.60, walk=0.92, trot=1.75, run=3.4, stride=1.38, leap=2.6, turn=0.95, rank=9, wades=true},
	"Elk": {width=1, fore=0.78, aft=0.60, girth=0.40, walk=0.98, trot=2.0, run=4.6, stride=1.34, leap=2.7, turn=1.05, rank=7, wades=true},
	"Stag": {width=1, fore=0.74, aft=0.57, girth=0.38, walk=0.80, trot=1.8, run=4.2, stride=1.26, leap=2.5, turn=0.95, rank=8, wades=false},
	"Buck": {width=1, fore=0.62, aft=0.50, girth=0.33, walk=0.88, trot=1.9, run=4.5, stride=1.10, leap=2.25, turn=1.2, rank=5, wades=false},
	"Doe": {width=1, fore=0.55, aft=0.44, girth=0.30, walk=0.84, trot=1.85, run=4.4, stride=0.98, leap=2.05, turn=1.25, rank=4, wades=false},
	"Calf": {width=0, fore=0.42, aft=0.34, girth=0.24, walk=0.90, trot=1.9, run=4.1, stride=0.78, leap=1.55, turn=1.6, rank=2, wades=false},
	"Fawn": {width=0, fore=0.35, aft=0.28, girth=0.20, walk=0.86, trot=1.8, run=4.0, stride=0.64, leap=1.30, turn=1.8, rank=1, wades=false},
	"Wolf": {width=1, fore=0.52, aft=0.44, girth=0.27, walk=1.05, trot=1.9, run=3.7, stride=1.03, leap=2.1, turn=1.7, rank=6, wades=false},
	"Raccoon": {width=0, fore=0.24, aft=0.24, girth=0.19, walk=0.62, trot=1.1, run=2.3, stride=0.62, leap=0.95, turn=2.3, rank=0, wades=true},
}

class Foot:
	var known := false
	var swinging := false
	var planted := Vector4.ZERO
	var from := Vector4.ZERO
	var target := Vector4.ZERO

var kind: String
var build: Dictionary
var fore: float
var aft: float
var girth: float
var rank: int
var size: float
var land: Land
var terrain: Node
var dice := RandomNumberGenerator.new()

var at := Vector2.ZERO
var yaw := 0.0
var speed := 0.0
var spin := 0.0
var velocity := Vector2.ZERO
## Strides so far. The legs, the spine and the clips all read this one number.
var n := 0.0
var rate := 0.0
var length := 1.0
## 0 to 1: how much of the pose is walking, stepping on the spot, and bounding.
var stride := 0.0
var stepping := 0.0
var bounding := 0.0
var feet: Array[Foot] = [Foot.new(), Foot.new(), Foot.new(), Foot.new()]

## The way it is following, and how fast it wants to go.
var path := PackedVector2Array()
var leg := 0
var pace := 0.0
var goal := Vector2.INF
## The way to face when it stands, or INF.
var facing := INF
var course := 0.0
var next_glance := 0.0
## Whoever is walking the same way at its side.
var beside: RefCounted
## 1 while its face is behind a trunk or in the leaves.
var screened := 0.0
var held := 0.0
## The least it has had left to go, and for how long it has not got nearer than that.
var nearest := INF
var astray := 0.0
## Whoever lies or stands so that the way leads through them.
var barred: RefCounted
## Having wandered about without getting nearer, it stands and looks before it tries again.
var baffled := -10.0
## Everybody else who takes up room, set by valley.gd.
var others: Array = [] # of creature.gd

## Where it looks, as a place on the ground, how hard, and the angle its head has reached.
var gaze := Vector2.INF
var interest := 0.0
var look := 0.0
var alert := 0.0
var wants_alert := 0.0
## A slow copy of the heading. The hips and the tail follow the shoulders through it.
var trailing := 0.0

## Postures. The mind sets the wish and the body gets there in its own time.
var wants_food := false
var drinking := false
## Where the grazing clip stands: 0 head up, 0.17 to 0.64 at the grass, 1 up again.
var bite := 0.0
var grazing_for := 0.0
var wants_bed := false
var bed := 0.0
var wants_sleep := false
var doze := 0.0
## For the bear: sniffing, sitting back, standing tall and rubbing against a trunk.
var wants_sniff := 0.0
var sniff := 0.0
var wants_seat := false
## Above 0 for a moment after somebody pushed it against something it cannot get past.
var cornered := 0.0
var seat := 0.0
var wants_height := false
var height := 0.0
var rubbing := 0.0
var wants_rub := false
## For the wolf: crouching and throwing the head back to howl.
var wants_crouch := 0.0
var crouch := 0.0
var wants_howl := 0.0
var howl := 0.0
## Antlers at work, a muzzle rubbed along a neck, the bounce of a youngster at play, and the bear
## busy with a fish.
var thrash := 0.0
var nuzzle := 0.0
var spring := 0.0
## The extra room it gives the herd on its way past, in meters. Only a wolf that is not hunting does.
var shy := 0.0
var striking := false
## Where the fish is that it strikes at.
var prey := Vector2.ZERO
var clock := 0.0


func _init(animal: String, scale: float, ground: Land, seed_value: int) -> void:
	kind = animal
	build = BUILDS[animal]
	fore = build.fore
	aft = build.aft
	girth = build.girth
	rank = build.rank
	size = scale
	land = ground
	terrain = ground.terrain
	dice.seed = seed_value ^ animal.hash()
	n = dice.randf() * 10.0
	length = build.stride


func place(spot: Vector2, heading: float) -> void:
	at = spot
	yaw = heading
	course = heading
	trailing = heading
	speed = 0.0
	spin = 0.0
	velocity = Vector2.ZERO
	halt()
	for foot in feet:
		foot.known = false
		foot.swinging = false


func forward() -> Vector2:
	return Vector2(sin(yaw), cos(yaw))


func halt() -> void:
	path = PackedVector2Array()
	leg = 0
	goal = Vector2.INF
	held = 0.0


func travelling() -> bool:
	return not path.is_empty()


## Sets out for a place. Returns false if there is no way there. `squeeze` is for someone with its back
## to the wall, who has to take the narrow strip the bear leaves it.
func go(to: Vector2, at_pace: float, around := true, direct := false, squeeze := false) -> bool:
	pace = at_pace
	var bodies: Array[Vector3] = []
	if around:
		for other in others:
			# The bear walks round the herd as it would round a thicket, and the herd round the bear.
			var room := 0.5
			if kind == "Bear" and other.rank > 0:
				room = 4.8
			elif kind != "Bear" and other.kind == "Bear":
				room = 3.0 if not squeeze else 1.7
			if kind == "Wolf" and other.rank > 0 and other.kind != "Bear":
				room = maxf(room, shy)
			# From close by it takes what room there is.
			room = clampf(at.distance_to(other.at) - other.girth - girth - 0.4, 0.5, room)
			if other.speed < 0.25 or room > 1.0:
				var ahead: Vector2 = other.forward()
				var front: Vector2 = other.at + ahead * other.fore
				var back: Vector2 = other.at - ahead * other.aft
				# Do not plan around someone it is already touching or wants to reach.
				if front.distance_to(to) > 0.8 and back.distance_to(to) > 0.8:
					bodies.append(Vector3(front.x, front.y, other.girth + room))
					bodies.append(Vector3(back.x, back.y, other.girth + room))
	var found := PackedVector2Array()
	if around and not direct and at_pace < build.trot and at.distance_to(to) > 5.0 and dice.randf() < 0.75:
		found = roundabout(to, bodies)
	if found.size() < 2:
		found = land.way(at, to, build.width, build.wades, bodies)
	if found.size() < 2:
		return false
	barred = across(found) if around else null
	if barred and (barred.rank >= rank or kind == "Wolf"):
		return false
	path = found
	leg = 1
	goal = found[found.size() - 1]
	held = 0.0
	nearest = INF
	astray = 0.0
	return goal.distance_to(to) < 1.3


## Who lies or stands across this way, if anybody does.
func across(points: PackedVector2Array) -> RefCounted:
	for other in others:
		if other.speed > 0.2:
			continue
		for end: float in [other.fore, 0.0, -other.aft]:
			var spot: Vector2 = other.at + other.forward() * end
			# Whom it touches already, or wants to join, is not in its way.
			var room := minf(points[0].distance_to(spot), points[points.size() - 1].distance_to(spot)) - 0.08
			room = minf(room, other.girth + girth + 0.16)
			for i in range(1, points.size()):
				if Geometry2D.get_closest_point_to_segment(spot, points[i - 1], points[i]).distance_to(spot) < room:
					return other
	return null


## Nobody in no hurry takes the same line twice. It swings out to one side of the shortest way, past
## something it has not looked at for a while.
func roundabout(to: Vector2, bodies: Array[Vector3]) -> PackedVector2Array:
	var along := to - at
	for attempt in 4:
		var aside := dice.randf_range(0.16, 0.42 if rank > 0 or kind == "Bear" else 0.60) * (1.0 if dice.randf() < 0.5 else -1.0)
		var via := at + along * dice.randf_range(0.30, 0.70) + along.orthogonal() * aside
		if not land.fits(via, Land.WIDTHS[build.width] + 0.3) or land.on_stage(via) < 0.35:
			continue
		if bodies.any(func(body: Vector3) -> bool: return via.distance_to(Vector2(body.x, body.y)) < body.z + girth):
			continue
		var out := land.way(at, via, build.width, build.wades, bodies)
		var on := land.way(via, to, build.width, build.wades, bodies)
		if out.size() < 2 or on.size() < 2:
			continue
		out.append_array(on.slice(1))
		var length_of := 0.0
		for i in range(1, out.size()):
			length_of += out[i - 1].distance_to(out[i])
		if length_of < 1.7 * along.length():
			return out
	return PackedVector2Array()


func left_to_go() -> float:
	if path.is_empty():
		return 0.0
	var total := at.distance_to(path[leg])
	for i in range(leg, path.size() - 1):
		total += path[i].distance_to(path[i + 1])
	return total


func advance(dt: float) -> void:
	clock += dt
	drive(dt)
	step_clock(dt)
	hold_posture(dt)


func drive(dt: float) -> void:
	var wish := 0.0
	var want := yaw
	var lying := bed > 0.04
	if travelling() and not lying:
		while leg < path.size() - 1 and (at.distance_to(path[leg]) < 0.45 or (path[leg] - at).dot(path[leg + 1] - path[leg]) < 0.0 and at.distance_to(path[leg]) < 1.0):
			leg += 1
		var ahead := look_ahead(maxf(0.75, speed * 0.85))
		want = atan2(ahead.x - at.x, ahead.y - at.y)
		var left := left_to_go()
		var brake := 0.85 if pace < 2.2 else 3.4
		wish = minf(pace, sqrt(2.0 * brake * maxf(0.0, left - 0.03)))
		if left < 0.10 or (leg == path.size() - 1 and left < 0.34 and speed < 0.16):
			halt()
			wish = 0.0
		else:
			if clock >= next_glance:
				next_glance = clock + 0.11 + 0.03 * dice.randf()
				course = pick_course(want, wish)
				beside = companion()
				var face := land.cell(at + forward() * fore * 1.45)
				screened = 1.0 - land.open[face.y * land.columns + face.x]
			wish *= clearance(course, wish)
			if pace < build.trot:
				# Nothing keeps it behind a tree. It steps out on the other side a little sooner.
				wish *= 1.0 + 0.5 * screened
			if beside and pace < build.trot and rank <= beside.rank:
				# Two in line with the viewer are one animal with two heads. The lighter one drops back.
				var depth := Land.EYE.z - at.y
				var apart := absf(at.x / depth - beside.at.x / (Land.EYE.z - beside.at.y)) * depth
				var ahead_of: float = (at - beside.at).dot(beside.forward())
				wish *= lerpf(1.14 if ahead_of > 0.8 else 0.62, 1.0, smoothstep(1.5, 2.7, apart))
			if wish < 0.12 and speed < 0.12:
				held += dt
			else:
				held = maxf(0.0, held - dt * 2.0)
			# Walking without getting any nearer means going round in circles.
			if left < nearest - 0.12:
				nearest = left
				astray = 0.0
			else:
				astray += dt
				if astray > 2.2:
					held = 2.0
					astray = 0.0
					nearest = INF
					if pace < build.trot:
						baffled = clock + dice.randf_range(0.9, 1.9)
			if clock < baffled:
				wish = 0.0
	elif is_finite(facing) and not lying:
		want = facing
		course = facing
	else:
		course = yaw
	var error := angle_difference(yaw, course)
	# It turns with its feet, never on a pivot: tight bends are walked slowly, wide ones taken in stride.
	wish *= smoothstep(1.75, 0.55, absf(error)) if speed > 0.25 else smoothstep(1.25, 0.45, absf(error))
	var quick: float = build.turn * lerpf(1.0, 1.75, smoothstep(1.2, 3.0, speed))
	if travelling() and leg == path.size() - 1:
		# Slow enough that the last bend fits into what is left of the way.
		var last := at.distance_to(goal)
		wish = minf(wish, maxf(0.10, 0.62 * quick * last / maxf(0.12, 2.0 * absf(sin(minf(absf(error), PI * 0.5))))))
	var turn_goal := clampf(error * 2.4, -quick, quick) if absf(error) > 0.035 else 0.0
	if lying:
		turn_goal = 0.0
		wish = 0.0
	spin = move_toward(spin, turn_goal, dt * (3.4 if speed < 1.5 else 7.0))
	yaw = wrapf(yaw + spin * dt, -PI, PI)
	var gain := (0.95 if wish > speed else 1.15) if pace < 2.2 else (4.6 if wish > speed else 4.2)
	speed = move_toward(speed, wish, dt * gain)
	velocity = forward() * speed
	step_to(at + velocity * dt)
	keep_apart(dt)
	trailing += angle_difference(trailing, yaw) * (1.0 - exp(-dt / 0.42))


## A point on the path a little way ahead. Steering at it rounds off the corners.
func look_ahead(reach: float) -> Vector2:
	var from := at
	for i in range(leg, path.size()):
		var gap := from.distance_to(path[i])
		if gap >= reach:
			return from.lerp(path[i], reach / gap)
		reach -= gap
		from = path[i]
	return path[path.size() - 1]


## Weighs headings on both sides of the one it wants against the ground and against where every
## other body is about to be.
func pick_course(want: float, wish: float) -> float:
	var best := want
	var least := INF
	# The way there is known to be good, however tight the place itself is.
	var closing := leg == path.size() - 1 and at.distance_to(goal) < 2.4
	for turn: float in [0.0, 0.22, -0.22, 0.46, -0.46, 0.75, -0.75, 1.1, -1.1, 1.55, -1.55, 2.1, -2.1]:
		var heading := want + turn
		var cost := absf(turn) * 0.95 + absf(angle_difference(yaw, heading)) * 0.16 + absf(angle_difference(course, heading)) * 0.22
		var way := Vector2(sin(heading), cos(heading))
		var width: float = Land.WIDTHS[build.width] * 0.85
		for reach: float in [0.55, 1.1, 1.8]:
			if closing and turn == 0.0:
				break
			var space := land.room_at(at + way * reach, build.wades)
			if space < width:
				cost += (width - space) / width * 5.5 / (0.6 + reach)
			for den: Vector2 in Land.Burrows.DENS:
				cost += 1.5 * (1.0 - smoothstep(0.30, 0.62, (at + way * reach).distance_to(den)))
		cost += crowding(way, maxf(wish, 0.55))
		if cost < least:
			least = cost
			best = heading
	return wrapf(best, -PI, PI)


## How close this heading would bring it to the others over the next seconds.
func crowding(way: Vector2, pace_there: float) -> float:
	var cost := 0.0
	for other in others:
		var far: float = at.distance_to(other.at)
		if far > 6.5 + pace_there:
			continue
		var gives: float = 1.0 if other.rank >= rank or other.speed < 0.2 else 0.45
		var ahead: Vector2 = other.forward()
		if goal.is_finite() and other.speed < 0.3 and at.distance_to(goal) < 3.5 and goal.distance_to(other.at) < other.fore + other.girth + 1.2:
			# It is on its way to that one's side. Shying away from it now would mean dancing around it.
			gives *= 0.14
		for time: float in [0.35, 0.8, 1.4, 2.1, 2.9]:
			var me := at + way * pace_there * time
			var nose := me + way * fore
			var them: Vector2 = other.at + other.velocity * time
			var gap := INF
			for end: float in [other.fore, 0.0, -other.aft]:
				var spot := them + ahead * end
				gap = minf(gap, minf(me.distance_to(spot), nose.distance_to(spot)))
			gap -= girth + other.girth
			if (kind == "Bear") != (other.kind == "Bear"):
				# Nobody brushes past a bear, and he does not care to be brushed past.
				cost += maxf(gives, 0.7) * 2.9 * (1.0 - smoothstep(0.7, 2.7, gap)) / (0.45 + time)
			else:
				cost += gives * 2.9 * (1.0 - smoothstep(0.15, 1.25, gap)) / (0.45 + time)
	return cost


## Whoever walks the same way close by, if anybody does.
func companion() -> RefCounted:
	if speed < 0.25:
		return null
	for other in others:
		if other.rank > 0 and other.speed > 0.25 and at.distance_to(other.at) < 4.4 and forward().dot(other.forward()) > 0.72:
			return other
	return null


## 1 with a free way ahead, down to 0 when someone is right there and has the right of way.
func clearance(heading: float, wish: float) -> float:
	var way := Vector2(sin(heading), cos(heading))
	var free := 1.0
	for other in others:
		if at.distance_to(other.at) > 4.0 + wish:
			continue
		var ahead: Vector2 = other.forward()
		var yields: bool = other.rank >= rank or other.speed < 0.2
		if kind == "Bear" and other.rank > 0 and wish < build.trot:
			# He takes his time while somebody is still getting out of his way. Not when he charges.
			for end: float in [other.fore, -other.aft]:
				var spot: Vector2 = other.at + ahead * end
				if (spot - at).normalized().dot(way) > 0.35:
					free = minf(free, maxf(0.16, smoothstep(0.9, 2.6, (at + way * fore).distance_to(spot) - girth - other.girth)))
		if not yields and held < 1.0:
			continue
		for time: float in [0.15, 0.55, 1.0]:
			var nose := at + way * (fore + maxf(wish, 0.4) * time)
			for end: float in [other.fore, -other.aft]:
				var spot: Vector2 = other.at + other.velocity * time + ahead * end
				var gap: float = nose.distance_to(spot) - girth - other.girth
				if (spot - at).dot(way) > 0.0:
					free = minf(free, smoothstep(0.10, 0.72, gap + time * 0.14))
	return free


## Two bodies never share a place. The lighter one is eased aside long before they could.
func keep_apart(dt: float) -> void:
	cornered = maxf(0.0, cornered - dt)
	for other in others:
		if at.distance_squared_to(other.at) > 16.0:
			continue
		var share := 0.5
		if other.bed > 0.3 or other.speed < 0.05 and speed > 0.05 or other.rank > rank:
			share = 1.0
		elif bed > 0.3 or other.rank < rank:
			share = 0.0 if other.cornered <= 0.0 or bed > 0.3 else 0.8
		if share <= 0.0:
			continue
		var push := Vector2.ZERO
		for mine: float in [fore, 0.0, -aft]:
			for theirs: float in [other.fore, 0.0, -other.aft]:
				var a := at + forward() * mine
				var b: Vector2 = other.at + other.forward() * theirs
				var gap: float = a.distance_to(b) - girth - other.girth - 0.06
				if gap < 0.0:
					push += (a - b).normalized() * -gap
		if push != Vector2.ZERO:
			# About as fast as the two of them can run into each other, but never a jerk.
			var from := at
			var wish := (push * share).limit_length(dt * clampf(speed + other.speed, 1.6, 5.2))
			step_to(at + wish)
			if at.distance_to(from) < 0.3 * wish.length():
				# Its back is to a rock or to the water. Then the bigger one has to give way.
				cornered = 0.4


## However it is pushed or hunted, it never ends up in a boulder or in deep water. If the straight
## way is closed it slides along the edge, and if that is closed too it stops.
func step_to(p: Vector2) -> void:
	if stands(p):
		at = p
		return
	var way := p - at
	for side: float in [0.6, -0.6, 1.2, -1.2]:
		var along := at + way.rotated(side) * cos(side)
		if stands(along):
			at = along
			return
	speed *= 0.6


func stands(p: Vector2) -> bool:
	var need := float(Land.WIDTHS[0]) * 0.8
	var there := land.room_at(p, build.wades)
	if there < 0.75:
		# The grid is too coarse to tell how near a flank comes to a stone.
		for solid in land.solids:
			var middle := Vector2(solid.x, solid.y)
			var gap := p.distance_to(middle)
			if gap < solid.z + 0.10 + 0.25 * girth and gap < at.distance_to(middle):
				return false
	# Out of a tight spot it may only move toward more room.
	return there >= need or there >= land.room_at(at, build.wades) - 0.001 and not land.fits(at, need, build.wades)


func step_clock(dt: float) -> void:
	bounding = move_toward(bounding, smoothstep(1.9, 2.7, speed), dt * 2.6)
	# In a hurry it takes quicker steps, not longer ones than its legs are made for.
	var walked: float = build.stride * (0.56 + 0.44 * minf(speed / build.walk, 1.45))
	length = lerpf(walked, build.leap * (0.62 + 0.38 * minf(1.0, speed / build.run)), bounding)
	var wanted := speed / length
	# Round a tight bend the steps get shorter, or the hoof on the outside would be left behind.
	wanted *= 1.0 + 0.24 * smoothstep(0.5, 1.2, absf(spin)) * smoothstep(0.2, 0.6, speed) * (1.0 - bounding)
	if beside and speed > 0.3:
		# Two that walk side by side are not on parade. Whoever is a little ahead in its stride stays ahead.
		var lead := fposmod(n - beside.n + 0.5, 1.0) - 0.5
		wanted *= 1.0 + 0.11 * (1.0 if lead >= 0.0 else -1.0) * (1.0 - smoothstep(0.16, 0.34, absf(lead))) * (1.0 - bounding)
	# Turning on the spot and shuffling into a comfortable stance take steps too.
	if speed < 0.3 and bed <= 0.02:
		wanted = maxf(wanted, smoothstep(0.06, 0.55, absf(spin)) * 0.98)
		if out_of_place():
			wanted = maxf(wanted, 0.92 if speed < 0.12 else 0.0)
	rate = move_toward(rate, wanted, dt * (3.5 if wanted > rate else 5.0))
	if speed > 0.3:
		rate = wanted
	n += rate * dt
	stride += (smoothstep(0.04, 0.42 * float(build.walk), speed) - stride) * (1.0 - exp(-dt * 7.0))
	stepping += ((smoothstep(0.1, 0.7, rate) if speed < 0.2 else 0.0) - stepping) * (1.0 - exp(-dt * 6.0))


func out_of_place() -> bool:
	for foot in feet:
		if foot.known and foot.swinging and Vector2(foot.from.x - foot.target.x, foot.from.z - foot.target.z).length() > 0.05 * size / 0.42:
			return true
		if foot.known and not foot.swinging and Vector2(foot.planted.x - foot.target.x, foot.planted.z - foot.target.z).length() > 0.13 * size / 0.42:
			return true
	return false


## Where a foot will carry the body, `cycles` strides from now.
func landing(offset: Vector2, cycles: float) -> Vector4:
	var time := minf(cycles / maxf(rate, 0.5), 1.3)
	var travel := speed * time
	if path.is_empty() or pace < 2.2:
		# Braking, it will not get as far as its speed suggests.
		travel = minf(travel, maxf(left_to_go(), speed * speed / 2.3))
	var turn := clampf(spin * time, -0.75, 0.75)
	if absf(spin) < 0.05 or speed < 0.05 and is_finite(facing):
		turn = clampf(turn, -absf(angle_difference(yaw, course)), absf(angle_difference(yaw, course)))
	var heading := yaw + turn
	var middle := at + Vector2(sin(yaw + turn * 0.5), cos(yaw + turn * 0.5)) * travel
	# A wider stance when it stands square to the viewer, or the legs would hide each other.
	var square := pow(cos(heading), 4)
	offset.x *= 1.0 + (0.20 if offset.y > 0.0 else 0.06) * square
	var p := middle + offset.rotated(-heading)
	for den: Vector2 in Land.Burrows.DENS:
		# Whatever way it came, no hoof comes down in the hole.
		var off := p - den
		if off.length_squared() < 0.1156:
			p = den + (off.normalized() if off.length_squared() > 0.0001 else Vector2.RIGHT) * 0.34
		if off.length_squared() < 1.4:
			# Nor on a toadstool.
			for stool in Land.Burrows.toadstools(den):
				var beside := p - stool
				if beside.length_squared() < 0.0144:
					p = stool + (beside.normalized() if beside.length_squared() > 0.0001 else Vector2.RIGHT) * 0.12
	return Vector4(p.x, terrain.height_at(p.x, p.y), p.y, heading)


## One foot, as x, y, z and its heading. It stays where it was put until its turn comes, then
## swings to where the body will need it next.
func foot(cycle: float, offset: Vector2, lag: float, duty: float, clearance_height: float) -> Vector4:
	var one: Foot = feet[(0 if offset.x > 0.0 else 1) + (0 if offset.y > 0.0 else 2)]
	var phase := fposmod(cycle - lag, 1.0)
	if not one.known:
		one.known = true
		one.planted = landing(offset, 0.0)
		one.from = one.planted
		one.target = one.planted
	if phase <= duty:
		if one.swinging:
			one.swinging = false
			one.planted = one.target
		else:
			# Remember where it would rather stand, for out_of_place().
			var rest := landing(offset, 0.0)
			one.target = rest if speed < 0.05 else one.planted
			# Between two gaits a foot can be down longer than the stride allows for. It comes along then,
			# or the leg would be drawn out behind like a rope.
			var behind := Vector2(one.planted.x - rest.x, one.planted.z - rest.z)
			var most := 0.62 * duty * length + 0.07 * size / 0.42
			if behind.length() > most:
				behind = behind.limit_length(most)
				one.planted.x = rest.x + behind.x
				one.planted.z = rest.z + behind.y
				one.planted.y = terrain.height_at(one.planted.x, one.planted.z)
		return one.planted
	if not one.swinging:
		one.swinging = true
		one.from = one.planted
	var swing := (phase - duty) / (1.0 - duty)
	one.target = landing(offset, (1.0 - swing) * (1.0 - duty) + duty * 0.5 * smoothstep(0.03, 0.3, speed))
	var sweep := swing - 0.015 * sin(PI * swing)
	var spot := one.from.lerp(one.target, smoothstep(0.0, 1.0, sweep))
	spot.w = lerp_angle(one.from.w, one.target.w, smoothstep(0.0, 1.0, swing))
	var distance := Vector2(one.from.x - one.target.x, one.from.z - one.target.z).length()
	var lift := sin(PI * swing)
	var outward := signf(offset.x) * (0.05 if kind == "Bear" else 0.022) * lift * lift * smoothstep(0.0, 0.45, distance)
	spot.x += cos(spot.w) * outward
	spot.z -= sin(spot.w) * outward
	# Lift early to clear the ground, then reach forward on a flatter arc.
	var arc := 1.0 - pow(2.0 * swing - 1.0, 2)
	var ground: float = maxf(terrain.height_at(spot.x, spot.z), minf(one.from.y, one.target.y))
	spot.y = maxf(spot.y, ground) + clearance_height * smoothstep(0.0, 0.40, distance / (size / 0.42)) * arc * arc * (1.24 - 0.48 * swing)
	return spot


## How far a playful bounce lifts it clear of the ground, hooves and all.
func hang() -> float:
	if spring <= 0.0:
		return 0.0
	return size / 0.42 * 0.40 * spring * stride * smoothstep(1.2, 2.6, speed) * pow(maxf(0.0, sin(TAU * n - 0.4)), 1.2)


func hold_posture(dt: float) -> void:
	# The head turns toward what holds its interest and lets go of it slowly.
	var angle := 0.0
	if gaze.is_finite() and interest > 0.0:
		var toward := gaze - at
		var off := angle_difference(yaw, atan2(toward.x, toward.y))
		angle = clampf(off, -1.25, 1.25) * interest * (1.0 - smoothstep(2.3, 2.95, absf(off)))
	look += (angle - look) * (1.0 - exp(-dt * (3.4 if alert > 0.4 else 2.1)))
	alert = move_toward(alert, wants_alert, dt * (2.6 if wants_alert > alert else 0.75))
	# Down on the knees first, and up again haunches first.
	var may_lie := wants_bed and speed < 0.03 and rate < 0.15
	bed = move_toward(bed, 1.0 if may_lie or (wants_bed and bed > 0.15) else 0.0, dt * (0.46 if wants_bed else (0.62 if alert < 0.6 else 1.7)))
	doze = move_toward(doze, 1.0 if wants_sleep and bed >= 0.97 else 0.0, dt * (0.30 if wants_sleep else (0.5 if alert < 0.6 else 2.2)))
	eat(dt)
	sniff += (wants_sniff - sniff) * (1.0 - exp(-dt * 2.6))
	seat = move_toward(seat, float(wants_seat and speed < 0.05), dt * 0.62)
	height = move_toward(height, float(wants_height and speed < 0.05), dt * 0.72)
	rubbing = move_toward(rubbing, float(wants_rub and maxf(height, seat) > 0.8), dt * 1.4)
	crouch = move_toward(crouch, wants_crouch, dt * 1.6)
	howl = move_toward(howl, wants_howl, dt * 0.85)


func eat(dt: float) -> void:
	var hungry := wants_food and speed < 0.55 and alert < 0.5 and bed < 0.05
	if hungry:
		if bite > 0.61:
			# On its way up already. Finish that, then go down again.
			bite += dt * 0.30
			if bite >= 1.0:
				bite = 0.0
		elif bite < 0.17:
			grazing_for = 0.0
			bite = minf(0.1701, bite + dt * 0.135)
		else:
			# Along the grass and back again for as long as it likes the place.
			if grazing_for <= 0.0 and bite > 0.171:
				grazing_for = acos(clampf(1.0 - 2.0 * (bite - 0.17) / 0.43, -1.0, 1.0)) / 0.36
			grazing_for += dt
			bite = 0.1701 + 0.43 * (0.5 - 0.5 * cos(grazing_for * 0.36))
		return
	if bite <= 0.0:
		grazing_for = 0.0
		return
	if bite < 0.17:
		bite = maxf(0.0, bite - dt * (0.17 + 0.45 * alert))
	else:
		# Up through the end of the clip, quickly if something startled it.
		grazing_for = 0.0
		bite += dt * (0.55 if bite < 0.62 else lerpf(0.19, 0.46, alert))
		if bite >= 1.0:
			bite = 0.0


func head_down() -> float:
	return smoothstep(0.092, 0.16, bite) * (1.0 - smoothstep(0.60, 0.72, bite))
