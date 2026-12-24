extends Node3D
## One frog, its lily patch and the ripples at landing. All positions are in the lake.
const Frog := preload("res://art/wildlife/frog.glb")
const FrogSkin := preload("res://world/wildlife/frog.gdshader")
const Leaf := preload("res://world/wildlife/pond.gdshader")
const TAKEOFF := 0.28
const TURN_START := 2.22
var legs := preload("res://world/wildlife/frog_legs.gd").new()
var frog: Node3D
var skin := ShaderMaterial.new()
var pads: Array[MeshInstance3D] = []
var period: float
var pattern: int
var splash := 0.0
var rng := RandomNumberGenerator.new()
var last_pose := -1.0
var hop_from := 0
var hop_to := 0
var hop_start := 0.0
var facing := 0.0
var planned := -1
var plan_at := INF
var last_landing := 0.0
## Set for one frame when it lands on a pad, so the pond can answer with a ring.
var touched := false
var browse_at := 0.0
var visited := [0.0, -INF, -INF, -INF]
var flies := preload("res://world/wildlife/fireflies.gd").new()


func setup(origin: Vector2, spacing: Vector2, size: float, delay: float, session := 0) -> void:
	period = delay
	pattern = roundi(delay * 10.0) ^ session
	position = Vector3(origin.x, 0.121, origin.y)
	flies.pattern = pattern
	add_child(flies)
	visibility_changed.connect(func(): flies.visible = is_visible_in_tree())
	frog = Frog.instantiate()
	add_child(frog)
	frog.add_child(legs)
	frog.scale = Vector3.ONE * size * 1.18
	skin.shader = FrogSkin
	var body: MeshInstance3D = frog.find_children("*", "MeshInstance3D", true, false)[0]
	body.material_override = skin
	body.extra_cull_margin = 1.4
	var across := spacing.orthogonal() * 1.08
	var layout := [Vector2.ZERO, spacing, spacing + across, across * 1.14]
	for i in layout.size():
		var pad := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * 3.38 * size
		pad.mesh = plane
		pad.position = Vector3(layout[i].x, 0.0, layout[i].y)
		pad.rotation.y = 1.3 * i
		var leaf := ShaderMaterial.new()
		leaf.shader = Leaf
		leaf.render_priority = 1
		leaf.set_shader_parameter("flower", i == 0)
		leaf.set_shader_parameter("distant", i > 1)
		pad.material_override = leaf
		pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pads.append(pad)
		add_child(pad)
		flies.habitat.append(pad.position)


func choose_landing(now: float, alarm: float) -> int:
	var here := pads[hop_to].position
	var candidate := hop_to
	var best := -INF
	var hunger := smoothstep(2.0, 12.0, now - flies.last_meal)
	for i in pads.size():
		var pad := pads[i].position
		var score := -0.16 * here.distance_to(pad)
		for insect in flies.swarm:
			if flies.visible_fly(insect):
				var offset: Vector3 = (insect.point + insect.velocity * 0.42) - pad
				score += maxf(0.0, 1.55 - offset.length()) * hunger
		score -= 0.46 / (0.48 + maxf(0.0, now - visited[i]) * 0.16)
		score += rng.randf_range(-0.18, 0.18)
		if i == hop_to:
			score += 0.22 + (1.0 - hunger) * 0.55 - alarm * 0.8
		elif now - last_landing < period * 0.50 and alarm < 0.6:
			continue
		if score > best:
			candidate = i
			best = score
	return candidate


func pose(time: float, listen := 0.0) -> void:
	var reset := last_pose < 0.0 or time < last_pose
	if reset:
		rng.seed = pattern
		hop_from = 0
		hop_to = 0
		hop_start = time - 6.0
		facing = rng.randf_range(-PI, PI)
		planned = -1
		plan_at = INF
		last_landing = time
		browse_at = time + 0.8
		visited = [time, -INF, -INF, -INF]
	last_pose = time
	if planned >= 0 and time >= plan_at:
		hop_from = hop_to
		hop_to = planned
		hop_start = plan_at
		var delta := pads[hop_to].position - pads[hop_from].position
		facing = atan2(delta.x, delta.z)
		planned = -1
		plan_at = INF
	var from := hop_from
	var to := hop_to
	var u := time - hop_start
	var sign_x := 1.0 if pads[to].position.x >= pads[from].position.x else -1.0
	var span := Vector2(pads[to].position.x - pads[from].position.x, pads[to].position.z - pads[from].position.z)
	var flight := 0.347 + 0.117 * span.length()
	var land := u - TAKEOFF - flight
	var grounded := land > 0.58
	touched = false
	if from != to and land >= 0.0 and last_landing < hop_start:
		touched = true
		last_landing = hop_start + TAKEOFF + flight
		visited[to] = last_landing
	splash = smoothstep(0.0, 0.48, land) * (1.0 - smoothstep(1.12, 2.11, land))
	var t := clampf((u - TAKEOFF) / flight, 0.0, 1.0)
	var heading := facing
	var hunger := smoothstep(2.0, 12.0, time - flies.last_meal)
	var observed_mouth := to_local(flies.mouth) if grounded and not reset else pads[to].position + Vector3.UP * 0.20
	flies.advance(time, observed_mouth, heading, grounded and planned < 0, hunger)
	if grounded and planned < 0 and time >= browse_at and (flies.contact == INF or time > flies.contact + 0.84):
		browse_at = time + rng.randf_range(0.47, 1.15)
		planned = choose_landing(time, listen)
		if planned != to:
			plan_at = time + TURN_START
		else:
			planned = -1
	var turn := 0.0
	if planned >= 0:
		var next := pads[planned].position - pads[to].position
		turn = angle_difference(heading, atan2(next.x, next.z))
		if planned == from:
			turn = -sign_x * PI
	var arc := 4.0 * t * (1.0 - t)
	var height := 0.54 + span.length() * 0.16
	var yaw := heading
	var tip := arc * lerpf(-0.93, 0.88, t)
	var offset := Vector3.ZERO
	var load := compress(u - TAKEOFF)
	var kick := smoothstep(-0.033, 0.09, u - TAKEOFF) * (1.0 - smoothstep(0.26, 0.8, t))
	var reach := smoothstep(0.37, 0.78, t) * (1.0 - smoothstep(0.0, 0.11, land))
	var impact := cushion(land)
	var dip := rebound(land)
	var turn_time := time - plan_at + TURN_START if planned >= 0 else -10.0
	var alert := listen * smoothstep(0.54, 0.83, land) * (1.0 - smoothstep(-0.6, -0.3, turn_time))
	var hunting := smoothstep(-0.88, -0.30, time - flies.contact) * (1.0 - smoothstep(0.28, 0.78, time - flies.contact))
	load += 0.58 * alert * (1.0 - hunting) + 0.38 * hunting * (1.0 - flies.lean)
	yaw += 0.68 * flies.look
	# Push the shoulders out over the wrists and settle into the pad
	# on retraction. Keep the planted back toes where they were.
	var strike_time := time - flies.contact
	# Release the tracking turn and lift the nose to swallow.
	var swallow := smoothstep(0.25, 0.44, strike_time) * (1.0 - smoothstep(0.57, 0.95, strike_time)) if flies.hit else 0.0
	yaw -= sign_x * swallow * 0.31
	var settle := smoothstep(0.16, 0.34, strike_time) * (1.0 - smoothstep(0.34, 0.61, strike_time))
	var thrust := 0.219 * flies.lean - 0.046 * settle
	tip -= flies.lean * 0.146 + 0.235 * flies.gulp
	load += 0.24 * settle
	reach += 0.30 * flies.lean
	dip += 0.032 * settle
	skin.set_shader_parameter("thrust", thrust)
	var ripple := land
	# Broad reversals take three little steps. Plant at a three-quarter
	# angle on either side of the turn, and face forward in transit.
	var steps := 3 if absf(turn) > 2.15 else 2
	for i in steps:
		var hop := turn_time - i * (0.515 if steps == 3 else 0.64)
		var duration := 0.34 if steps == 3 else 0.42
		var progress := clampf(hop / duration, 0.0, 1.0)
		var lift := 4.0 * progress * (1.0 - progress)
		var amount := (0.42 if i == 1 else 0.29) if steps == 3 else 0.5
		yaw += turn * amount * smoothstep(0.0, 1.0, progress)
		offset.z += (1.0 if i == 0 else (-1.0 if i == steps - 1 else 0.0)) * progress * 0.097
		offset.x += sign_x * lift * (0.075 if i == 0 else -0.075)
		offset.y += lift * (0.185 if i == 1 else 0.13)
		load += 0.21 * compress(hop)
		kick += 0.21 * lift
		reach += 0.31 * lift
		impact += 0.18 * cushion(hop - duration)
		dip += 0.18 * rebound(hop - duration)
		if hop >= duration:
			ripple = 0.24 + (hop - duration) * 2.23
	var departure := u - TAKEOFF
	for i in pads.size():
		if i != from and i != to:
			rock_pad(i, time, -1.0, 0.0)
	if from != to:
		rock_pad(from, time, departure, rebound(departure) * 0.58)
	rock_pad(to, time, ripple, dip)
	for i in pads.size():
		var shade := (1.0 - smoothstep(0.0, 0.19, t)) if i == from else 0.0
		if i == to:
			shade = smoothstep(0.76, 1.0, t)
		pads[i].material_override.set_shader_parameter("shade", shade * 0.70)
	frog.position = pads[from].position.lerp(pads[to].position, t) + offset
	frog.position.y += 0.015 + height * arc
	var balance := smoothstep(-0.12, 0.10, turn_time) * (1.0 - smoothstep(1.29, 1.51, turn_time))
	frog.rotation = Vector3(tip - 0.14 * balance + 0.17 * impact + 0.10 * load, yaw, -sign_x * 0.071 * sin(maxf(-10.0, turn_time) * 7.0) * balance)
	skin.set_shader_parameter("kick", kick)
	var fold := smoothstep(0.36, 0.72, t) * (1.0 - smoothstep(-flight * 0.38, 0.055, land))
	legs.pose(kick, fold, sign_x, reach, load + impact)
	skin.set_shader_parameter("reach", reach)
	skin.set_shader_parameter("squash", load * 1.12 + 0.84 * impact)
	skin.set_shader_parameter("breath", sin(time * 5.8) * (1.0 - arc))
	var scan := (clampf(turn, -1.0, 1.0) * (0.19 - alert * 0.71) * smoothstep(0.5, 1.15, land)
		* (1.0 - smoothstep(-0.1, 0.70, turn_time)) + 0.085 * sin(time * 1.86))
	skin.set_shader_parameter("look", lerpf(scan, 0.0, hunting) + flies.look * 0.32)
	skin.set_shader_parameter("gulp", flies.gulp)
	skin.set_shader_parameter("snap", flies.lean)
	flies.mouth = frog.to_global(Vector3(0.0, 0.39, 0.427 + thrust).rotated(Vector3.UP, 0.32 * flies.look))
	flies.finish_strike(to_local(flies.mouth))
	var blink := 1.0 - smoothstep(0.0, 0.065, absf(fmod(time, 3.7) - 1.6))
	skin.set_shader_parameter("blink", maxf(blink, swallow))


func compress(t: float) -> float:
	return smoothstep(-0.27, -0.09, t) * (1.0 - smoothstep(-0.09, 0.035, t))


func cushion(t: float) -> float:
	return smoothstep(-0.025, 0.085, t) * (1.0 - smoothstep(0.085, 0.31, t)) \
		- 0.39 * smoothstep(0.17, 0.30, t) * (1.0 - smoothstep(0.30, 0.57, t))


func rebound(t: float) -> float:
	return 0.197 * sin(13.4 * maxf(0.0, t)) * exp(-3.6 * maxf(0.0, t))


func rock_pad(index: int, time: float, age: float, dip: float) -> void:
	var wave := minf(1.0, (age - 0.065) / 1.07) if age >= 0.065 else 1.0
	pads[index].material_override.set_shader_parameter("wave", wave)
	pads[index].position.y = 0.008 * sin(time * 2.2 + index) - minf(0.058, dip)
	pads[index].rotation.z = (1.0 if index == 0 else -1.0) * dip * 0.82
	pads[index].rotation.x = dip * (0.83 if index == 0 else 0.69)
	pads[index].material_override.set_shader_parameter("submerged", clampf(dip * 8.4, 0.0, 1.0))
