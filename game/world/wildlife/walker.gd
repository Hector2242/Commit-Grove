extends Node3D
## One route per animal. The same world clock drives travel, footfalls and rests.
const Deer := preload("res://art/wildlife/deer.glb")
const Bear := preload("res://art/wildlife/bear.glb")
const Antlers := preload("res://art/wildlife/antlers.glb")
const Coat := preload("res://world/wildlife/deer.gdshader")
const Fur := preload("res://world/wildlife/bear.gdshader")
const DeerLeg := preload("res://world/wildlife/deer_leg.gd")
const Trail := preload("res://world/wildlife/trail.gd")
const Salmon := preload("res://world/wildlife/salmon.gd")
const PAWS := ["rear_left", "front_left", "rear_right", "front_right"]
var trail: Trail
var terrain: Node
var size: float
var fur: ShaderMaterial
var school: Salmon
var mixer: AnimationTree
var lengths := {}
var legs: Array[DeerLeg] = []
var skeleton: Skeleton3D
var back: int
var model: Node3D
var contacts := MultiMesh.new()
var foot_positions := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
var layers: Array[ShaderMaterial] = []
var visibility_amount := 1.0
var pose_time := 0.
var muzzle_materials: Array[ShaderMaterial] = []


func setup(ground: Node, kind: String, scale_factor: float, leader: Trail = null, session := 0) -> void:
	terrain = ground
	trail = Trail.new(ground, kind, leader, session)
	size = scale_factor
	name = kind
	model = Bear.instantiate() if kind == "Bear" else Deer.instantiate()
	add_child(model)
	var mesh: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
	mesh.extra_cull_margin = 2.0
	if kind == "Bear":
		school = Salmon.new()
		school.shoal = trail.shoal
		add_child(school)
		visibility_changed.connect(func(): school.visible = is_visible_in_tree())
		fur = ShaderMaterial.new()
		fur.shader = Fur
		layers.append(fur)
		mesh.material_override = fur
	else:
		setup_deer(mesh, kind == "Buck")
	add_coat(mesh)
	setup_contacts()
	model.scale = Vector3.ONE * size
	if not fur:
		model.scale.x *= 1.10


func setup_contacts() -> void:
	var shade := ShaderMaterial.new()
	layers.append(shade)
	shade.shader = preload("res://world/wildlife/contact.gdshader")
	shade.set_shader_parameter("heights", terrain.height_texture)
	var area: Rect2 = terrain.AREA
	shade.set_shader_parameter("area", Vector4(area.position.x, area.position.y, area.size.x, area.size.y))
	var patch := PlaneMesh.new()
	patch.size = Vector2(2.95, 3.55) * size if fur else Vector2(0.64, 0.83) * size
	patch.subdivide_depth = 2
	patch.subdivide_width = 2
	patch.material = shade
	contacts.transform_format = MultiMesh.TRANSFORM_3D
	contacts.mesh = patch
	contacts.instance_count = 4
	var marks := MultiMeshInstance3D.new()
	marks.top_level = true
	marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marks.multimesh = contacts
	add_child(marks)


func contact_shadow(index: int, mark: Vector4) -> void:
	var at := Vector3(mark.x, mark.y, mark.z)
	foot_positions[index] = at
	contacts.set_instance_transform(index, Transform3D(Basis(Vector3.UP, mark.w), at))


# Both layers share the animal's pose and lighting. The base body alone
# casts a shadow, keeping the fine tips out of the shadow map.
func add_coat(body: MeshInstance3D) -> void:
	var coat := MeshInstance3D.new()
	coat.name = "GuardHairs"
	body.add_child(coat)
	coat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	coat.extra_cull_margin = body.extra_cull_margin
	if fur:
		coat.mesh = preload("res://art/wildlife/bear_coat.res")
		coat.material_override = fur
	else:
		coat.mesh = preload("res://art/wildlife/deer_coat.res")
		coat.skin = body.skin
		coat.skeleton = coat.get_path_to(skeleton)
		coat.material_override = body.get_surface_override_material(1)


func setup_deer(mesh: MeshInstance3D, buck: bool) -> void:
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	var player: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
	setup_clips(player)
	back = skeleton.find_bone("Back")
	var rig := model.global_transform.affine_inverse() * skeleton.global_transform
	for front in [true, false]:
		for left in [true, false]:
			legs.append(DeerLeg.new(skeleton, rig, front, left))
	for i in mesh.mesh.get_surface_count():
		var mat := marking(i, buck)
		mesh.set_surface_override_material(i, mat)
		if i in [0, 1, 3]:
			muzzle_materials.append(mat)
	if buck:
		# Antlers were built in the original deer's rest pose. Undo the head's
		# bind transform once, including the centimetre conversion in the GLB.
		var head := BoneAttachment3D.new()
		skeleton.add_child(head)
		head.bone_name = "Head"
		var rack := Antlers.instantiate()
		head.add_child(rack)
		var bind := skeleton.global_transform * skeleton.get_bone_global_rest(head.bone_idx)
		rack.transform = bind.affine_inverse() * model.global_transform
		var horn: MeshInstance3D = rack.find_children("*", "MeshInstance3D", true, false)[0]
		horn.material_override = marking(7, true)


func marking(index: int, buck: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = Coat
	layers.append(mat)
	mat.set_shader_parameter("marking", index)
	mat.set_shader_parameter("buck", buck)
	return mat


func emerge(amount: float) -> void:
	visible = amount > 0.0
	if visibility_amount == amount:
		return
	visibility_amount = amount
	for mat in layers:
		mat.set_shader_parameter("emergence", amount)


func pose(time: float, attention := 0.0, listen := 0.0) -> void:
	pose_time = time
	var leg := trail.outing(time)
	var route := leg.sample(time)
	var spot := Vector2(route.x, route.y)
	var axis := Vector2(sin(route.z), cos(route.z))
	var span := size * (3.7 if fur else 1.2)
	var fore := spot + span * axis
	var rear := spot - span * axis
	var high: float = terrain.height_at(fore.x, fore.y)
	var low: float = terrain.height_at(rear.x, rear.y)
	position = Vector3(spot.x, (high + low) * 0.5, spot.y)
	rotation = Vector3(clampf(atan2(low - high, 2.0 * span), -0.25, 0.25), route.z, 0.0)
	var t := time - leg.start
	var wait := t - leg.turn - leg.travel
	var n := trail.cycle(time)
	var stride := smoothstep(leg.turn - 0.27, leg.turn + 0.42, t) * (1.0 - smoothstep(-0.50, 0.23, wait))
	var stepping := smoothstep(0.0, 0.35, t) * (1.0 - smoothstep(leg.turn - 0.27, leg.turn + 0.42, t))
	if leg.travel == 0.0:
		stride = 0.0
		stepping = 0.0
	# The neck anticipates the turn while the shoulders follow more slowly.
	var ahead := angle_difference(route.z, trail.route(time + 0.52).z)
	var behind := angle_difference(trail.route(time - 0.42).z, route.z)
	# Look along the curve before checking on a companion again. Combining
	# both rotations at full strength makes the rack whip across the screen.
	var turning := smoothstep(0.16, 0.90, absf(ahead) + absf(behind))
	attention *= 1.0 - 0.94 * turning * (1.0 - listen)
	# Anticipate a change with the neck. As the body catches up, the
	# head counter-rotates so the gaze settles before the final step.
	var leading := 0.44 * tanh(1.52 * ahead + 0.32 * behind)
	if fur:
		fur.set_shader_parameter("hip_lag", 0.41 * tanh(behind))
		fur.set_shader_parameter("banking", tanh(1.6 * (ahead + behind)))
		pose_bear(time, n, wait, stride, stepping, leading, leg, attention, listen)
	else:
		pose_deer(time, n, wait, stride, stepping, leading, leg, attention, listen)


func pose_bear(time: float, n: float, wait: float, stride: float, stepping: float, leading: float, leg: Trail.Outing, attention: float, listen: float) -> void:
	var lower := smoothstep(0.12, 1.25, wait) * (1.0 - smoothstep(leg.pause - 1.39, leg.pause - 0.12, wait))
	if leg.alert:
		lower = 0.0
	lower *= 1.0 - listen
	var scent := 0.5 + 0.5 * sin(wait * 3.2 + sin(wait * 2.6))
	# Let the movement travel from the shoulder into the neck. Use the
	# same rotated jaw point for both the shader and the caught fish.
	school.sample(time, leg, self)
	var bait := school.focus
	var sleep := smoothstep(0.13,1.76,wait)*(1.-smoothstep(leg.pause-1.84,leg.pause-0.08,wait)) if leg.sleep else 0.
	fur.set_shader_parameter("sleeping",sleep)
	var dip := school.plunge
	var sniff := lower * (0.91 - 0.069 * scent)
	var look := leading * 1.22 + attention * (1.0 - lower) + lower * (0.15 * sin(wait * 1.98) - 0.12)
	if leg.fishing and wait>0.0:
		# Follow the school between strikes. Lift the muzzle to scan
		# when the fish scatter, then settle back over the shallows.
		var watch := smoothstep(0.,0.86,wait)*smoothstep(0.,1.1,leg.pause-wait)
		look = lerpf(look,0.73*attention+0.15*sin(wait*1.45+scent),watch)
		sniff = lerpf(sniff,0.26+0.38*listen+0.10*scent,watch)
	# A backward step shifts weight rearward before the forelimbs turn.
	# The nose stays level, then dips to pick up the trail through the arc.
	var reversing := 0.0
	if leg.reverse_step > 0.0:
		var u := (time - leg.start) / leg.turn
		reversing = smoothstep(0.0, 0.15, u) * (1.0 - smoothstep(0.28, 0.48, u))
		sniff += 0.26 * smoothstep(0.19, 0.47, u) * (1.0 - smoothstep(0.58, 0.91, u))
		look += 0.18 * reversing
	fur.set_shader_parameter("backing", reversing)
	var breath := sin(time * 2.3)
	sniff = lerpf(sniff, 0.58 - 0.61 * school.lift + 0.116 * school.chew + 0.32 * dip, bait)
	look = lerpf(look, school.steer + school.lift * (0.14 + 0.10 * sin(time * 5.7)), bait)
	var gulp := 0.0
	var throat := 0.0
	if school.pass_by.hooked:
		var age := time - school.pass_by.strike
		# Regrip the fish, tilt the muzzle up to swallow, then settle.
		var grip := smoothstep(0.50, 0.88, age) * (1.0 - smoothstep(0.93, 1.35, age))
		gulp = smoothstep(1.77, 2.21, age) * (1.0 - smoothstep(2.56, 3.02, age))
		sniff += 0.095 * grip - 0.34 * gulp + 0.08 * smoothstep(2.56, 2.94, age) * (1.0 - smoothstep(2.94, 3.18, age))
		look += 0.11 * grip - 0.16 * gulp
		throat = smoothstep(2.11, 2.44, age) * (1.0 - smoothstep(2.49, 2.81, age))
	fur.set_shader_parameter("swallow", throat)
	sniff = lerpf(sniff,0.64+0.014*breath,sleep)
	look = lerpf(look,-0.44,sleep)
	var hinge := Vector3(0.0, 6.9, 3.4)
	var jaw := Vector3(0.0, 6.36 + 0.09 * breath, 8.76)
	jaw = hinge + (jaw - hinge).rotated(Vector3.RIGHT, sniff * 0.95 + 0.027 * breath)
	jaw = hinge + (jaw - hinge).rotated(Vector3.UP, look)
	var reach := (model.to_local(school.pass_by.target) - jaw) * dip
	school.mouth = model.to_global(jaw + reach)
	school.present()
	fur.set_shader_parameter("gait", stride + 0.63 * stepping)
	fur.set_shader_parameter("bend_spine", leading * 0.65)
	fur.set_shader_parameter("phase", fposmod(n, 1.0))
	fur.set_shader_parameter("sniff", sniff)
	fur.set_shader_parameter("look", look)
	fur.set_shader_parameter("breath", breath)
	fur.set_shader_parameter("reach", reach)
	fur.set_shader_parameter("jaw", maxf(school.chew, 0.57 * gulp * (1.0 - throat)))
	fur.set_shader_parameter("dip", dip)
	# The hind paw touches down before the forepaw on the same side.
	for i in 4:
		var side := 1.0 if i < 2 else -1.0
		var front := i % 2 == 1
		var offset := Vector2(side * (1.87 if front else 1.77), (3.89 if front else -3.20))
		var delay := (0.50 if side < 0.0 else 0.0) + (0.20 if front else 0.0)
		var stance := offset + Vector2(0.32, 0.14 if front else -0.18) * side
		var contact := trail.foot(n, stance * size, delay, 0.60, 0.164 if front else 0.138)
		contact_shadow(i, contact)
		var p := model.to_local(Vector3(contact.x, contact.y, contact.z))
		fur.set_shader_parameter(PAWS[i], Vector4(p.x - offset.x, p.y, p.z - offset.y, contact.w - rotation.y))


func pose_deer(time: float, n: float, wait: float, stride: float, stepping: float, leading: float, leg: Trail.Outing, attention: float, listen: float) -> void:
	var pause := leg.pause
	var listening := leg.alert
	var eat := clampf(wait / pause, 0.0, 1.0)
	if not listening:
		# Give the short head dip in the imported clip time to unfold.
		# On a short feeding stop the rise must never overlap the dip.
		var lower := minf(pause*0.32,1.45)
		var rise := pause-minf(1.92,pause*0.43)
		if wait < lower:
			eat = 0.17 * smoothstep(0.0, lower, wait)
		elif wait < rise:
			eat = lerpf(0.17, 0.64, smoothstep(lower, rise, wait))
		else:
			# The neck rises during the middle third of the source clip's
			# recovery. Spend more time there, easing through the rack lift.
			var recovery := smoothstep(rise, pause, wait)
			eat = lerpf(0.64, 1.0, recovery + 0.072 * sin(TAU * recovery))
	# Some clips leave the ears and tail unkeyed. Clear the previous
	# procedural offsets before sampling, including on seeks and reloads.
	skeleton.reset_bone_poses()
	mix_clips(n + 0.01, eat, stride + stepping * 0.52, 1.0 if listening else listen)
	var grazing := 0.0 if listening else smoothstep(0.092, 0.16, eat) * (1.0 - smoothstep(0.60, 0.72, eat))
	grazing *= 1.0 - listen
	var weight := stride + stepping * 0.73
	var beat := n * TAU
	var curve := stepping * tanh(leg.arc * 1.4) * sin(PI * clampf((time - leg.start) / maxf(0.01, leg.turn), 0.0, 1.0)) ** 2
	# The inside forefoot loads just after touchdown. Hold the
	# shoulder low for a beat, then push off into the next step.
	var plant := stepping * pow(0.5 + 0.5 * cos(2.0 * (beat - TAU * 0.29)), 2)
	var load_hip := stepping * pow(0.5 + 0.5 * cos(2.0 * (beat - TAU * 0.08)), 2)
	var shift := skeleton.get_bone_global_pose(back)
	var rig := model.global_transform.affine_inverse() * skeleton.global_transform
	var hips := rig * shift
	# The pelvis rises over the hind support before the chest catches up.
	var hip_beat := cos(beat - TAU * 0.28)
	var lean := grazing * (-1.0 if name == "Buck" else 1.0)
	var chest_beat := cos(beat - TAU * 0.51)
	var rise := 0.059 * cos(2.0 * (beat - TAU * 0.31))
	var lift := 0.054 * cos(2.0 * (beat - TAU * 0.53))
	hips.origin.x += weight * 0.120 * hip_beat + curve * (0.141 + 0.062 * hip_beat) + 0.082 * lean + 0.067 * stepping * hip_beat
	hips.origin.z += weight * 0.021 * sin(2.0 * beat - 1.1)
	hips.origin.y += weight * (rise - 0.031) - grazing * 0.126 - 0.061 * lean - 0.106 * load_hip
	hips.basis = Basis(Vector3.RIGHT, (weight * (rise - lift) + 0.144 * plant - 0.106 * load_hip) / 2.35 + 0.103 * grazing) * hips.basis
	hips.basis = Basis(Vector3.BACK, -0.047 * weight * hip_beat - 0.091 * curve + 0.036 * lean) * hips.basis
	hips.basis = Basis(Vector3.UP, -0.20 * leading - 0.16 * curve) * hips.basis
	skeleton.set_bone_global_pose(back, rig.affine_inverse() * hips)
	# To check on a companion behind it, the deer turns through the
	# thorax and both neck joints before bringing the nose around.
	var check_back := tanh(attention / 1.86) * smoothstep(0.0, 0.8, listen)
	swivel("Torso2", rig, 0.27 * leading + 0.18 * curve + 0.024 * weight * (chest_beat - hip_beat) + 0.19 * check_back, 0.0)
	# Shoulder blades move under the hide as weight changes sides.
	swivel("Torso3", rig, 0.11 * curve + 0.035 * weight * sin(beat), 0.012 * weight * chest_beat + 0.068 * grazing + 0.026 * lean)
	var bite := sin(time * 6.6 + 0.61 * sin(time * 2.1))
	# Take individual bites, then tug a mouthful free. Stagger the two
	# animals and carry the tug through the shoulder before chewing.
	var bite_time := fposmod(maxf(0.0, wait - 1.47), 1.24 if name == "Buck" else 1.57)
	var pull := smoothstep(0.31, 0.60, bite_time) * (1.0 - smoothstep(0.64, 1.08, bite_time))
	var glance := 0.44 * attention * (1.0 - 0.76 * grazing) + leading * 0.42 + grazing * 0.154 * sin(time * 2.6)
	# Relax the neck during travel. The muzzle lags the shoulder by a
	# fraction of a step, then lifts to look around before the stop.
	var scan := smoothstep(0.1, 1.8, time - leg.start - leg.turn) * (1.0 - smoothstep(-2.3, -0.6, wait))
	var nod := weight * (0.058 + 0.041 * cos(2.0 * (beat - TAU * 0.53) - 0.22))
	var settle := weight * (0.032 + 0.012 * cos(2.0 * (beat - TAU * 0.51) - 0.67))
	swivel("Neck1", rig, glance + 0.09 * scan, nod - 0.080 * plant + 0.064 * scan + grazing * (0.028 * bite - 0.19 * pull))
	swivel("Neck2", rig, -0.09 * scan + 0.47 * check_back, 0.043 * scan - 0.11 * grazing * pull)
	swivel("Head", rig, 0.037 * sin(time * 1.92) - leading * 0.08 + 0.52 * check_back,
		grazing * (0.050 * bite + 0.13 * pull - 0.13) - settle - 0.066 * scan)
	if grazing > 0.0:
		# The imported clip grazes on a flat floor. Match the muzzle to
		# local grass height and release it when a mouthful comes free.
		var nose := muzzle()
		var height: float = terrain.height_at(nose.x, nose.z) + 0.016 + 0.115 * pull
		var pivot := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("Torso2")).origin)
		var reach := maxf(0.3, Vector2(nose.x - pivot.x, nose.z - pivot.z).length())
		var angle := atan2(nose.y - height, reach)
		var limit := 0.28 if angle < 0.0 else 0.33
		var bend := grazing*angle / pow(1.0 + pow(angle / limit, 4.0), 0.25)
		# The snout moves horizontally too. Check the slope beneath the
		# projected bite, especially where the shore drops into the pond.
		var axis := model.global_basis.x.normalized()
		for i in 3:
			var tip := pivot+(nose-pivot).rotated(axis,bend)
			var depth: float = terrain.height_at(tip.x,tip.z)+0.013-tip.y
			if depth<=0.:
				break
			bend = maxf(-0.39,bend-atan2(depth,reach))
		swivel("Torso2", rig, 0.0, bend)
	# Sample the jaw in head space after the last neck adjustment.
	var head := skeleton.get_bone_global_pose(skeleton.find_bone("Head"))
	var nibble := grazing * (0.5 + 0.5 * sin(9.4 * time + 0.83 * bite + (0.0 if name == "Buck" else 2.0)))
	for mat in muzzle_materials:
		mat.set_shader_parameter("head_frame", head)
		mat.set_shader_parameter("nibble", nibble)
	var delay := 0.7 if name == "Buck" else 2.1
	var twitch := exp(-30.0 * pow(fposmod(time + delay, 4.62) - 1.3, 2))
	var flick := exp(-53.0 * pow(fposmod(time + delay, 3.51) - 0.8, 2))
	swivel("Tail1", rig, twitch * 0.63, -0.29 * twitch)
	swivel("Ear1.L", rig, 0.69 * flick + 0.52 * attention + 0.39 * listen, -0.36 * flick)
	swivel("Ear1.R", rig, -0.27 * sin(time * 2.5) - 0.31 * listen + 0.31 * attention, 0.22 * flick)
	for i in legs.size():
		contact_shadow(i, legs[i].plant(skeleton, trail, n, size, rig))


func muzzle() -> Vector3:
	var head := skeleton.get_bone_global_pose(skeleton.find_bone("Head"))
	# Nose tip in the source rig's head-local bind space.
	return skeleton.to_global(head * Vector3(-0.001205, 0.009126, 0.000092))


func swivel(bone: String, rig: Transform3D, yaw: float, pitch: float) -> void:
	var index := skeleton.find_bone(bone)
	var joint := rig * skeleton.get_bone_global_pose(index)
	joint.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * joint.basis
	skeleton.set_bone_global_pose(index, rig.affine_inverse() * joint)


## Sample the authored clips using the same clock as the water. The blend tree
## lets a hoof settle before the grazing pose takes over, even in slow motion.
func setup_clips(player: AnimationPlayer) -> void:
	var tree := AnimationNodeBlendTree.new()
	for clip in ["Walk", "Eating", "Idle"]:
		var source := AnimationNodeAnimation.new()
		source.animation = clip
		lengths[clip] = player.get_animation(clip).length
		tree.add_node(clip, source)
		tree.add_node(clip + "Time", AnimationNodeTimeSeek.new())
		tree.connect_node(clip + "Time", 0, clip)
	tree.add_node("Rest", AnimationNodeBlend2.new())
	tree.connect_node("Rest", 0, "EatingTime")
	tree.connect_node("Rest", 1, "IdleTime")
	tree.add_node("Stride", AnimationNodeBlend2.new())
	tree.connect_node("Stride", 0, "Rest")
	tree.connect_node("Stride", 1, "WalkTime")
	tree.connect_node("output", 0, "Stride")
	mixer = AnimationTree.new()
	mixer.tree_root = tree
	mixer.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	model.add_child(mixer)
	mixer.anim_player = mixer.get_path_to(player)
	mixer.active = true


func mix_clips(cycle: float, rest_phase: float, walking: float, listening: float) -> void:
	mixer.set("parameters/WalkTime/seek_request", fposmod(cycle + 0.24, 1.0) * lengths.Walk)
	mixer.set("parameters/EatingTime/seek_request", rest_phase * lengths.Eating)
	mixer.set("parameters/IdleTime/seek_request", rest_phase * lengths.Idle)
	mixer.set("parameters/Rest/blend_amount", listening)
	mixer.set("parameters/Stride/blend_amount", walking)
	mixer.advance(0.0)
