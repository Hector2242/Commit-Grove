extends Node3D
## The first to move in, days before anything with fur. Two dragonflies, and later a third, hold
## still over the water, dart off sideways, chase each other out of the sun and hold still again.
## They sit out the night and the rain among the reeds.
const Forms := preload("res://world/nest/forms.gd")
const FIRST_DAY := 1
const WATER := Rect2(-9.4, -6.6, 13.6, 9.4)
const REEDS := [Vector3(-10.1, 0.9, -1.4), Vector3(5.4, 1.0, -1.8), Vector3(-9.0, 0.8, 0.6)]
const COLORS := [["24a7e6", "0d4f86"], ["3fc48a", "14614a"], ["e2543c", "7c2420"]]

class Dart:
	var body: Node3D
	var wings: Array[Node3D] = []
	var at := Vector3.ZERO
	var velocity := Vector3.ZERO
	var goal := Vector3.ZERO
	var heading := 0.0
	var wait := 0.0
	var chase := 0.0
	var perch := Vector3.ZERO

var ground: Node
var flight: Array[Dart] = []
var dice := RandomNumberGenerator.new()


func setup(terrain: Node, session: int) -> void:
	ground = terrain
	dice.seed = session + 5517
	for i in COLORS.size():
		flight.append(build(i))


func build(index: int) -> Dart:
	var dart := Dart.new()
	dart.body = Node3D.new()
	add_child(dart.body)
	dart.perch = REEDS[index]
	dart.at = dart.perch
	var bright := Color(COLORS[index][0])
	var dark := Color(COLORS[index][1])
	var form := Forms.new()
	form.oval(Vector3(0.0, 0.0, 0.17), Vector3(0.040, 0.036, 0.034), Color("1c2b30"), 6)
	form.oval(Vector3(0.0, 0.004, 0.09), Vector3(0.036, 0.038, 0.066), dark, 6)
	for k in 6:
		form.rod(Vector3(0.0, 0.0, 0.03 - 0.055 * k), Vector3(0.0, 0.004, -0.03 - 0.055 * k), 0.021 - 0.0018 * k, 0.020 - 0.0018 * k, bright if k % 2 == 0 else dark, 5)
	form.finish(dart.body, "Body")
	for pair in 2:
		for side: float in [-1.0, 1.0]:
			var hinge := Node3D.new()
			dart.body.add_child(hinge)
			hinge.position = Vector3(side * 0.02, 0.032, 0.115 - 0.055 * pair)
			var wing := Forms.new()
			var tip := Vector3(side * 0.235, 0.0, 0.030 - 0.055 * pair)
			wing.quad(Vector3.ZERO, Vector3(side * 0.12, 0.0, 0.040 - 0.02 * pair), tip, Vector3(side * 0.13, 0.0, -0.034), Color("d9f4f6"))
			wing.finish(hinge, "Wing").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			dart.wings.append(hinge)
	dart.body.scale = Vector3.ONE * (1.35 - 0.12 * index)
	return dart


func sample(seconds: float, delta: float, days: int, light: float, rain: float) -> void:
	var in_season := days >= FIRST_DAY
	for i in flight.size():
		var dart := flight[i]
		if not in_season or i == 2 and days < 9:
			dart.body.hide()
			continue
		var hides := light < 0.45 or rain > 0.12
		if delta <= 0.0:
			dart.body.visible = not hides
			dart.body.position = dart.at
			continue
		live(dart, i, seconds, minf(delta, 0.1), hides)


func live(dart: Dart, index: int, t: float, dt: float, hides: bool) -> void:
	var gap := dart.at.distance_to(dart.goal)
	dart.wait -= dt
	dart.chase = maxf(0.0, dart.chase - dt)
	if hides:
		dart.goal = dart.perch
		dart.chase = 0.0
		if dart.at.distance_to(dart.perch) < 0.12:
			dart.body.hide()
			dart.velocity = Vector3.ZERO
			return
	elif dart.chase > 0.0:
		# Right behind the other one's tail, and just as quick round the corners.
		var other := flight[1 - index] if index < 2 else flight[0]
		dart.goal = other.at - other.velocity * 0.12
	elif dart.wait <= 0.0:
		pick(dart, index)
	dart.body.show()
	var pace := 6.4 if gap > 0.5 else 1.6
	var wanted := (dart.goal - dart.at).limit_length(1.0) * pace if gap > 0.02 else Vector3.ZERO
	if gap < 0.9:
		wanted = (dart.goal - dart.at) * 5.0
	dart.velocity = dart.velocity.move_toward(wanted, dt * (34.0 if gap > 0.4 else 15.0))
	dart.at += dart.velocity * dt
	dart.at.y = maxf(dart.at.y, maxf(0.0, ground.height_at(dart.at.x, dart.at.z)) + 0.22)
	if dart.velocity.length() > 0.8:
		dart.heading = lerp_angle(dart.heading, atan2(dart.velocity.x, dart.velocity.z), 1.0 - exp(-dt * 14.0))
	# Holding still is work. It drifts a hand's breadth and corrects itself.
	var hover := Vector3(sin(t * 2.3 + index * 2.0), sin(t * 3.7 + index), cos(t * 1.9 + index * 3.0)) * 0.022
	dart.body.position = dart.at + hover
	dart.body.rotation = Vector3(clampf(0.10 * dart.velocity.length() / 6.0 - dart.velocity.y * 0.06, -0.5, 0.5), dart.heading, 0.0)
	for k in dart.wings.size():
		var side := -1.0 if k % 2 == 0 else 1.0
		dart.wings[k].rotation.z = side * (0.12 + 0.62 * sin(t * 71.0 + (0.0 if k < 2 else PI)))


## The next place to hang in the air. Sometimes the only thing worth doing is to chase the other one off.
func pick(dart: Dart, index: int) -> void:
	dart.wait = dice.randf_range(0.5, 2.4)
	var rival := flight[1 - index] if index < 2 else flight[0]
	if rival.body.visible and dice.randf() < 0.16 and rival.chase <= 0.0:
		dart.chase = dice.randf_range(1.2, 2.6)
		rival.wait = 0.0
		return
	for attempt in 10:
		var p := dart.at + Vector3(dice.randf_range(-4.2, 4.2), 0.0, dice.randf_range(-2.6, 2.6))
		if dice.randf() < 0.15:
			p = Vector3(dice.randf_range(WATER.position.x, WATER.end.x), 0.0, dice.randf_range(WATER.position.y, WATER.end.y))
		if WATER.has_point(Vector2(p.x, p.z)) and ground.height_at(p.x, p.z) < 0.25 and Vector2(p.x - dart.at.x, p.z - dart.at.z).length() > 0.7:
			dart.goal = Vector3(p.x, dice.randf_range(0.35, 1.25), p.z)
			return
