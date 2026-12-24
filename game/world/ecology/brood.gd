extends Node3D
## Four ducklings. Each one keeps behind the one in front of it and the first behind its mother,
## so the line bends wherever she has been. Now and then one stops for something interesting and
## has to paddle hard to catch up. When there is danger, or at night, they press up against her.
const Forms := preload("res://world/nest/forms.gd")
const Fur := preload("res://world/wildlife/fur.gd")
const COUNT := 4
const GAP := 0.49

class Chick:
	var body: Node3D
	var head: Node3D
	var at := Vector2.ZERO
	var velocity := Vector2.ZERO
	var heading := 0.0
	var dawdle := 0.0
	var next := 0.0
	var dip := 0.0

var chicks: Array[Chick] = []
var rng := RandomNumberGenerator.new()
var ready_to_swim := false


func setup(session: int) -> void:
	rng.seed = session + 77
	for i in COUNT:
		chicks.append(build(i))


func build(i: int) -> Chick:
	var chick := Chick.new()
	var body := Node3D.new()
	add_child(body)
	body.scale = Vector3.ONE * (1.28 - 0.06 * (i % 3))
	var down := Color("f7cf4f").lerp(Color("e9b13f"), (i % 3) * 0.3)
	var brown := Color("8a5f33")
	var hull := Forms.new()
	hull.loft([Vector4(-0.165, 0.075, 0.008, 0.008), Vector4(-0.125, 0.055, 0.045, 0.048), Vector4(-0.02, 0.040, 0.075, 0.074),
		Vector4(0.075, 0.050, 0.062, 0.060), Vector4(0.125, 0.065, 0.020, 0.020)], [[brown, down, down, down]], 10)
	var skin := hull.finish(body, "Down")
	skin.mesh = Fur.coat(skin.mesh, 5200.0, 0.030, 0.0065, Vector3(-1.0, 0.25, 0.0), 51 + i)
	var ball := Forms.new()
	ball.oval(Vector3(0.0, 0.0, 0.0), Vector3(0.056, 0.055, 0.050), down, 9)
	ball.oval(Vector3(-0.012, 0.030, 0.0), Vector3(0.040, 0.026, 0.034), brown, 8)
	var head := ball.finish(body, "Head", Vector3(0.098, 0.150, 0.0))
	head.mesh = Fur.coat(head.mesh, 6000.0, 0.020, 0.005, Vector3(-1.0, 0.2, 0.0), 71 + i)
	var face := Forms.new()
	face.loft([Vector4(0.040, -0.010, 0.018, 0.024), Vector4(0.078, -0.014, 0.009, 0.021), Vector4(0.094, -0.015, 0.002, 0.010)], [[Color("c9762b")]], 7)
	for z: float in [-1.0, 1.0]:
		face.oval(Vector3(0.026, 0.012, 0.043 * z), Vector3(0.012, 0.014, 0.008), Color("1b1416"), 6)
		face.oval(Vector3(0.030, 0.018, 0.050 * z), Vector3(0.0045, 0.0045, 0.003), Color("ffffff"), 4)
	face.finish(head, "Face").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chick.head = head
	chick.body = body
	return chick


## Follows `mother` one step. `huddle` is 1 when they should press close, `asleep` when they nap.
func follow(mother: Vector2, heading: float, dt: float, t: float, huddle: float, nap: float, wet: Callable) -> void:
	var ahead := mother
	var facing := heading
	for i in chicks.size():
		var chick := chicks[i]
		if not ready_to_swim:
			chick.at = mother - Vector2(sin(heading), cos(heading)) * GAP * (i + 1.2)
			chick.heading = heading
			chick.next = t + rng.randf_range(3.0, 14.0)
		var spot := ahead - Vector2(sin(facing), cos(facing)) * GAP * (1.55 if i == 0 else 1.0)
		spot += Vector2(cos(facing), -sin(facing)) * 0.09 * sin(t * 0.7 + i * 1.9)
		# Tucked in along her sides.
		var side := 1.0 if i % 2 else -1.0
		var beside := mother + Vector2(cos(heading), -sin(heading)) * side * 0.46 - Vector2(sin(heading), cos(heading)) * (0.37 * floorf(i / 2.0) - 0.02)
		spot = spot.lerp(beside, huddle)
		# The last in the line does not wait for the others when she gets too far away. It cuts across.
		var lost := smoothstep(2.3, 3.9, chick.at.distance_to(mother))
		spot = spot.lerp(mother + (chick.at - mother).normalized() * 0.7, 0.7 * lost)
		if t > chick.next and chick.at.distance_to(spot) < 0.6:
			chick.dawdle = rng.randf_range(0.9, 2.3)
			chick.next = t + rng.randf_range(9.0, 26.0)
		chick.dawdle = maxf(0.0, chick.dawdle - dt * (1.0 + 4.0 * maxf(huddle, lost)))
		var gap := spot - chick.at
		var far := gap.length()
		# One that has fallen behind forgets its fly and paddles for all it is worth.
		var pace := clampf(far * 2.3, 0.0, 1.75 + 1.7 * smoothstep(1.1, 2.3, far)) * (0.12 if chick.dawdle > 0.0 and far < 1.9 else 1.0)
		var wish := gap.normalized() * pace
		for other in chicks:
			if other != chick:
				var off := chick.at - other.at
				if off.length() < 0.34:
					wish += off.normalized() * (0.34 - off.length()) * 4.0
		var off_her := chick.at - mother
		if off_her.length() < 0.48:
			wish += off_her.normalized() * (0.48 - off_her.length()) * 5.0
		chick.velocity = chick.velocity.move_toward(wish, dt * (3.4 + 3.0 * lost))
		var next := chick.at + chick.velocity * dt
		if wet.call(next):
			chick.at = next
		else:
			chick.velocity *= 0.5
			chick.at = chick.at.move_toward(mother, dt * 0.5)
		if chick.velocity.length() > 0.06:
			chick.heading = lerp_angle(chick.heading, atan2(chick.velocity.x, chick.velocity.y), 1.0 - exp(-dt * 7.0))
		elif huddle > 0.5:
			chick.heading = lerp_angle(chick.heading, heading, 1.0 - exp(-dt * 1.5))
		chick.dip = move_toward(chick.dip, float(chick.dawdle > 0.3), dt * 4.0)
		var speed := chick.velocity.length()
		var busy := minf(1.0, speed * 1.2)
		chick.body.position = Vector3(chick.at.x, 0.012 + 0.010 * sin(t * (5.0 + 5.0 * busy) + i * 1.7) - 0.014 * chick.dip, chick.at.y)
		chick.body.rotation = Vector3(0.05 * sin(t * (6.0 + 7.0 * busy) + i) * (0.4 + busy), chick.heading - PI * 0.5, 0.10 * busy - 0.30 * chick.dip * (0.7 + 0.3 * sin(t * 11.0)))
		chick.head.rotation = Vector3(0.0, 0.35 * sin(t * 1.9 + i * 2.2) * (1.0 - busy) * (1.0 - nap) + nap * 2.2, -0.6 * chick.dip + 0.06 * sin(t * 9.0 + i) * busy)
		chick.head.position = Vector3(0.098 - 0.045 * nap, 0.150 - 0.030 * nap - 0.02 * chick.dip, 0.0)
		ahead = chick.at
		facing = chick.heading
	ready_to_swim = true
