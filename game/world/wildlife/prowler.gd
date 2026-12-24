extends Node3D
## Draws the wolf or the raccoon from the state of its creature.gd. Both come with animation
## clips of their own, so the clips do the running and this only picks, blends and aims them.
const Creature := preload("res://world/wildlife/creature.gd")
const Forms := preload("res://world/nest/forms.gd")
## Seconds into the sit clip. It settles by SEATED, holds, and rises after it.
const SEATED := 2.45
const RISEN := 4.45

var life: Creature
var terrain: Node
var rig: Skeleton3D
var player: AnimationPlayer
var mixer: AnimationTree
var model: Node3D
var is_wolf: bool
var head: int
var neck: int
var tail: int
var resting: Array[Transform3D] = []
var stride_time: float
var rest_time: float
var gait_length := {}
var sit_clock := 0.0
var washing := 0.0
## The mussel it has fished out and turns over in its hands.
var find: MeshInstance3D
var last := 0.0
var ground_shadow: MeshInstance3D


func setup(land: Node, animal: Node3D, body: Creature) -> void:
	terrain = land
	life = body
	is_wolf = body.kind == "Wolf"
	model = animal
	model.scale = Vector3.ONE * life.size
	rig = model.find_children("*", "Skeleton3D", true, false)[0]
	player = model.find_children("*", "AnimationPlayer", true, false)[0]
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	if is_wolf:
		model.rotation.y = PI * 0.5
		model.position.y = 0.69 * life.size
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
		var shell := Forms.new()
		shell.oval(Vector3.ZERO, Vector3(0.066, 0.032, 0.044), Color("fff1d8"), 8)
		find = shell.finish(self, "Mussel")
		Forms.glow(self, 0.55)
		find.visible = false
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
	# The pack's other clips: a run, a low stalk, and a sit with its own way
	# down and up. Each one is laid over the walk by how much it applies.
	var under := "Travel"
	for extra: Array in [["Run", "01_Run"], ["Creep", "03_creep"], ["Sit", "05_site"]]:
		var clip := AnimationNodeAnimation.new()
		clip.animation = extra[1]
		gait_length[extra[0]] = player.get_animation(extra[1]).length
		tree.add_node(extra[0], clip)
		tree.add_node(extra[0] + "Clock", AnimationNodeTimeSeek.new())
		tree.connect_node(extra[0] + "Clock", 0, extra[0])
		tree.add_node(extra[0] + "Mix", AnimationNodeBlend2.new())
		tree.connect_node(extra[0] + "Mix", 0, under)
		tree.connect_node(extra[0] + "Mix", 1, extra[0] + "Clock")
		under = extra[0] + "Mix"
	tree.connect_node("output", 0, under)
	mixer = AnimationTree.new()
	mixer.tree_root = tree
	mixer.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	model.add_child(mixer)
	mixer.anim_player = mixer.get_path_to(player)
	mixer.active = true


func pose() -> void:
	var seconds := life.clock
	var dt := clampf(seconds - last, 0.0, 0.2)
	last = seconds
	var axis := life.forward() * (0.55 if is_wolf else 0.24)
	var front: float = terrain.height_at(life.at.x + axis.x, life.at.y + axis.y)
	var back: float = terrain.height_at(life.at.x - axis.x, life.at.y - axis.y)
	position = Vector3(life.at.x, (front + back) * 0.5, life.at.y)
	rotation = Vector3(-atan2(front - back, 2.0 * axis.length()), life.yaw, 0.0)
	var walk := clampf(life.stride + 0.7 * life.stepping, 0.0, 1.0)
	var phase := fposmod(life.n, 1.0)
	# Lying down borrows the sit clip, sunk a little lower.
	var seated := life.wants_seat or life.seat > 0.02 or life.bed > 0.02
	if is_wolf:
		if seated and life.speed < 0.05 and (life.wants_seat or life.wants_bed):
			sit_clock = minf(sit_clock + dt, SEATED)
		elif sit_clock > 0.0:
			sit_clock = maxf(sit_clock, SEATED + 0.6) + dt if sit_clock > SEATED * 0.6 else sit_clock - dt
			if sit_clock >= RISEN or sit_clock <= 0.0:
				sit_clock = 0.0
		mixer.set("parameters/WalkClock/seek_request", phase * stride_time)
		mixer.set("parameters/RestClock/seek_request", fposmod(seconds, rest_time))
		mixer.set("parameters/Travel/blend_amount", walk)
		mixer.set("parameters/RunClock/seek_request", phase * gait_length.Run)
		mixer.set("parameters/RunMix/blend_amount", life.bounding)
		mixer.set("parameters/CreepClock/seek_request", phase * gait_length.Creep)
		mixer.set("parameters/CreepMix/blend_amount", smoothstep(0.0, 1.0, life.crouch))
		mixer.set("parameters/SitClock/seek_request", sit_clock if sit_clock < SEATED else maxf(sit_clock, SEATED))
		mixer.set("parameters/SitMix/blend_amount", smoothstep(0.0, 0.3, sit_clock) * (1.0 - smoothstep(RISEN - 0.35, RISEN, sit_clock)))
		mixer.advance(0.0)
	else:
		player.seek(phase * stride_time, true)
		if walk < 1.0:
			for i in rig.get_bone_count():
				rig.set_bone_pose(i, resting[i].interpolate_with(rig.get_bone_pose(i), walk))
			turn(rig.find_bone("spine_01_08"), Vector3.RIGHT, (1.0 - walk) * (0.113 + 0.10 * life.sniff))
	var busy := life.sniff
	var sniffing := busy * (0.72 + 0.20 * sin(seconds * 2.7) + 0.09 * sin(seconds * 8.5)) + (1.0 - busy) * (1.0 - walk) * 0.10 * sin(seconds * 1.1)
	var gaze := life.look * (1.0 - 0.6 * busy)
	var sitting := smoothstep(0.4, 1.6, sit_clock) if sit_clock <= SEATED else 1.0 - smoothstep(SEATED + 0.6, RISEN, sit_clock)
	sniffing *= 1.0 - 0.85 * maxf(sitting, life.crouch * 0.7)
	# Its hands see for it. The face stays up, or nobody would ever see either of them.
	washing = move_toward(washing, float(not is_wolf and life.drinking and life.speed < 0.1), dt * 1.6)
	sniffing *= 1.0 - 0.86 * smoothstep(0.0, 1.0, washing)
	turn(neck, Vector3.RIGHT, sniffing * (0.39 if is_wolf else 0.74))
	turn(head, Vector3.RIGHT, sniffing * 0.39)
	turn(head, Vector3.UP, gaze * 0.75)
	turn(tail, Vector3.UP, 0.18 * sin(2.7 * seconds) + 0.069 * cos(3.6 * seconds))
	if washing > 0.0:
		wash(seconds, smoothstep(0.0, 1.0, washing))
	elif find:
		find.visible = false
	if is_wolf:
		turn(neck, Vector3.UP, gaze * 0.45)
		turn(tail, Vector3.RIGHT, 0.08 * cos(1.63 * seconds))
		if life.howl > 0.0:
			var call := smoothstep(0.0, 1.0, life.howl)
			turn(neck, Vector3.RIGHT, -0.86 * call)
			turn(head, Vector3.RIGHT, -0.98 * call + 0.03 * sin(seconds * 27.0) * smoothstep(0.7, 1.0, life.howl))


## How far its hands are out of the water: down for three seconds, up for two.
static func inspecting(seconds: float) -> float:
	var beat := fposmod(seconds, 5.0)
	return smoothstep(2.9, 3.35, beat) * (1.0 - smoothstep(4.75, 5.0, beat))


## Back on its haunches at the edge of the water, like a little old man over a basin. Both hands
## feel about on the bottom while the eyes are somewhere else entirely. Then up comes a mussel, and
## it is rolled between the palms right under the nose.
func wash(seconds: float, much: float) -> void:
	var up := inspecting(seconds)
	position.y -= 0.15 * much
	turn(rig.find_bone("spine_01_08"), Vector3.RIGHT, -much * (0.56 + 0.24 * up))
	turn(rig.find_bone("spine_02_09"), Vector3.RIGHT, -much * (0.10 + 0.22 * up))
	for side: float in [-1.0, 1.0]:
		var rub := sin(seconds * 11.0 + (0.0 if side > 0.0 else PI))
		var name := "L" if side > 0.0 else "R"
		var left := side > 0.0
		var thigh := rig.find_bone("front_thigh_%s_%s" % [name, "015" if left else "027"])
		var shin := rig.find_bone("front_shin_%s_%s" % [name, "016" if left else "028"])
		turn(thigh, Vector3.RIGHT, much * lerpf(0.06 + 0.30 * rub, 0.12 + 0.13 * rub, up))
		turn(thigh, Vector3.UP, much * side * lerpf(-0.10, -0.26, up))
		turn(shin, Vector3.RIGHT, much * lerpf(-0.10 - 0.26 * rub, -0.88 + 0.22 * rub, up))
		# The hind feet come forward on either side of the belly.
		turn(rig.find_bone("thigh_%s_%s" % [name, "039" if left else "051"]), Vector3.RIGHT, -0.98 * much)
		turn(rig.find_bone("shin_%s_%s" % [name, "040" if left else "052"]), Vector3.RIGHT, 0.98 * much)
	turn(neck, Vector3.RIGHT, much * (0.30 - 0.06 * up))
	turn(head, Vector3.UP, much * (1.0 - up) * 0.62 * sin(seconds * 0.9))
	turn(head, Vector3.RIGHT, much * (0.16 + 0.12 * up + 0.05 * up * sin(seconds * 11.0)))
	var palms := Vector3.ZERO
	for bone: String in ["f_middle_00_L_022", "f_middle_00_R_034"]:
		palms += 0.5 * (rig.global_transform * rig.get_bone_global_pose(rig.find_bone(bone)).origin)
	find.visible = much > 0.5 and up > 0.02
	find.position = to_local(palms) + Vector3(0.0, 0.028, 0.018)
	find.rotation = Vector3(0.7 * sin(seconds * 11.0), 0.0, 0.5 * sin(seconds * 5.5))


# Apply a local yaw or pitch after sampling the source pose. The two
# artists used different bone axes and very different units.
func turn(bone: int, axis: Vector3, angle: float) -> void:
	if bone < 0:
		return
	var basis := (global_basis.inverse() * rig.global_basis * rig.get_bone_global_pose(bone).basis).orthonormalized()
	var change := Quaternion(basis.inverse() * axis, angle)
	rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone) * change)
