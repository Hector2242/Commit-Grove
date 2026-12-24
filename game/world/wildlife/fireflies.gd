extends Node2D
## Each insect steers within the lily habitat and can escape an approaching mouth.
const COUNT := 4
const RANGE := 0.88
const STEP := 0.05
const WINDUP := 0.62

class Fly:
	var id: int
	var point: Vector3
	var velocity: Vector3
	var goal: Vector3
	var energy: float
	var age := 0.0

var pattern: int
var target := -1
var contact := INF
var hit := false
var aim := Vector3.ZERO
var look := 0.0
var lean := 0.0
var gulp := 0.0
var mouth := Vector3.ZERO
var tongue := 0.0
var now := -1.0
var last_meal := -INF
var enabled := true
var darkness := 0.0
var swarm: Array[Fly] = []
var habitat := PackedVector3Array()
var rng := RandomNumberGenerator.new()
var generation := 0
var remainder := 0.0
var resolved := false
var notice := 0.0
var switched := false


func reset(t: float) -> void:
	rng.seed = pattern
	generation = 0
	swarm.clear()
	now = t
	remainder = 0.0
	target = -1
	contact = INF
	hit = false
	resolved = false
	last_meal = -INF
	notice = t
	switched = enabled
	for i in COUNT:
		swarm.append(recruit(rng.randf_range(1.1, 4.6)))


func recruit(age: float) -> Fly:
	var insect := Fly.new()
	generation += 1
	insect.id = generation
	insect.point = nectar()
	insect.goal = nectar()
	insect.velocity = (insect.goal - insect.point).normalized() * 0.58
	insect.age = age
	insect.energy = rng.randf_range(11.2, 24.8)
	return insect


func nectar() -> Vector3:
	var pad := habitat[rng.randi_range(0, habitat.size() - 1)]
	var horizontal := Vector2.from_angle(rng.randf_range(-PI, PI)) * rng.randf_range(0.36, 1.04)
	return pad + Vector3(horizontal.x, rng.randf_range(0.37, 0.92), horizontal.y)


func advance(t: float, origin: Vector3, heading: float, grounded: bool, hunger: float) -> void:
	if now < 0.0 or t < now:
		reset(t)
	if switched != enabled:
		switched = enabled
		target = -1
		contact = INF
		hit = false
	if enabled:
		remainder += minf(t - now, 0.5)
	now = t
	if enabled:
		while remainder >= STEP:
			step_swarm(origin)
			remainder -= STEP
		if grounded and t >= notice and (contact == INF or t >= contact + 0.84):
			notice = t + 0.13
			if t - last_meal > lerpf(12.0, 7.0, hunger):
				find_meal(origin, heading)
	var age := t - contact
	var prey := point(target)
	if age < -0.115 and prey != Vector3.INF:
		var insect := by_id(target)
		var predicted := prey + insect.velocity * minf(-age, 0.16)
		aim = origin + (predicted - origin).limit_length(RANGE)
	var watch := smoothstep(-WINDUP, -0.21, age) * (1.0 - smoothstep(0.26, 0.82, age))
	var delta := aim - origin
	look = watch * clampf(angle_difference(heading, atan2(delta.x, delta.z)), -1.05, 1.05)
	var return_start := 0.054 if hit else 0.0
	var return_end := 0.287 if hit else 0.196
	tongue = smoothstep(-0.105, 0.0, age) * (1.0 - smoothstep(return_start, return_end, age))
	lean = smoothstep(-0.22, -0.012, age) * (1.0 - smoothstep(0.05, 0.39, age))
	gulp = smoothstep(0.265, 0.36, age) * (1.0 - smoothstep(0.54, 0.82, age)) if hit else 0.0


func step_swarm(origin: Vector3) -> void:
	for i in swarm.size():
		var insect := swarm[i]
		insect.age += STEP
		if insect.age > insect.energy:
			swarm[i] = recruit(0.0)
			continue
		if insect.point.distance_squared_to(insect.goal) < 0.065:
			insect.goal = nectar()
		var steer := (insect.goal - insect.point).normalized() * 0.68
		var age := now - contact
		if insect.id == target and age > -0.21 and age < 0.49:
			var react := 0.18 + 0.88 * (insect.id % 4) / 3.0
			steer += ((insect.point - origin).normalized() + Vector3.UP * 0.45) * react
		steer.y += 0.095 * sin(insect.age * 7.0 + insect.id)
		insect.velocity = insect.velocity.move_toward(steer.limit_length(1.48), STEP * 3.65)
		insect.point += insect.velocity * STEP
		insect.point.y = clampf(insect.point.y, 0.31, 1.22)


func find_meal(origin: Vector3, heading: float) -> void:
	var best := 1.18
	for insect in swarm:
		if not visible_fly(insect) or insect.age+WINDUP+0.32>=insect.energy:
			continue
		var delta := insect.point - origin
		var distance := delta.length()
		var turn := absf(angle_difference(heading, atan2(delta.x, delta.z)))
		var score := distance + 0.22 * turn
		if distance < RANGE + 0.08 and distance > 0.24 and turn < 1.27 and score < best:
			best = score
			target = insect.id
			contact = now + WINDUP
			aim = origin + delta.limit_length(RANGE)
			hit = false
			resolved = false


func finish_strike(local_mouth: Vector3) -> void:
	if enabled and target >= 0 and now >= contact and not resolved:
		resolved = true
		var actual := point(target)
		aim = local_mouth + (aim - local_mouth).limit_length(RANGE)
		if actual != Vector3.INF and actual.distance_to(aim) <= 0.130 and local_mouth.distance_to(actual) <= RANGE + 0.10:
			hit = remove(target)
			if hit:
				aim = actual
				last_meal = now
	queue_redraw()


func by_id(id: int) -> Fly:
	for insect in swarm:
		if insect.id == id:
			return insect
	return null


func point(id: int) -> Vector3:
	var insect := by_id(id)
	return render_point(insect) if visible_fly(insect) else Vector3.INF


func render_point(insect: Fly) -> Vector3:
	return insect.point + insect.velocity * remainder


func visible_fly(insect: Fly) -> bool:
	return enabled and insect != null and insect.age > 0.38 and insect.age < insect.energy - 0.29


func remove(id: int) -> bool:
	for i in swarm.size():
		if swarm[i].id == id and visible_fly(swarm[i]):
			swarm[i] = recruit(0.0)
			return true
	return false


func prey_at(origin: Vector3, reach: float) -> int:
	var bank: Vector3 = get_parent().global_position
	var best := reach * reach
	var selected := -1
	for insect in swarm:
		if not visible_fly(insect):
			continue
		var distance := (bank + render_point(insect)).distance_squared_to(origin)
		if distance < best:
			best = distance
			selected = insect.id
	return selected


func prey_position(id: int) -> Vector3:
	var prey := point(id)
	return get_parent().global_position + prey if prey != Vector3.INF else Vector3.INF


func take_prey(id: int, origin: Vector3, reach: float) -> bool:
	return prey_position(id).distance_squared_to(origin) <= reach * reach and remove(id)


func _ready() -> void:
	get_viewport().size_changed.connect(queue_redraw)


func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera or not enabled:
		return
	var grid := preload("res://world/pixel_view.gd").detail_scale(camera) * 0.72
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * grid)
	var bank: Vector3 = get_parent().global_position
	for insect in swarm:
		if not visible_fly(insect):
			continue
		var pos := camera.unproject_position(bank + render_point(insect)) / grid
		var fade := smoothstep(0.35, 1.10, minf(insect.age, insect.energy - insect.age))
		var close := smoothstep(-WINDUP, -0.21, now - contact) if target == insect.id else 0.0
		close *= 1.0 - smoothstep(0.24, 0.83, now - contact)
		var pulse := 0.61 + 0.38 * sin(now * 4.5 + insect.id * 2.36)
		spark(pos, pulse * fade, insect.id, close * fade)
	if tongue <= 0.0:
		return
	var base := camera.unproject_position(mouth) / grid
	var tip := base.lerp(camera.unproject_position(bank + aim) / grid, tongue)
	var mid := base.lerp(tip, 0.48) + Vector2.DOWN * sin(tongue * PI) * 2.0
	draw_polyline(PackedVector2Array([base, mid, tip]), Color("722e3c"), 1.85)
	draw_polyline(PackedVector2Array([base, mid, tip]), Color("ff9683"), 1.0)
	draw_rect(Rect2(tip - Vector2.ONE, Vector2(2, 2)), Color("ffb293"))
	if hit and now >= contact:
		spark(tip, 0.97 * tongue, target, smoothstep(0.03, 0.31, tongue))

func spark(pos: Vector2, glow: float, i: int, close: float) -> void:
	# Keep a small flying insect for daytime hunting. Its lantern comes on at dusk.
	var lamp := Color("524631").lerp(Color("ffda48").lerp(Color("fffedf"), glow), darkness)
	# A midge by day. The lantern makes it look bigger after dark.
	var radius := lerpf(0.54, 0.87, darkness) + 0.22 * glow * lerpf(0.4, 1.0, darkness) + 0.25 * close
	var ink := Color("383421")
	var folded := now >= contact and hit and i == target
	var reach := 0.0 if folded else 0.5 + 0.5 * sin(now * 38.0 + i)
	var center := pos + Vector2(0.46, 0)
	if darkness > 0.02:
		for ring in range(6, 0, -1):
			var opacity := glow * darkness * (0.136 - 0.02 * ring)
			draw_circle(pos, radius * (0.82 + 0.54 * ring), Color(1.0, 0.88, 0.16, opacity))
	draw_line(pos - Vector2(radius, 0), pos + Vector2(radius, 0), ink, radius * 1.46)
	draw_circle(pos + Vector2(radius, -0.18), radius * 0.63, ink)
	for side in [-1, 1]:
		var wing := Vector2(side * (1.34 - 0.52 * reach), -0.45 - 1.48 * reach)
		draw_line(center, center + wing * radius, Color(0.84, 1, 0.94, 0.48 + 0.33 * glow), 0.57 * radius)
	draw_circle(pos - Vector2(radius * 0.86, 0), radius * 0.88, lamp)
