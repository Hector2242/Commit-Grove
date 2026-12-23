extends Node2D
## An anchored flower bed plus a visitor on the same design grid at any resolution.
const Pollinator := preload("res://world/habitats/pollinator.gd")
const Pixels := preload("res://world/pixel_view.gd")
const GROW_SECONDS := 2.25
const WIND := Color("e6ed91")
var zone := 0
var anchor := Vector3.ZERO
var still := false
var guest: Pollinator
var pollinated := true
var stage := 0
var variant := -1
var reaction := "silent"
var leader: Node2D
var rng := RandomNumberGenerator.new()
var mode := ""
var visitor_at := Vector3.ZERO
var velocity := Vector3.ZERO
var destination := Vector3.ZERO
var refuge := Vector3.ZERO
var blossom := -1
var depleted := PackedFloat32Array()
var visitor_clock := 0.0
var decision := 0.0
var flying := false
var visible_guest := false
var heading := 1.0
var elapsed := 0.0
var flowers := preload("res://world/habitats/flower_bed.gd").new()
var start_stage := 0.0
var growth := 0.0
var breeze := 0.0


func _ready() -> void:
	add_child(flowers)
	visibility_changed.connect(func(): flowers.visible = is_visible_in_tree() and stage > 0)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func place(camera: Camera3D) -> void:
	position = camera.unproject_position(anchor)
	scale = Vector2.ONE * Pixels.detail_scale(camera)
	queue_redraw()


func show_stage(next: int, style: int, effect: String) -> void:
	var previous := stage
	stage = next
	visible = stage > 0
	flowers.visible = is_visible_in_tree() and visible
	if not visible:
		growth = 0.0
		return
	if style != variant:
		guest = Pollinator.new(zone, style)
		flowers.palette(style)
		variant = style
	elif next == growth and effect == "silent" and not still and reaction != "replay":
		return
	if not still and shares_visitor():
		sync_visitor()
		update_growth()
		return
	reaction = effect
	start_stage = stage
	if not still and effect == "day":
		start_stage = growth if growth < stage else maxf(0.0, stage - 1.0)
	elif not still and effect in ["replay", "preview"]:
		start_stage = 0.0

	if previous < 4 or next < 4 or effect in ["preview","replay"]:
		mode = ""
		visible_guest = false
		flying = false
		velocity = Vector3.ZERO
		visitor_clock = 0.0
		depleted.resize(flowers.tips.size())
		depleted.fill(-10.0)
		rng.seed = int(anchor.x*271.0+anchor.z*687.0)+9472
		refuge = Vector3(-2.7 if zone == 0 else 2.7,1.4,0.34)
		refuge.x += rng.randf_range(-0.42,0.42)
	elapsed = 0.0
	update_growth()


func _process(delta: float) -> void:
	if not visible or still:
		return
	if shares_visitor():
		sync_visitor()
	else:
		elapsed += delta
		visitor_clock += delta
		visitor_step(minf(delta,0.2))
	update_growth()


func shares_visitor() -> bool:
	return is_instance_valid(leader) and leader.stage == stage and leader.variant == variant


func sync_visitor() -> void:
	elapsed = leader.elapsed
	start_stage = leader.start_stage
	reaction = leader.reaction
	visitor_at = leader.visitor_at
	blossom = leader.blossom
	flying = leader.flying
	visible_guest = leader.visible_guest
	heading = leader.heading


func update_growth() -> void:
	var part := smoothstep(0.0, GROW_SECONDS, elapsed)
	growth = stage if still else lerpf(start_stage, stage, part)
	breeze = 0.0
	if not still and reaction != "silent":
		breeze = sin(PI * smoothstep(0.1, 2.0, elapsed))
	flowers.paint.set_shader_parameter("stage", growth)
	flowers.paint.set_shader_parameter("clock", elapsed)
	flowers.paint.set_shader_parameter("gust", breeze)
	if pollinated and (stage >= 4 or (reaction != "silent" and elapsed < 4.8) or elapsed == 0.0):
		queue_redraw()


func _draw() -> void:
	if not visible or guest == null or not pollinated:
		return
	# Mature beds already sway in 3D, where the herd can occlude them.
	# Reserve the seed-head cue for plots without established blossoms.
	if stage < 4 and not still and reaction != "silent" and elapsed < 2.5:
		draw_breeze(elapsed)
	if stage >= 4:
		draw_visitor(elapsed)


func draw_breeze(t: float) -> void:
	# A ripple of bending tips and seed heads runs into the patch from upwind.
	for i in 15:
		var x := 46 - i * 4 if zone != 1 else -46 + i * 4
		var u := (t - i * 0.065) * 1.2
		if u <= 0 or u >= 1:
			continue
		var amount := sin(u * PI)
		var start := Vector2(x, 4 + 2 * sin(i * 7.1)).round()
		var tip := start + Vector2(-4.0 * amount, -6.0 * amount).round()
		draw_line(start, tip, Color("a3bf58"), 1.0)
		draw_rect(Rect2(tip, Vector2(2, 1)), WIND)
	for i in 6:
		var u := (t - i * 0.16) * 0.66
		if u <= 0 or u >= 1:
			continue
		var x := lerpf(33.0, -27.0, u)
		var y := -3.0 - sin(u * PI) * (8.0 + i * 3.0) + 2.0 * sin(i * 2.0 + u * 6.0)
		draw_rect(Rect2(Vector2(x, y).round(), Vector2(1 + i % 2, 1)), Color("fff1a5"))


func visitor_step(dt: float) -> void:
	if not pollinated or stage < 4:
		flying = false
		visible_guest = false
		return
	var world: Node = get_parent().get_parent()
	var weather = world.weather
	var daylight: float = world.lighting.phase.x
	var threat := false
	if weather.nest and weather.nest.parent_bird and weather.nest.parent_bird.is_visible_in_tree():
		threat = weather.nest.parent_bird.global_position.distance_squared_to(anchor+visitor_at)<4.0
	var safe: bool = (daylight > 0.28 or reaction == "replay") and weather.rain < 0.58 and not threat
	if not safe:
		if mode != "hide":
			mode = "hide"
			blossom = -1
			destination = refuge
		flying = visible_guest
	elif mode == "hide" or mode.is_empty():
		if not visible_guest:
			visitor_at = refuge
		mode = "seek"
		flying = true
		visible_guest = true
		decision = 0.0
	if mode == "drink":
		visitor_at = bloom_at(blossom)
		decision -= dt
		if decision > 0.0:
			return
		depleted[blossom] = visitor_clock
		blossom = -1
		mode = "seek"
		flying = true
		decision = 0.0
	if mode == "wait":
		if decision > 0.0:
			decision -= dt
			return
		mode = "seek"
		flying = true
	if mode == "seek":
		decision -= dt
		if blossom < 0 and decision <= 0.0:
			choose_bloom(weather.wind)
		if blossom >= 0:
			destination = bloom_at(blossom)
	if not flying:
		return
	var drift := Vector3(weather.wind*0.18,0.0,0.0)
	var speed: float = [2.5,3.4,4.4][zone]
	var to_target := destination-visitor_at
	var intent := (to_target*5.2).limit_length(speed)
	velocity = velocity.lerp(intent,1.0-exp(-dt*8.6))
	visitor_at += (velocity+drift)*dt
	heading = signf(velocity.x) if absf(velocity.x) > 0.13 else heading
	if to_target.length_squared() < 0.018 and (blossom >= 0 or mode in ["hide","recover"]):
		flying = false
		velocity = Vector3.ZERO
		if mode == "hide":
			visible_guest = false
		elif mode == "recover":
			visible_guest = false
			mode = "wait"
			decision = rng.randf_range(1.4,2.6)
		else:
			mode = "drink"
			decision = rng.randf_range(0.75,2.2)


func choose_bloom(wind: float) -> void:
	var best := -INF
	blossom = -1
	for i in flowers.tips.size():
		var phase := float((i+5)%7)/6.0
		var openness := smoothstep(2.3+phase*1.87,3.21+phase*1.76,growth)
		if openness < 0.35:
			continue
		var supply := clampf((visitor_clock-depleted[i])/7.5,0.0,1.0)
		if supply <= 0.24:
			continue
		var target := bloom_at(i)
		var reach := visitor_at.distance_to(target)
		var score := openness*(0.2+supply)-0.22*reach-wind*target.y*0.12+rng.randf_range(0.0,0.22)
		if score > best:
			best = score
			blossom = i
	if blossom < 0:
		if growth < stage-0.05:
			destination = refuge.lerp(Vector3(0.0,1.5,0.0),0.66)
		else:
			mode = "recover"
			destination = refuge
	else:
		visible_guest = true
	decision = rng.randf_range(0.51,1.09)


func bloom_at(index: int) -> Vector3:
	var root: Vector3 = flowers.roots[index]
	var phase := float((index+5)%7)/6.0
	var tip: Vector3 = root.lerp(flowers.tips[index],smoothstep(0.68,3.38,growth-phase*0.44))
	var wind := 0.037*sin(elapsed*1.83+root.x*2.5+root.z)+0.013*sin(elapsed*3.1+phase*4.0)
	tip.x += (wind-breeze*0.12)*pow(tip.y-root.y,2.0)
	return tip


func draw_visitor(t: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var motion := flying
	var at := visitor_at
	if still:
		at = bloom_at(2)
		motion = stage == 4
		if motion:
			at += Vector3(0.4 if zone == 0 else -0.4,0.23,0.0)
	elif not visible_guest:
		return
	var projection := anchor+at
	if camera.is_position_behind(projection):
		return
	var point := to_local(camera.unproject_position(projection))
	point.y -= [3.7,4.3,4.8][zone]
	var pose := 0.29+0.08*sin(t*3.1)
	if motion:
		pose = wingbeat(t)
		point += Vector2(sin(t*5.7)*1.8,cos(t*8.4)*1.7)
	guest.paint(self,point,pose,heading>0.0)


func wingbeat(t: float) -> float:
	return 0.55+0.44*sin(t*[21.0,51.0,43.0][zone])
