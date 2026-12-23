extends Node3D
## Local foraging, tracking and evasion share the same ground probes.

var terrain: Node
var rig: Skeleton3D
var player: AnimationPlayer
var mixer: AnimationTree
var model: Node3D
var is_wolf: bool
const Ground := preload("res://world/wildlife/ground_sense.gd")
const Needs := preload("res://world/wildlife/needs.gd")
var ground: Ground
var mind: Needs
var rng := RandomNumberGenerator.new()
var at: Vector2
var home: Vector2
var destination := Vector2.INF
var attention := Vector2.INF
var following := false
var escaping := false
var foraging := false
var speed := 0.0
var phase := 0.23
var last := -1.0
var visits := {}
var next_probe := 0.0
var tracked_at := Vector2.INF
var recheck := 0.0
var yaw := 0.0

var size: float
var head: int
var neck: int
var tail: int
var resting: Array[Transform3D] = []
var stride_time: float
var rest_time: float
var ground_shadow: MeshInstance3D


func setup(land: Node, animal: Node3D, wolf: bool, session: int) -> void:
	terrain = land
	is_wolf = wolf
	model = animal
	size = 1.09 if wolf else 0.55
	model.scale = Vector3.ONE * size
	rig = model.find_children("*", "Skeleton3D", true, false)[0]
	player = model.find_children("*", "AnimationPlayer", true, false)[0]
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	if wolf:
		model.rotation.y = PI * 0.5
		model.position.y = 0.69 * size
		head = rig.find_bone("Kopf_03")
		neck = rig.find_bone("Hals_013")
		tail = rig.find_bone("Schwanz_001_036")
		wolf_clips()
	else:
		head = rig.find_bone("head_012")
		neck = rig.find_bone("neck_011")
		tail = rig.find_bone("tail_01_04")
		player.play("Root|RunAnim")
		stride_time = player.current_animation_length
		# The raccoon only has a bounding clip. Combine its front and
		# rear stance frames for a planted pose between bounds.
		player.seek(stride_time * 0.70, true)
		for i in rig.get_bone_count():
			resting.append(rig.get_bone_pose(i))
		player.seek(stride_time * 0.268, true)
		for i in rig.get_bone_count():
			var joint := String(rig.get_bone_name(i))
			if joint.begins_with("shoulder") or joint.begins_with("front_") or joint.begins_with("f_"):
				resting[i] = rig.get_bone_pose(i)
	rng.seed = session ^ (502 if is_wolf else 870)
	mind = Needs.new("Wolf" if is_wolf else "Raccoon",session)
	ground = Ground.new(land,Rect2(Vector2(-14,-19),Vector2(29,30)))
	home = Vector2(11.9,-3.2) if is_wolf else Vector2(-1.25,5.09)
	at = home
	mind.home = home
	mind.water = Vector2(7.3,1.9) if is_wolf else Vector2(0.93,5.55)
	position = Vector3(at.x,terrain.height_at(at.x,at.y),at.y)
	yaw = -0.44 if is_wolf else 1.43
	add_shadow()


func add_shadow() -> void:
	var shade := ShaderMaterial.new()
	shade.shader = preload("res://world/wildlife/contact.gdshader")
	shade.set_shader_parameter("heights", terrain.height_texture)
	shade.set_shader_parameter("area", terrain.area_vector())
	var patch := PlaneMesh.new()
	patch.size = Vector2(0.86, 2.04) if is_wolf else Vector2(0.61, 1.05)
	patch.subdivide_depth = 4
	patch.subdivide_width = 2
	patch.material = shade
	ground_shadow = MeshInstance3D.new()
	add_child(ground_shadow)
	ground_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground_shadow.mesh = patch
	ground_shadow.position.z = 0.24 if is_wolf else 0.0


func wolf_clips() -> void:
	var tree := AnimationNodeBlendTree.new()
	stride_time = player.get_animation("02_walk").length
	rest_time = player.get_animation("04_Idle").length
	tree.add_node("Travel", AnimationNodeBlend2.new())
	for i in 2:
		var key := "Rest" if i == 0 else "Walk"
		var clip := AnimationNodeAnimation.new()
		clip.animation = "04_Idle" if i == 0 else "02_walk"
		tree.add_node(key, clip)
		tree.add_node(key + "Clock", AnimationNodeTimeSeek.new())
		tree.connect_node(key + "Clock", 0, key)
		tree.connect_node("Travel", i, key + "Clock")
	tree.connect_node("output", 0, "Travel")
	mixer = AnimationTree.new()
	mixer.tree_root = tree
	mixer.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	model.add_child(mixer)
	mixer.anim_player = mixer.get_path_to(player)
	mixer.active = true


func choose_goal(t: float, target: Vector2, flee: bool) -> Vector2:
	var desired := at.direction_to(target) if target.is_finite() else Vector2(sin(yaw),cos(yaw))
	if flee:
		desired = -desired
	var reach := 0.54 if is_wolf else 0.27
	var width := 0.33 if is_wolf else 0.22
	var best := -INF
	var result := Vector2.INF
	for i in 18:
		var angle := (1.0 if i % 2 == 1 else -1.0) * ceilf(i / 2.0) * 0.35
		var heading := desired.rotated(angle)
		var distance := rng.randf_range(1.75,3.65) if is_wolf else rng.randf_range(0.85,2.25)
		if target.is_finite() and not flee:
			distance = minf(distance,maxf(0.38,at.distance_to(target)))
		var p := at + heading * distance
		if not ground.stance(p,heading,reach,width) or not ground.clear_segment(at,p,reach,width):
			continue
		var freshness := smoothstep(0.0,25.0,t-float(visits.get(Vector2i(p.round()),-30.0)))
		var score := freshness * 0.70 - absf(angle)*0.35 + rng.randf()*0.32
		if target.is_finite():
			score += (target.distance_to(at)-target.distance_to(p)) * (-1.12 if flee else 0.88)
		elif not is_wolf:
			score -= absf(terrain.height_at(p.x,p.y)-0.52)*1.05
		if score > best:
			best = score
			result = p
	return result


func pose(seconds: float, target: Vector2, danger: Vector2, light: float, wet: float, active: bool, live := false, go_home := false) -> void:
	var dt := clampf(seconds-last,0.0,0.20) if active and last >= 0.0 else 0.0
	last = seconds
	if dt > 0.0:
		var threatened := danger.is_finite()
		var was_following := following
		following = is_wolf and target.is_finite() and not threatened
		attention = target if following else danger
		mind.review(seconds,at,speed>0.18,foraging and speed<0.18 and not threatened,1.0 if threatened else 0.0,light,wet,0.0)
		var rest := not threatened and mind.action in ["rest","shelter","shade"] and at.distance_to(home)<1.3
		var stand := following and at.distance_to(target)<(2.8 if live else 0.67)
		if threatened or mind.hunger<0.32:
			foraging = false
		rest = rest or foraging or (go_home and at.distance_to(home)<1.3)
		if following != was_following or threatened != escaping:
			destination = Vector2.INF
		escaping = threatened
		if following and destination.is_finite() and seconds>=recheck:
			if tracked_at.is_finite() and tracked_at.distance_squared_to(target)>2.15 and at.direction_to(destination).dot(at.direction_to(target))<0.66:
				destination = Vector2.INF
			recheck = seconds+0.37
		if not stand and not rest and not destination.is_finite() and seconds >= next_probe:
			var aim := attention if attention.is_finite() else mind.destination()
			if go_home:
				aim = home
			if not aim.is_finite() and at.distance_to(home) > (10.0 if is_wolf else 5.0):
				aim = home
			destination = choose_goal(seconds,aim,threatened)
			tracked_at = target
			next_probe = seconds+(0.28 if not destination.is_finite() else 0.0)
		var walking := destination.is_finite() and not stand and not rest
		var pace := 1.25 if is_wolf else 1.88
		if following:
			pace = 1.83
		elif threatened:
			pace *= 1.32
		if walking:
			var direction := at.direction_to(destination)
			var bearing := atan2(direction.x,direction.y)
			yaw = lerp_angle(yaw,bearing,1.0-exp(-dt*5.0))
			pace *= 1.0-smoothstep(0.23,1.25,absf(angle_difference(yaw,bearing)))
			pace *= smoothstep(0.03,0.43,at.distance_to(destination))
		speed = move_toward(speed,pace if walking else 0.0,dt*3.7)
		if walking:
			var next := at.move_toward(destination,speed*dt)
			phase = fposmod(phase+at.distance_to(next)/(size*(1.03 if is_wolf else 1.83)),1.0)
			at = next
			if at.distance_squared_to(destination) <= 0.0144:
				var patch := Vector2i(at.round())
				var fresh := seconds-float(visits.get(patch,-INF)) > 25.0
				var bank: float = terrain.height_at(at.x,at.y)
				foraging = not is_wolf and not threatened and mind.hunger>0.51 and fresh and bank<0.78
				visits[patch] = seconds
				if visits.size()>24:
					visits.erase(visits.keys()[0])
				destination = Vector2.INF
	var axis := Vector2(sin(yaw),cos(yaw)) * (0.55 if is_wolf else 0.24)
	var front: float = terrain.height_at(at.x+axis.x,at.y+axis.y)
	var back: float = terrain.height_at(at.x-axis.x,at.y-axis.y)
	position = Vector3(at.x,(front+back)*0.5,at.y)
	rotation = Vector3(-atan2(front-back,2.0*axis.length()),yaw,0.0)
	var walk := smoothstep(0.0,1.1,speed)
	if is_wolf:
		mixer.set("parameters/WalkClock/seek_request",phase*stride_time)
		mixer.set("parameters/RestClock/seek_request",fposmod(seconds,rest_time))
		mixer.set("parameters/Travel/blend_amount",walk)
		mixer.advance(0.0)
	else:
		player.seek(phase*stride_time,true)
		if walk < 1.0:
			for i in rig.get_bone_count():
				rig.set_bone_pose(i,resting[i].interpolate_with(rig.get_bone_pose(i),walk))
			turn(rig.find_bone("spine_01_08"),Vector3.RIGHT,(1.0-walk)*0.113)
	var sniff := (1.0-walk)*(0.58+0.28*sin(seconds*2.68)+0.09*sin(seconds*8.5))
	var gaze := (1.0-walk*0.8)*(0.42*sin(seconds*1.91)+0.18*sin(seconds*3.24))
	if attention.is_finite():
		var toward := attention-at
		gaze = clampf(angle_difference(yaw,atan2(toward.x,toward.y)),-0.82,0.82)
		sniff = -0.29 if not is_wolf or live else (1.0-walk)*(0.9+0.32*sin(seconds*5.7))
	turn(neck,Vector3.RIGHT,sniff*(0.39 if is_wolf else 0.74))
	turn(head,Vector3.RIGHT,sniff*0.39)
	turn(head,Vector3.UP,gaze)
	turn(tail,Vector3.UP,0.18*sin(2.7*seconds)+0.069*cos(3.6*seconds))
	if is_wolf:
		turn(neck,Vector3.UP,gaze*0.38)
		turn(tail,Vector3.RIGHT,0.08*cos(1.63*seconds))


# Apply a local yaw or pitch after sampling the source pose. The two
# artists used different bone axes and very different units.
func turn(bone: int, axis: Vector3, angle: float) -> void:
	if bone < 0:
		return
	var basis := (global_basis.inverse() * rig.global_basis * rig.get_bone_global_pose(bone).basis).orthonormalized()
	var change := Quaternion(basis.inverse() * axis, angle)
	rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone) * change)
