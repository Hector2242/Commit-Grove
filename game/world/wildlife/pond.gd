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
var choices := {}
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
	frog.scale = Vector3.ONE * size
	skin.shader = FrogSkin
	var body: MeshInstance3D = frog.find_children("*", "MeshInstance3D", true, false)[0]
	body.material_override = skin
	body.extra_cull_margin = 1.4
	var across := spacing.orthogonal() * 1.08
	var layout := [Vector2.ZERO, spacing, spacing + across, across * 1.14]
	for i in layout.size():
		var pad := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * 2.93 * size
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


# Alternate opposite pairs of corners. Each hop has two valid landing
# sites, with occasional quick follow-up leaps and longer rests.
func destination(n: int) -> int:
	if n < 2:
		return n
	# Choose between the two reachable corners by the insects approaching
	# each one. Vary the preference so a quiet pad can still get a visit.
	if choices.has(n):
		return choices[n]
	var first := n % 2
	var time := jump_time(n - 1) + 2.9
	var score := float(hash(Vector2i(pattern, n)) % 100) / 90.0 - 0.55
	for i in flies.COUNT:
		if not flies.enabled:
			break
		var p := flies.flight(time, i)
		p.y = 0.0
		var a := pads[first].position
		var b := pads[first + 2].position
		a.y = 0.0
		b.y = 0.0
		score += maxf(0.0, 1.5 - b.distance_to(p)) - maxf(0.0, 1.5 - a.distance_to(p))
	if choices.size() >= 8:
		choices.erase(choices.keys()[0])
	choices[n] = first + (2 if score > 0 else 0)
	return choices[n]


func jump_time(n: int) -> float:
	var jitter := (hash(Vector2i(n, pattern)) % 1000) * 0.00046 - 0.23
	return period * (n + (jitter if n > 0 else 0.0))


func pose(time: float, listen := 0.0) -> void:
	var jump := floori(time / period)
	if time < jump_time(jump):
		jump -= 1
	elif time >= jump_time(jump + 1):
		jump += 1
	var from := destination(jump)
	var to := destination(jump + 1)
	var after := destination(jump + 2)
	var u := time - jump_time(jump)
	var sign_x := 1.0 if pads[to].position.x >= pads[from].position.x else -1.0
	var span := Vector2(pads[to].position.x - pads[from].position.x, pads[to].position.z - pads[from].position.z)
	var flight := 0.347 + 0.117 * span.length()
	var land := u - TAKEOFF - flight
	splash = smoothstep(0.0, 0.48, land) * (1.0 - smoothstep(1.12, 2.11, land))
	var t := clampf((u - TAKEOFF) / flight, 0.0, 1.0)
	var heading := atan2(span.x, span.y)
	flies.hunt(jump, pads[to].position, heading, time - u, jump_time(jump + 1))
	flies.track(time, pads[to].position, heading)
	var next := pads[after].position - pads[to].position
	var turn := angle_difference(heading, atan2(next.x, next.z))
	if after == from:
		turn = -sign_x * PI
	var arc := 4.0 * t * (1.0 - t)
	var height := 0.79 + span.length() * 0.14
	var yaw := heading
	var tip := arc * lerpf(-0.93, 0.88, t)
	var offset := Vector3.ZERO
	var load := compress(u - TAKEOFF)
	var kick := smoothstep(-0.033, 0.09, u - TAKEOFF) * (1.0 - smoothstep(0.26, 0.8, t))
	var reach := smoothstep(0.37, 0.78, t) * (1.0 - smoothstep(0.0, 0.11, land))
	var impact := cushion(land)
	var dip := rebound(land)
	var turn_time := time - jump_time(jump + 1) + TURN_START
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
	frog.rotation = Vector3(tip - 0.14 * balance + 0.17 * impact + 0.10 * load, yaw, -sign_x * 0.071 * sin(turn_time * 7.0) * balance)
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
