extends Node3D
## The eagle and the small birds over the ridge. They pick where to fly by what is there.
const Forms := preload("res://world/nest/forms.gd")
var birds := []
const Fish := preload("res://world/wildlife/swimmer.gd")
const Mirror := preload("res://world/water/mirror.gd")
## Where the eagle tips over the falls, how long its stoop lasts, and how long it takes to climb out.
const BROW := Vector3(-7.4, 12.9, -20.5)
const STOOP := 2.7
const CLIMB := 4.6
## The youngest goat. The eagle takes an interest in it.
var kid: Node3D
## The school in the pond, and what came of the last hunt.
var run: Node3D
var next_hunt := 45.0
var hunt := ""
var hunt_time := 0.0
var course: Array[Vector3] = []
var quarry := -1
var talons: Node3D
var held: Fish
var caught := 0
var ground: Node
var rng := RandomNumberGenerator.new()
var session_seed: int
var last := -1.0
var last_day := -1


func setup(land: Node, session: int) -> void:
	ground = land
	session_seed = session
	for i in 4:
		birds.append(raptor(i == 0))


## Where its shadow is about to fall, while it stoops. INF at all other times.
func danger() -> Vector3:
	if hunt in ["stoop", "lift"] and birds[0].body.is_visible_in_tree() and birds[0].body.position.y < 7.5:
		return birds[0].body.global_position
	return Vector3.INF


func air_threat() -> Vector3:
	if not birds.is_empty() and birds[0].body.is_visible_in_tree():
		return birds[0].body.global_position
	return Vector3.INF


func raptor(large: bool) -> Dictionary:
	var bird := Node3D.new()
	add_child(bird)
	var feathers := Forms.new()
	var brown := Color("6b4a31") if large else Color("2c3550")
	var gold := Color("dda339") if large else Color("39405a")
	var pale := Color("fff5cf") if large else Color("2c3550")
	if not large:
		# Swallows: blue-black above, white below, and small enough to need a clear outline.
		feathers.loft([Vector4(-0.62, 0, 0.02, 0.03), Vector4(-0.24, 0, 0.10, 0.12), Vector4(0.16, 0.01, 0.13, 0.13), Vector4(0.42, 0.05, 0.09, 0.09), Vector4(0.56, 0.04, 0.02, 0.02)],
			[[brown, Color("f2ece0")], [brown, Color("f2ece0")], [brown, Color("e2a47a")], [gold]], 8)
	else:
		# A white head as far forward as a white tail goes back. From down here those two and the
		# long fingers of the wings are what makes it an eagle.
		feathers.loft([Vector4(-0.50, 0.0, 0.05, 0.06), Vector4(-0.20, 0.0, 0.135, 0.155), Vector4(0.14, 0.01, 0.170, 0.165), Vector4(0.33, 0.05, 0.128, 0.130),
			Vector4(0.47, 0.075, 0.128, 0.124), Vector4(0.60, 0.065, 0.080, 0.078), Vector4(0.66, 0.045, 0.054, 0.046), Vector4(0.80, -0.035, 0.012, 0.012)],
			[[brown, Color("553a27")], [brown, Color("553a27")], [brown, pale, pale], [pale], [pale], [gold], [gold]], 9)
		# The root of the tail has some body, so that it shows from the side as well.
		feathers.loft([Vector4(-1.02, -0.035, 0.012, 0.16), Vector4(-0.74, -0.010, 0.050, 0.15), Vector4(-0.44, 0.0, 0.070, 0.09)], [[pale], [pale]], 6)
		for side: float in [-1.0, 1.0]:
			feathers.oval(Vector3(0.545, 0.105, side * 0.083), Vector3(0.026, 0.026, 0.014), Color("1d1613"), 5)
	for j in 7 if large else 5:
		var fan := (j - 3.0) / 3.0 if large else (j - 2.0) / 2.0
		if large:
			feathers.feather(Vector3(-0.40, 0.0, 0.03 * fan), Vector3(-1.02 + 0.10 * fan * fan, -0.02, 0.40 * fan), Vector3(0.0, 0.012, 0.100), pale, Color("e6dcc0"))
		else:
			feathers.feather(Vector3(-0.26, 0.0, 0.0), Vector3(-0.75, -0.02, 0.184 * fan), Vector3(0.0, 0.012, 0.104), pale, pale)
	feathers.finish(bird,"Tail")
	var wings := []
	var tips := []
	for side: float in [-1.,1.]:
		var wing := Forms.new()
		var flight_feathers := Forms.new()
		if large:
			# Three bands: the pale leading edge of the arm, the coverts, and the dark flight feathers behind.
			var bands := [[0.24, 0.32, 0.020, 0.170], [0.10, 0.16, 0.030, 0.165], [-0.16, -0.06, 0.012, 0.125], [-0.50, -0.34, -0.030, 0.080]]
			var shades := [Color("b08a5c"), Color("7d5839"), Color("4a352a")]
			for band in 3:
				var a: Array = bands[band]
				var b: Array = bands[band + 1]
				wing.quad(Vector3(b[0], b[2], 0.02 * side), Vector3(a[0], a[2], 0.02 * side), Vector3(a[1], a[3], 1.18 * side), Vector3(b[1], b[3], 1.22 * side), shades[band])
		else:
			wing.quad(Vector3(-0.45,0,0),Vector3(0.22,0,0),Vector3(0.30,0.16,1.18*side),Vector3(-0.42,0.09,1.22*side),brown)
		for k in 8:
			var root := Vector3(0.21-0.079*k,0.0,side*-0.19)
			var end := Vector3(0.25-0.15*k,0.12-0.022*k,side*(0.80-0.015*(k-2)*(k-2)))
			if large:
				# The hand narrows to a round tip of long, slotted fingers. All of one length they would
				# make a brush of it.
				root.x = 0.23-0.072*k
				end = Vector3(0.36-0.118*k, 0.13-0.020*k, side*float([0.88, 1.06, 1.12, 1.05, 0.90, 0.72, 0.54, 0.38][k]))
			flight_feathers.feather(root, end, Vector3(0.098 if large else 0.142, 0.019, 0.0), Color("6b4d37") if large else Color("3a4563"), Color("403028") if large else Color("1e2438"))
		var arm := wing.finish(bird,"Inner wing")
		arm.rotation_order = EULER_ORDER_XYZ
		wings.append(arm)
		tips.append(flight_feathers.finish(arm,"Primaries",Vector3(0,0.1,side*1.06)))
	if large:
		var feet := Forms.new()
		for side: float in [-1.0, 1.0]:
			feet.rod(Vector3(-0.02, -0.08, side * 0.06), Vector3(0.05, -0.27, side * 0.075), 0.045, 0.028, pale)
			for toe in 3:
				feet.rod(Vector3(0.05, -0.27, side * 0.075), Vector3(0.15 - 0.10 * absf(toe - 1.0), -0.36, side * 0.075 + 0.055 * (toe - 1)), 0.020, 0.008, gold, 4)
		talons = feet.finish(bird, "Talons")
		held = Fish.new()
		add_child(held)
		held.top_level = true
		held.hide()
	else:
		# Too small and too high for a shadow, or for the pond to show them.
		for part: GeometryInstance3D in bird.find_children("*", "GeometryInstance3D", true, false):
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			part.layers = Mirror.HIDDEN
	return {body=bird, wings=wings, tips=tips}


## A goose for the skeins that cross in the last weeks of the year: a long black neck, a white cheek,
## a pale belly, and wings broad enough to see them beat from down here.
func goose() -> Dictionary:
	var bird := Node3D.new()
	add_child(bird)
	var slate := Color("5b534c")
	var pale := Color("f0e9dc")
	var ink := Color("23222a")
	var feathers := Forms.new()
	feathers.loft([Vector4(-0.62, 0.03, 0.02, 0.05), Vector4(-0.34, 0.0, 0.11, 0.12), Vector4(0.04, -0.03, 0.16, 0.16), Vector4(0.34, 0.01, 0.11, 0.11),
		Vector4(0.52, 0.07, 0.052, 0.052), Vector4(0.86, 0.13, 0.044, 0.044), Vector4(1.00, 0.15, 0.066, 0.058), Vector4(1.16, 0.12, 0.018, 0.022)],
		[[ink, pale], [slate, pale], [slate, pale], [slate, pale], [ink], [ink, pale], [ink]], 8)
	feathers.finish(bird, "Body")
	var wings := []
	var tips := []
	for side: float in [-1.0, 1.0]:
		var wing := Forms.new()
		wing.quad(Vector3(-0.30, 0, 0), Vector3(0.26, 0, 0), Vector3(0.22, 0.10, 0.95 * side), Vector3(-0.26, 0.06, 0.98 * side), slate)
		var hand := Forms.new()
		hand.quad(Vector3(-0.27, 0, -0.03 * side), Vector3(0.22, 0, -0.03 * side), Vector3(-0.06, 0.04, 0.92 * side), Vector3(-0.22, 0.03, 0.86 * side), ink)
		var arm := wing.finish(bird, "Arm")
		arm.rotation_order = EULER_ORDER_XYZ
		wings.append(arm)
		tips.append(hand.finish(arm, "Hand", Vector3(0, 0.08, side * 0.95)))
	return {body = bird, wings = wings, tips = tips}


func reset(t: float) -> void:
	rng.seed = session_seed + 3891
	last = t
	hunt = ""
	next_hunt = t + rng.randf_range(40.0, 75.0)
	if held:
		held.hide()
	for i in birds.size():
		var actor: Dictionary = birds[i]
		actor.body.position = Vector3(2.0-i*2.3,13.1+i*0.26,-29.0-i*1.2)
		actor.goal = actor.body.position
		actor.velocity = Vector3.ZERO
		actor.scan = 0.0
		actor.released = false
		actor.body.hide()


func sample(t: float, day: int, light: float, wind: float, rain: float) -> void:
	if last < 0.0 or t < last or day < last_day:
		reset(t)
	var dt := clampf(t-last,0.0,0.2)
	last = t
	last_day = day
	for i in birds.size():
		bird_step(birds[i],i,t,dt,day,light,wind,rain)


func bird_step(actor: Dictionary, index: int, t: float, dt: float, day: int, light: float, wind: float, rain: float) -> void:
	var body: Node3D = actor.body
	var large := index == 0
	if day < (260 if large else 60):
		body.hide()
		return
	var at := body.position
	var severe := rain >= 0.78
	var roosting := severe or light < 0.29
	if roosting:
		var roost := Vector3(-14.2+index*1.63,0.0,-35.8-index*0.71)
		roost.y = maxf(ground.height_at(roost.x,roost.z)+0.48,12.4)
		actor.goal = roost
		actor.scan = 0.0
		if not actor.released or at.distance_squared_to(roost) < 1.0:
			actor.velocity = Vector3.ZERO
			body.hide()
			return
	else:
		actor.released = true
		actor.scan -= dt
		if actor.scan <= 0.0 or at.distance_squared_to(actor.goal) < 1.25:
			bird_target(actor,index)
	body.show()
	if large:
		talons.visible = hunt in ["stoop", "lift", "carry"]
		if roosting and hunt in ["", "approach"]:
			hunt = ""
		elif plan_hunt(actor, t, dt, wind, rain, light):
			return
	var direction := at.direction_to(actor.goal)
	if not roosting:
		var ahead := at+direction*1.1
		var clearance: float = maxf(ground.height_at(at.x,at.z),ground.height_at(ahead.x,ahead.z))
		direction.y = maxf(direction.y,clampf((clearance+1.4-at.y)*0.8,0.0,1.0))
	var velocity: Vector3 = actor.velocity.lerp(direction*(5.7 if severe else 3.6),1.0-exp(-dt*1.8))
	actor.velocity = velocity
	body.position += velocity*dt
	body.position.y = maxf(body.position.y,ground.height_at(body.position.x,body.position.z)+0.38)
	var yaw := atan2(-velocity.z,velocity.x) if velocity.length_squared()>0.022 else body.rotation.y
	var bank := clampf(angle_difference(body.rotation.y,yaw),-0.62,0.62)
	if large:
		# On its rounds it leans into the wind a little, toward whoever watches. Flying across the view
		# dead level it would be a body with a stick for a wing.
		bank = clampf(bank+0.15*cos(yaw)*(1.0-0.5*float(actor.get("power",0.0))),-0.72,0.72)
	body.rotation = Vector3(lerpf(body.rotation.x,bank,1.0-exp(-dt*3.0)),
		lerp_angle(body.rotation.y,yaw,1.0-exp(-dt*6.0)),clampf(velocity.y*0.15,-0.34,0.34))
	body.scale = Vector3.ONE*(1.34 if large else 0.42)
	var effort := clampf((0.29 if large else 0.61)+velocity.y*0.36+wind*0.17,0.08,0.96)
	var stroke := t*(8.6 if large else 26.6)+index*0.46
	if large:
		# Mostly it soars. A few deep strokes gain height, then the wings lock
		# in a shallow V again.
		var urge := smoothstep(0.62,0.95,sin(t*0.71)*0.6+0.5+velocity.y*0.55+(0.8 if severe or roosting else 0.0))
		actor.power = move_toward(actor.get("power",0.0),urge,dt*0.9)
		effort *= actor.power
	else:
		# Small birds bound along: a burst of strokes, then a short closed glide.
		effort *= 0.35+0.65*smoothstep(-0.35,0.05,sin(t*6.1+index*1.9))
	# The great wings never go up past half way. The strokes are deep, not high.
	var beat := ((0.62*sin(stroke)-0.10 if large else 0.85*sin(stroke))+(0.15 if large else 0.21)*sin(stroke*2.0-1.34))*effort
	for j in 2:
		var sign_z := 1.0-2.0*j
		var dihedral := (0.17+0.03*sin(t*1.7+j)) if large else (0.11+0.047*sin(t*2.4+j))
		actor.wings[j].rotation = Vector3(sign_z*(beat+dihedral),lerpf(actor.wings[j].rotation.y,0.0,0.1),0.0)
		actor.tips[j].rotation.y = lerpf(actor.tips[j].rotation.y,0.0,0.1)
		actor.tips[j].rotation.x = sign_z*(0.19+sin(stroke-0.92)*effort*0.60)


## Every few minutes on a clear day it fishes. It glides out over the falls, folds, drops down their
## face, levels out over the pond and rakes a fish off the surface, or misses. Returns true while it
## is flying this course instead of circling.
func plan_hunt(actor: Dictionary, t: float, dt: float, wind: float, rain: float, light: float) -> bool:
	var body: Node3D = actor.body
	if hunt == "":
		if t < next_hunt or run == null or not run.visible or rain > 0.1 or wind > 0.75 or light < 0.6:
			return false
		hunt = "approach"
		hunt_time = 0.0
	if hunt == "approach":
		hunt_time += dt
		actor.goal = BROW
		actor.scan = 2.0
		if hunt_time > 24.0:
			hunt = ""
			next_hunt = t + 30.0
		elif body.position.distance_to(BROW) < 1.8:
			quarry = pick_fish()
			if quarry < 0:
				# Nothing near the surface. It turns another circle up there and looks again.
				hunt = ""
				next_hunt = t + 5.0
				return false
			hunt = "stoop"
			hunt_time = 0.0
			var strike := strike_at()
			course = [body.position, body.position + actor.velocity.limit_length(1.0) * 1.5 + Vector3(0.8, 0.5, 5.4), strike + Vector3(-7.6, 1.5, -1.2), strike]
		return false
	if hunt == "carry":
		hunt_time += dt
		carry(actor, 9.0 + hunt_time)
		if hunt_time > 9.0 or body.position.z < -30.0:
			hunt = ""
			held.hide()
			next_hunt = t + rng.randf_range(170.0, 330.0)
		return false
	hunt_time += dt
	var stooping := hunt == "stoop"
	var share := clampf(hunt_time / (STOOP if stooping else CLIMB), 0.0, 1.0)
	if stooping and share < 0.82 and quarry >= 0:
		# The fish swims on. So does the end of the dive.
		var strike := strike_at()
		course[2] += (strike - course[3]) * minf(1.0, dt * 6.0)
		course[3] = course[3].lerp(strike, minf(1.0, dt * 6.0))
	var u := lerpf(share, share * share, 0.62) if stooping else lerpf(share, 1.0 - (1.0 - share) * (1.0 - share), 0.30)
	var before := body.position
	body.position = course[0].bezier_interpolate(course[1], course[2], course[3], u)
	var way := course[0].bezier_derivative(course[1], course[2], course[3], u)
	if dt > 0.0:
		actor.velocity = (body.position - before) / dt
	var flare := smoothstep(0.80, 0.97, share) if stooping else 1.0 - smoothstep(0.0, 0.14, share)
	var fold := smoothstep(0.02, 0.20, share) * (1.0 - smoothstep(0.62, 0.84, share)) if stooping else 0.0
	var yaw := atan2(-way.z, way.x)
	var climb := clampf(atan2(way.y, Vector2(way.x, way.z).length()), -1.05, 0.62)
	var turn := angle_difference(body.rotation.y, yaw)
	body.rotation = Vector3(lerpf(body.rotation.x, clampf(turn * 9.0, -0.8, 0.8), 1.0 - exp(-dt * 5.0)), yaw, lerpf(climb, 0.55, flare * 0.9))
	body.scale = Vector3.ONE * lerpf(1.34, 1.08, smoothstep(9.0, 1.5, body.position.y))
	# Folded on the way down, thrown wide open to brake, then all it has to get back up with that weight.
	var labor := 0.0 if stooping else smoothstep(0.02, 0.16, share)
	actor.stroke = float(actor.get("stroke", 0.0)) + dt * 10.4
	var beat: float = labor * (0.62 * sin(actor.stroke) + 0.14 * sin(actor.stroke * 2.0 - 1.3))
	for j in 2:
		var side := 1.0 - 2.0 * j
		actor.wings[j].rotation = Vector3(side * (beat + 0.16 + 0.44 * flare + 0.10 * fold), side * (1.02 * fold - 0.20 * flare), 0.0)
		actor.tips[j].rotation = Vector3(side * (0.19 + labor * 0.46 * sin(actor.stroke - 0.95)), side * 0.72 * fold, 0.0)
	talons.rotation.z = lerpf(-1.35, 0.55 if stooping else 0.0, maxf(flare, float(not stooping)))
	if stooping and share >= 1.0:
		var at := body.position
		var took: bool = quarry >= 0 and rng.randf() < 0.72 and run.take_prey(quarry, at, 1.1)
		if took:
			caught += 1
		run.startle(at)
		run.splashes.append(Vector4(at.x, 0.0, at.z, 2.1))
		run.splashes.append(Vector4(at.x + 0.5, 0.0, at.z - 0.1, 1.0))
		held.visible = took
		hunt = "lift"
		hunt_time = 0.0
		course = [at, at + Vector3(6.4, 0.7, 0.4), Vector3(9.6, 9.6, -9.0), Vector3(4.6, 13.0, -25.0)]
	elif not stooping:
		if hunt_time > 0.16 and hunt_time < 0.9 and fmod(hunt_time, 0.2) < dt:
			run.splashes.append(Vector4(body.position.x, 0.0, body.position.z, 0.4))
		carry(actor, hunt_time)
		if share >= 1.0:
			hunt = "carry"
			hunt_time = 0.0
			actor.scan = 0.0
	return true


## A fish near the surface with open water all round it.
func pick_fish() -> int:
	var best := -INF
	var found := -1
	for swimmer in run.population:
		if swimmer.mode != "feeding" or swimmer.visibility < 0.5:
			continue
		var p: Vector3 = swimmer.at
		if p.x < -4.6 or p.x > 3.0 or p.z < -5.5 or p.z > 1.2:
			continue
		var value := p.y - 0.10 * absf(p.x) + 0.3 * rng.randf()
		if value > best:
			best = value
			found = swimmer.id
	return found


func strike_at() -> Vector3:
	var live: Vector3 = run.prey_position(quarry)
	if live == Vector3.INF:
		quarry = -1
		return course[3] if course.size() == 4 else Vector3(-1.0, 0.30, -2.0)
	return Vector3(clampf(live.x, -5.0, 3.4), 0.30, clampf(live.z, -5.8, 1.6))


func carry(actor: Dictionary, age: float) -> void:
	if not held.visible:
		return
	var body: Node3D = actor.body
	var way: Vector3 = actor.velocity
	held.swim(body.to_global(Vector3(0.10, -0.42, 0.0)), Vector3(way.x, 0.0, way.z), age * 2.0, 1.0, false, 0.0, -9.0, 0.95)


func bird_target(actor: Dictionary, index: int) -> void:
	var at: Vector3 = actor.body.position
	var heading: Vector3 = actor.velocity
	var eagle := air_threat() if index > 0 else Vector3.INF
	var best := -INF
	for attempt in 7:
		var target := Vector3(clampf(at.x+rng.randf_range(-11.0,11.0),-15.0,15.0),0.0,
			clampf(at.z+rng.randf_range(-9.0,9.0),-39.0,-21.0))
		target.y = maxf(ground.height_at(target.x,target.z)+1.6,
			(13.7 if index == 0 else 12.3)+rng.randf_range(-0.66,0.96))
		# The upper edge of the picture. Nobody should fly with their back cut off.
		target.y = minf(target.y, (10.7 if index == 0 else 11.6) + (30.65 - target.z) * 0.030)
		var score := rng.randf_range(0.0,0.66)-0.04*absf(at.distance_to(target)-6.5)
		score += 0.49*heading.normalized().dot(at.direction_to(target))
		if eagle.is_finite():
			score -= 3.0/(1.0+0.19*target.distance_to(eagle))
		if index == 0 and kid and kid.is_visible_in_tree() and at.distance_to(kid.global_position)<15.0:
			var gap := target.distance_to(kid.global_position)
			score += 2.6/(1.0+0.24*gap)
		for other in birds:
			if other != actor and other.body.visible:
				score -= 0.83*exp(-target.distance_squared_to(other.body.position)*0.11)
		if score > best:
			best = score
			actor.goal = target
	actor.scan = rng.randf_range(1.8,4.1)
