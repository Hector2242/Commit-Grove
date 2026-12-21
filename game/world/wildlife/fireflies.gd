extends Node2D
## A small swarm moves independently of the frog. Each insect has its
## own flight path and a finite lifetime. Catching it removes that individual.
const COUNT := 4
const LIFE := 9.0
const RANGE := 1.58
const WINDUP := 0.62
var pattern: int
var last_hop := -1
var target := -1
var contact := INF
var hit := false
var aim := Vector3.ZERO
var look := 0.0
var lean := 0.0
var gulp := 0.0
var mouth := Vector3.ZERO
var tongue := 0.0
var now := 0.0
var eaten := {}
var last_meal := -INF
var enabled := true


func birth(t: float, i: int) -> int:
	return floori((t + i * 2.25) / LIFE)


func flight(t: float, i: int) -> Vector3:
	var generation := birth(t, i)
	var key := hash(Vector3i(pattern, generation, i))
	var phase := float(key % 628) * 0.01
	var u := t + i * 2.25 - LIFE * generation
	var angle := phase + u * (0.54 + (key % 23) * 0.02) + 0.25 * sin(2.7 * u)
	var height := 1.21 + 0.32 * sin(2.1 * u + phase) + 0.14 * cos(4.2 * t)
	return Vector3(0.70 + 2.05 * cos(angle), height, -1.04 + 1.54 * sin(angle * 1.08 + phase))


func alive(t: float, i: int) -> bool:
	if not enabled:
		return false
	var age := fposmod(t + i * 2.25, LIFE)
	return age > 0.35 and age < LIFE - 0.35 and eaten.get(i) != birth(t, i)


# Survey the actual pass through the feeding cone once on landing.
# Predict from the insect's last velocity. A sudden swerve can defeat the aim.
func hunt(hop: int, origin: Vector3, heading: float, start: float, end: float) -> void:
	if hop == last_hop:
		return
	if hop != last_hop + 1:
		eaten.clear()
		last_meal = -INF
	elif hit:
		# Stepping over the exact strike frame must still consume the prey.
		eaten[target] = birth(contact, target)
		last_meal = contact
	last_hop = hop
	contact = INF
	target = -1
	hit = false
	if not enabled:
		return
	origin.y = 0.47
	var time := start + 1.94 + (hash(Vector2i(pattern, hop)) % 139) * (0.009 if hop > 0 else 0.0)
	# Rest after a successful meal. Short visits can now be spent
	# simply watching a passing swarm. A miss leaves the frog hungry.
	time = maxf(time, last_meal + 11.8)
	while time < end - 3.07:
		for i in COUNT:
			if birth(time - WINDUP, i) != birth(time + 0.19, i):
				continue
			if not alive(time - WINDUP, i) or not alive(time + 0.19, i):
				continue
			var p := flight(time, i)
			var delta := p - origin
			var facing := angle_difference(heading, atan2(delta.x, delta.z))
			if absf(facing) > 1.15 or absf(delta.x) < 0.51 or delta.length() > RANGE or delta.length() < 0.88:
				continue
			var estimate := p + (p - flight(time - 0.12, i)) * 1.5
			var tip := origin + (estimate - origin).limit_length(RANGE)
			target = i
			contact = time + 0.18
			aim = tip
			var actual := flight(contact, i)
			hit = tip.distance_to(actual) <= 0.155 and origin.distance_to(actual) <= RANGE
			if hit:
				aim = actual
			return
		time += 0.12


func track(t: float, origin: Vector3, heading: float) -> void:
	now = t
	var age := t - contact
	var watch := smoothstep(-0.84, -0.21, age) * (1.0 - smoothstep(0.26, 0.82, age))
	var delta := aim - origin
	look = watch * clampf(angle_difference(heading, atan2(delta.x, delta.z)), -1.05, 1.05)
	# A sticky tip checks the insect's flight for two frames. A missed
	# tongue comes straight back, without the extra weight or swallow.
	var return_start := 0.054 if hit else 0.0
	var return_end := 0.287 if hit else 0.196
	tongue = smoothstep(-0.105, 0.0, age) * (1.0 - smoothstep(return_start, return_end, age))
	lean = smoothstep(-0.22, -0.012, age) * (1.0 - smoothstep(0.05, 0.39, age))
	gulp = smoothstep(0.265, 0.36, age) * (1.0 - smoothstep(0.54, 0.82, age)) if hit else 0.0
	if hit:
		if age >= 0:
			eaten[target] = birth(contact, target)
		elif eaten.get(target) == birth(contact, target):
			eaten.erase(target)
	queue_redraw()


func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera or not enabled:
		return
	var bank: Vector3 = get_parent().global_position
	for i in COUNT:
		if not alive(now, i):
			continue
		var age := fposmod(now + i * 2.25, LIFE)
		var point := flight(now, i)
		var dodge := 0.0
		if i == target and not hit and now > contact:
			# Startled prey flicks away from the tongue and rejoins its arc.
			var age_after := now - contact
			dodge = smoothstep(0.0, 0.26, age_after) * (1.0 - smoothstep(0.37, 1.04, age_after))
			point += Vector3(signf(aim.x - 0.7) * 0.78, 0.46, 0.12) * dodge
		var pos := camera.unproject_position(bank + point).round()
		var fade := smoothstep(0.35, 1.1, minf(age, LIFE - age))
		var close := smoothstep(-1.1, -0.42, now - contact) if target == i else 0.0
		if not hit:
			close *= 1.0 - smoothstep(0.51, 0.96, now - contact)
		var pulse := 0.53 + 0.46 * sin(now * 4.5 + i * 2.36)
		spark(pos, lerpf(pulse, 1.0, dodge) * fade, i, close * fade)
	if tongue <= 0:
		return
	var base := camera.unproject_position(mouth)
	var tip := base.lerp(camera.unproject_position(bank + aim), tongue)
	var mid := base.lerp(tip, 0.48) + Vector2.DOWN * sin(tongue * PI) * 2.0
	draw_polyline(PackedVector2Array([base, mid, tip]), Color("722e3c"), 1.85)
	draw_polyline(PackedVector2Array([base, mid, tip]), Color("ff9683"), 1.0)
	draw_rect(Rect2(tip.round() - Vector2.ONE, Vector2(2, 2)), Color("ffb293"))
	if hit and now >= contact:
		spark(tip.round(), 0.97 * tongue, target, smoothstep(0.03, 0.31, tongue))


func spark(pos: Vector2, glow: float, i: int, close: float) -> void:
	draw_circle(pos, 3.4, Color(1.0, 0.88, 0.17, 0.16 * glow))
	draw_circle(pos, 2.2, Color(1.0, 0.86, 0.20, 0.26 * glow))
	if sin(now * 32.0 + i) > 0:
		draw_rect(Rect2(pos - Vector2(1, 1), Vector2(3, 1)), Color(0.93, 1, 0.93, 0.78 * glow))
	draw_rect(Rect2(pos, Vector2(2, 1)), Color("474828"))
	draw_rect(Rect2(pos - Vector2(1, 0), Vector2(1, 1)), Color("ffdc44").lerp(Color("fffed4"), glow))


	if close > 0.0:
		# The wings, charcoal head and yellow lantern follow the tip as
		# a single silhouette. The tucked wings stop beating at impact.
		var ink := Color(0.102, 0.165, 0.145, close)
		var lamp := Color(1.0, 0.95, 0.31, close)
		var wing := Color(0.88, 1.0, 0.96, close)
		var folded := now >= contact and hit
		var up := int(sin(now * 30.0 + i) > 0.0)
		draw_rect(Rect2(pos - Vector2(1, 1), Vector2(3, 3)), ink)
		draw_rect(Rect2(pos + Vector2(1, -1), Vector2(2, 2)), ink)
		draw_rect(Rect2(pos - Vector2(2, 0), Vector2(2, 2)), lamp)
		if folded:
			draw_rect(Rect2(pos - Vector2(2, 1), Vector2(2, 1)), wing)
		else:
			draw_rect(Rect2(pos - Vector2(2, 1 + up), Vector2(2, 1)), wing)
			draw_rect(Rect2(pos + Vector2(1, -2 - up), Vector2(1 + up, 1)), wing)
