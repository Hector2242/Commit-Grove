extends Node3D
## Draws a deer or the bear from the state of its creature.gd: spine, neck, legs, jaw and coat.
const Deer := preload("res://art/wildlife/deer.glb")
const Bear := preload("res://art/wildlife/bear.glb")
const Antlers := preload("res://world/wildlife/antlers.gd")
const Coat := preload("res://world/wildlife/deer.gdshader")
const Fur := preload("res://world/wildlife/bear.gdshader")
const DeerLeg := preload("res://world/wildlife/deer_leg.gd")
const Creature := preload("res://world/wildlife/creature.gd")
const Shoal := preload("res://world/wildlife/shoal.gd")
const Salmon := preload("res://world/wildlife/salmon.gd")
const PAWS := ["rear_left", "front_left", "rear_right", "front_right"]
var life: Creature
var terrain: Node
var size: float
var fur: ShaderMaterial
var school: Salmon
var mixer: AnimationTree
var lengths := {}
var legs: Array[DeerLeg] = []
var skeleton: Skeleton3D
var back: int
var crown: int
var bold := 1.1
var model: Node3D
var contacts := MultiMesh.new()
var foot_positions := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
var layers: Array[ShaderMaterial] = []
var visibility_amount := 1.0
var antlers: MeshInstance3D
## How they sit on the head at rest.
var antlers_at := Transform3D.IDENTITY
var pose_time := 0.
var muzzle_materials: Array[ShaderMaterial] = []
## How far the hips sink in the rig's own units, and the flank the head rests on.
const BED_DROP := 1.80
var bed_side := 0.0
var lain := 0.0
var breathing := 0.0
var lapse := 0.0
## 0 to 1 while shaking rain out of the coat.
var shake := 0.0


func setup(ground: Node, body: Creature, session := 0) -> void:
	terrain = ground
	life = body
	var kind := body.kind
	size = body.size
	name = kind
	model = Bear.instantiate() if kind == "Bear" else Deer.instantiate()
	add_child(model)
	var mesh: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
	mesh.extra_cull_margin = 2.0
	if kind == "Bear":
		school = Salmon.new()
		school.shoal = Shoal.new(session)
		school.luck.seed = session + 977
		add_child(school)
		visibility_changed.connect(func(): school.visible = is_visible_in_tree())
		fur = ShaderMaterial.new()
		fur.shader = Fur
		layers.append(fur)
		mesh.material_override = fur
	else:
		setup_deer(mesh, kind in ["Buck", "Elk", "Stag"])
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
	patch.subdivide_depth = 4
	patch.subdivide_width = 2
	patch.material = shade
	contacts.transform_format = MultiMesh.TRANSFORM_3D
	contacts.use_colors = true
	contacts.mesh = patch
	# One under each foot, and a wide soft one under the belly. Under a gray sky or in the shade of
	# the firs it is all that ties a body to the ground.
	contacts.instance_count = 5
	for i in 5:
		contacts.set_instance_color(i, Color(1.0, 1.0, 1.0, 0.62 if i == 4 else 1.0))
	var marks := MultiMeshInstance3D.new()
	marks.top_level = true
	marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marks.multimesh = contacts
	add_child(marks)


func contact_shadow(index: int, mark: Vector4) -> void:
	var at := Vector3(mark.x, mark.y, mark.z)
	foot_positions[index] = at
	contacts.set_instance_transform(index, Transform3D(Basis(Vector3.UP, mark.w), at))
	# Lying down it has its hooves under it. What they stood on lies in the open.
	contacts.set_instance_color(index, Color(1.0, 1.0, 1.0, 1.0 - smoothstep(0.2, 0.7, life.bed)))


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
	crown = skeleton.find_bone("Head")
	# A slightly large head reads as a face from across the pond. Children have the largest.
	bold = 1.17 if life.kind in ["Fawn", "Calf"] else (1.10 if buck else 1.13)
	var rig := model.global_transform.affine_inverse() * skeleton.global_transform
	for front in [true, false]:
		for left in [true, false]:
			legs.append(DeerLeg.new(skeleton, rig, front, left))
	for i in mesh.mesh.get_surface_count():
		var mat := marking(i, buck)
		mesh.set_surface_override_material(i, mat)
		if i in [0, 1, 3, 5]:
			muzzle_materials.append(mat)
			mat.set_shader_parameter("head_size", bold)
	if buck:
		# The antlers are laid out in the deer's rest pose. Undo the head's bind transform once,
		# including the centimetre conversion in the GLB.
		var head := BoneAttachment3D.new()
		skeleton.add_child(head)
		head.bone_name = "Head"
		var rack := MeshInstance3D.new()
		rack.name = "Antlers"
		rack.mesh = Antlers.rack(life.kind == "Elk")
		head.add_child(rack)
		var bind := skeleton.global_transform * skeleton.get_bone_global_rest(head.bone_idx)
		rack.transform = bind.affine_inverse() * model.global_transform
		rack.material_override = marking(7, true)
		antlers = rack
		antlers_at = rack.transform


func marking(index: int, buck: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = Coat
	layers.append(mat)
	mat.set_shader_parameter("marking", index)
	mat.set_shader_parameter("buck", buck)
	return mat


## Only the white stag uses this. Ordinary animals come and go on foot.
func emerge(amount: float) -> void:
	visible = amount > 0.0
	if visibility_amount == amount:
		return
	visibility_amount = amount
	for mat in layers:
		mat.set_shader_parameter("emergence", amount)
		mat.set_shader_parameter("ground_level", position.y)


## `listen` is attention from outside, such as a clap of thunder.
func pose(listen := 0.0) -> void:
	lapse = clampf(life.clock - pose_time, 0.0, 0.2)
	pose_time = life.clock
	listen = maxf(listen, life.alert)
	var axis := life.forward()
	var span := size * (3.7 if fur else 1.2)
	var fore := life.at + span * axis
	var rear := life.at - span * axis
	var high: float = terrain.height_at(fore.x, fore.y)
	var low: float = terrain.height_at(rear.x, rear.y)
	position = Vector3(life.at.x, (high + low) * 0.5, life.at.y)
	rotation = Vector3(clampf(atan2(low - high, 2.0 * span), -0.25, 0.25), life.yaw, 0.0)
	if fur:
		# Up on its hind legs it stands where they stand, whatever the slope does in front of them.
		var upright := smoothstep(0.0, 1.0, maxf(life.seat, life.height))
		var heels := life.at - 3.2 * size * axis
		position.y = lerpf(position.y, terrain.height_at(heels.x, heels.y), upright)
		rotation.x *= 1.0 - upright
	var lying := smoothstep(0.0, 1.0, life.bed)
	var wide := Vector2(1.10, 1.55) if fur else Vector2(1.55, 2.25)
	wide = wide.lerp(wide * Vector2(1.35, 1.0), lying)
	var under := life.at
	if fur:
		# Up on its hind legs, all of its weight and all of its shade are under its hips.
		var up := smoothstep(0.0, 1.0, maxf(life.seat, life.height))
		under = under.lerp(life.at - 2.6 * size * axis, up)
		wide = wide.lerp(Vector2(1.75, 1.25), up).lerp(Vector2(2.15, 2.70), lying)
		# Asleep, chin and paws lie well ahead of the shoulders.
		under += life.forward() * 0.34 * lying
	contacts.set_instance_color(4, Color(1.0 - lying, 1.0, 1.0, lerpf(0.62, 1.0, maxf(lying, smoothstep(0.0, 1.0, maxf(life.seat, life.height)) if fur else 0.0))))
	contacts.set_instance_transform(4, Transform3D(Basis(Vector3.UP, life.yaw).scaled_local(Vector3(wide.x, 1.0, wide.y)), Vector3(under.x, terrain.height_at(under.x, under.y), under.y)))
	# The neck reaches into a bend before the shoulders do, and the hips come round last.
	var moving := clampf(life.stride + life.stepping, 0.0, 1.0)
	var ahead := clampf(angle_difference(life.yaw, life.course), -1.0, 1.0) * moving
	var behind := clampf(angle_difference(life.trailing, life.yaw), -1.2, 1.2)
	var turning := smoothstep(0.16, 0.90, absf(ahead) + absf(behind))
	var attention := life.look * (1.0 - 0.7 * turning * (1.0 - listen))
	var leading := 0.44 * tanh(1.3 * ahead + 0.32 * behind)
	if fur:
		fur.set_shader_parameter("hip_lag", 0.41 * tanh(behind))
		fur.set_shader_parameter("banking", tanh(1.1 * (ahead + behind)))
		pose_bear(pose_time, leading, attention, listen)
	else:
		pose_deer(pose_time, leading, attention, listen)


func life_way() -> Vector3:
	var way := life.forward()
	return Vector3(way.x, 0.0, way.y)


func pose_bear(time: float, leading: float, attention: float, listen: float) -> void:
	var n := life.n
	var lower := life.sniff * (1.0 - listen)
	var scent := 0.5 + 0.5 * sin(time * 3.2 + sin(time * 2.6))
	# Let the movement travel from the shoulder into the neck. Use the
	# same rotated jaw point for both the shader and the caught fish.
	school.sample(time, self)
	life.striking = school.busy()
	life.prey = Vector2(school.pass_by.target.x, school.pass_by.target.z)
	var shaking := maxf(shake, school.shiver)
	position += life_way() * 0.52 * school.lunge + Vector3.DOWN * 0.16 * maxf(0.0, school.lunge)
	rotation.x += 0.15 * maxf(0.0, school.lunge)
	rotation.z = 0.060 * shaking * sin(time * 38.0 - 0.8)
	var bait := school.focus
	var sleep := smoothstep(0.0, 1.0, life.bed)
	var seat := smoothstep(0.0, 1.0, life.seat)
	var tall := smoothstep(0.0, 1.0, life.height)
	var upright := maxf(seat, tall)
	fur.set_shader_parameter("sleeping",sleep)
	var dip := school.plunge
	var sniff := lower * (0.91 - 0.069 * scent)
	var look := leading * 1.22 + attention * (1.0 - 0.5 * lower) + lower * (0.15 * sin(time * 1.98) - 0.05)
	fur.set_shader_parameter("backing", 0.0)
	var breath := sin(time * 2.3)
	sniff = lerpf(sniff, 0.58 - 0.61 * school.lift + 0.116 * school.chew + 0.32 * dip, bait)
	look = lerpf(look, school.steer + school.lift * (0.14 + 0.10 * sin(time * 5.7)), bait) + 0.46 * school.worry
	sniff -= 0.24 * school.proud
	rotation.z += 0.05 * school.worry
	var gulp := 0.0
	var throat := 0.0
	if school.pass_by.hooked:
		var age: float = school.since_strike()
		# It shows its catch to one side and then to the other.
		look += 0.52 * school.proud * sin((time - school.pass_by.strike) * 2.3)
		# Regrip the fish, tilt the muzzle up to swallow, then settle.
		var grip := smoothstep(0.50, 0.88, age) * (1.0 - smoothstep(0.93, 1.35, age))
		gulp = smoothstep(1.77, 2.21, age) * (1.0 - smoothstep(2.56, 3.02, age))
		sniff += 0.095 * grip - 0.34 * gulp + 0.08 * smoothstep(2.56, 2.94, age) * (1.0 - smoothstep(2.94, 3.18, age))
		look += 0.11 * grip - 0.16 * gulp
		throat = smoothstep(2.11, 2.44, age) * (1.0 - smoothstep(2.49, 2.81, age))
	fur.set_shader_parameter("swallow", throat)
	sniff = lerpf(sniff,0.64+0.014*breath,sleep*life.doze+0.55*sleep*(1.0-life.doze))
	look = lerpf(look,-0.44,sleep*life.doze)
	# Upright it holds its head level again, and tips it back when the scratching feels good.
	var bliss := life.rubbing * (0.5 + 0.5 * sin(time * 1.1))
	sniff = lerpf(sniff, 0.86 * seat + 1.02 * tall + 0.05 * sin(time * 1.7) - 0.34 * bliss, upright)
	look += life.rubbing * 0.22 * sin(time * 1.9)
	if shaking > 0.0:
		look += 0.42 * shaking * sin(time * 38.0) * (1.0 - sleep)
	var hinge := Vector3(0.0, 6.9, 3.4)
	var jaw := Vector3(0.0, 6.36 + 0.09 * breath, 8.76)
	jaw = hinge + (jaw - hinge).rotated(Vector3.RIGHT, sniff * 0.95 + 0.027 * breath)
	jaw = hinge + (jaw - hinge).rotated(Vector3.UP, look)
	var reach := (model.to_local(school.pass_by.target) - jaw) * dip
	var upright_now := maxf(tall, maxf(0.40 * school.rear, 0.34 * school.proud))
	school.mouth = model.to_global(risen(jaw + reach, upright_now))
	school.present()
	fur.set_shader_parameter("gait", life.stride + 0.63 * life.stepping)
	fur.set_shader_parameter("seat", seat)
	fur.set_shader_parameter("tall", upright_now)
	# Down and up with bent knees, and from side to side where it itches most.
	fur.set_shader_parameter("sway", life.rubbing * (2.3 * sin(time * 2.6) + 1.0 * sin(time * 5.2)))
	fur.set_shader_parameter("rub", life.rubbing * 4.4 * (0.5 + 0.5 * cos(time * 5.2)))
	fur.set_shader_parameter("paws", upright * (0.5 + 0.5 * sin(time * 0.8)))
	fur.set_shader_parameter("bend_spine", leading * 0.65)
	fur.set_shader_parameter("phase", fposmod(n, 1.0))
	fur.set_shader_parameter("sniff", sniff)
	fur.set_shader_parameter("look", look)
	fur.set_shader_parameter("breath", breath)
	fur.set_shader_parameter("reach", reach)
	fur.set_shader_parameter("jaw", maxf(maxf(school.chew, 0.46 * school.proud), 0.57 * gulp * (1.0 - throat)))
	fur.set_shader_parameter("dip", dip)
	# The hind paw touches down before the forepaw on the same side.
	for i in 4:
		var side := 1.0 if i < 2 else -1.0
		var front := i % 2 == 1
		var offset := Vector2(side * (1.87 if front else 1.77), (3.89 if front else -3.20))
		var delay := (0.50 if side < 0.0 else 0.0) + (0.20 if front else 0.0)
		var stance := offset + Vector2(0.32, 0.14 if front else -0.18) * side
		var contact := life.foot(n, stance * size, delay, lerpf(0.60, 0.46, life.bounding), (0.164 if front else 0.138) * (1.0 + 0.6 * life.bounding))
		contact_shadow(i, contact)
		var p := model.to_local(Vector3(contact.x, contact.y, contact.z))
		fur.set_shader_parameter(PAWS[i], Vector4(p.x - offset.x, p.y, p.z - offset.y, contact.w - rotation.y))


## Where a point of the bear's head gets to when it straightens up. The same turn about the hips as in
## bear.gdshader, or its catch would hang in the air below its chin.
static func risen(point: Vector3, tall: float) -> Vector3:
	var hips := Vector2(3.3, -3.1)
	var turned := hips + (Vector2(point.y, point.z) - hips).rotated(-1.34 * tall)
	return Vector3(point.x, lerpf(point.y, turned.x, tall), lerpf(point.z, turned.y, tall))


func pose_deer(time: float, leading: float, attention: float, listen: float) -> void:
	var n := life.n
	var stride := life.stride
	var stepping := life.stepping
	var male := life.kind in ["Buck", "Elk", "Stag"]
	var bed := smoothstep(0.0, 1.0, life.bed)
	var doze := life.doze * bed * (1.0 - smoothstep(0.25, 0.8, listen))
	if bed == 0.0 or bed_side == 0.0:
		# The head will rest on the flank that faces the clearing.
		bed_side = -1.0 if sin(rotation.y) > 0.0 else 1.0
	var eat := life.bite
	# Between mouthfuls it stands and breathes in the idle clip.
	var idle := maxf(1.0 - smoothstep(0.0, 0.07, eat), smoothstep(0.93, 1.0, eat))
	# Some clips leave the ears and tail unkeyed. Clear the previous
	# procedural offsets before sampling, including on seeks and reloads.
	skeleton.reset_bone_poses()
	mix_clips(n + 0.01, eat, fposmod(time * 0.21, 1.0), stride + stepping * 0.52, maxf(idle, listen))
	var grazing := life.head_down() * (1.0 - listen)
	if antlers:
		# With its nose in the grass it lays them back a little, or the tines would rake the meadow.
		var root := Vector3(0.0, 3.93, 1.90)
		antlers.transform = antlers_at * Transform3D(Basis(), root) * Transform3D(Basis(Vector3.RIGHT, -0.32 * grazing), Vector3.ZERO) * Transform3D(Basis(), -root)
	var weight := stride + stepping * 0.73
	var beat := n * TAU
	var curve := (stepping + 0.35 * stride) * tanh(life.spin * 1.1)
	# The inside forefoot loads just after touchdown. Hold the
	# shoulder low for a beat, then push off into the next step.
	var plant := stepping * pow(0.5 + 0.5 * cos(2.0 * (beat - TAU * 0.29)), 2)
	var load_hip := stepping * pow(0.5 + 0.5 * cos(2.0 * (beat - TAU * 0.08)), 2)
	var shift := skeleton.get_bone_global_pose(back)
	var rig := model.global_transform.affine_inverse() * skeleton.global_transform
	var hips := rig * shift
	# The pelvis rises over the hind support before the chest catches up.
	var hip_beat := cos(beat - TAU * 0.28)
	var lean := grazing * (-1.0 if male else 1.0)
	var chest_beat := cos(beat - TAU * 0.51)
	var rise := 0.059 * cos(2.0 * (beat - TAU * 0.31))
	var lift := 0.054 * cos(2.0 * (beat - TAU * 0.53))
	hips.origin.x += weight * 0.120 * hip_beat + curve * (0.141 + 0.062 * hip_beat) + 0.082 * lean + 0.067 * stepping * hip_beat
	hips.origin.z += weight * 0.021 * sin(2.0 * beat - 1.1)
	hips.origin.y += weight * (rise - 0.031) - grazing * 0.126 - 0.061 * lean - 0.106 * load_hip
	hips.basis = Basis(Vector3.RIGHT, (weight * (rise - lift) + 0.144 * plant - 0.106 * load_hip) / 2.35 + 0.103 * grazing) * hips.basis
	hips.basis = Basis(Vector3.BACK, -0.047 * weight * hip_beat - 0.091 * curve + 0.036 * lean) * hips.basis
	hips.basis = Basis(Vector3.UP, -0.20 * leading - 0.16 * curve) * hips.basis
	var bound := stride * maxf(life.bounding, 0.9 * life.spring)
	if life.spring > 0.0:
		# For fun it bounces off all four at once and hangs in the air for a moment.
		position.y += life.hang()
	if bound > 0.0:
		# Rock back over the hind feet, stretch out, then drop onto the front.
		hips.origin.y += bound * ((0.20 + 0.34 * life.spring) * cos(beat - 0.6) + 0.07 + 0.30 * life.spring)
		hips.basis = Basis(Vector3.RIGHT, -0.17 * bound * sin(beat - 0.3)) * hips.basis
	# The knees go down first and the haunches follow. Rising runs the
	# same fold backwards, so the hindquarters lift before the chest.
	var kneel := smoothstep(0.0, 0.66, bed)
	var crouch := smoothstep(0.30, 1.0, bed)
	if bed > 0.0:
		var breath := 0.030 * sin(time * 1.55 + (0.0 if male else 1.4))
		hips.origin.y -= (BED_DROP - breath) * crouch
		hips.basis = Basis(Vector3.RIGHT, asin(clampf(BED_DROP * (kneel - crouch) / 2.35, -0.4, 0.4))) * hips.basis
		# It lets itself down onto one hip, not flat on its belly.
		hips.basis = Basis(Vector3.BACK, 0.24 * crouch * bed_side) * hips.basis
	skeleton.set_bone_global_pose(back, rig.affine_inverse() * hips)
	# To check on a companion behind it, the deer turns through the
	# thorax and both neck joints before bringing the nose around.
	var check_back := tanh(attention / 1.86) * smoothstep(0.0, 0.8, listen)
	swivel("Torso2", rig, 0.27 * leading + 0.18 * curve + 0.024 * weight * (chest_beat - hip_beat) + 0.19 * check_back, 0.0)
	# Shoulder blades move under the hide as weight changes sides.
	swivel("Torso3", rig, 0.11 * curve + 0.035 * weight * sin(beat), 0.012 * weight * chest_beat + 0.068 * grazing + 0.026 * lean)
	if bound > 0.0:
		swivel("Torso2", rig, 0.0, 0.13 * bound * sin(beat + 0.5))
		swivel("Neck1", rig, 0.0, bound * (0.22 + 0.10 * sin(beat - 0.2)))
	var bite := sin(time * 6.6 + 0.61 * sin(time * 2.1))
	# Take individual bites, then tug a mouthful free. Stagger the two
	# animals and carry the tug through the shoulder before chewing.
	var bite_time := fposmod(life.grazing_for, 1.24 if male else 1.57)
	var pull := smoothstep(0.31, 0.60, bite_time) * (1.0 - smoothstep(0.64, 1.08, bite_time))
	if life.drinking:
		# Hold the muzzle on the surface and lap. No tugging at the pond.
		pull = 0.0
		bite *= 0.35
	var glance := 0.44 * attention * (1.0 - 0.76 * grazing) + leading * 0.42 + grazing * 0.154 * sin(time * 2.6)
	# Relax the neck during travel. The muzzle lags the shoulder by a
	# fraction of a step, then lifts to look around before the stop.
	var scan := stride * (1.0 - life.bounding) * (0.5 + 0.5 * sin(time * 0.43 + (0.0 if male else 2.0)))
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
		var height: float = maxf(terrain.height_at(nose.x, nose.z), 0.0) + 0.016 + 0.115 * pull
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
			var depth: float = maxf(terrain.height_at(tip.x,tip.z),0.0)+0.013-tip.y
			if depth<=0.:
				break
			bend = maxf(-0.39,bend-atan2(depth,reach))
		swivel("Torso2", rig, 0.0, bend)
	if life.howl > 0.0:
		# Throat to the sky, nose level with the withers, and the call shakes the neck.
		var call := smoothstep(0.0, 1.0, life.howl)
		var quiver := 0.02 * sin(time * 31.0) * smoothstep(0.7, 1.0, life.howl)
		swivel("Neck1", rig, 0.0, -0.40 * call)
		swivel("Neck2", rig, 0.0, -0.24 * call + quiver)
		swivel("Head", rig, 0.0, -0.44 * call - quiver)
	if life.thrash > 0.0:
		var work := life.thrash
		swivel("Neck1", rig, 0.20 * work * sin(time * 4.4), 0.62 * work + 0.10 * work * sin(time * 8.8))
		swivel("Neck2", rig, 0.22 * work * sin(time * 4.4 - 0.5), 0.20 * work)
		swivel("Head", rig, 0.34 * work * sin(time * 4.4 - 0.9), 0.42 * work)
	if life.nuzzle > 0.0:
		swivel("Neck1", rig, 0.10 * sin(time * 1.7), 0.20 * life.nuzzle)
		swivel("Head", rig, 0.22 * sin(time * 1.7 - 0.4), 0.10 * life.nuzzle)
	if doze > 0.0 and male:
		# With that much on his head he does not curl up. He nods over his knees, starts, and nods again.
		var sag := doze * (0.72 + 0.28 * sin(time * 0.52) + 0.03 * sin(time * 1.55))
		swivel("Neck1", rig, 0.10 * bed_side * doze, 0.34 * sag)
		swivel("Neck2", rig, 0.12 * bed_side * doze, 0.24 * sag)
		swivel("Head", rig, 0.10 * bed_side * doze, 0.30 * sag)
	elif doze > 0.0:
		curl_up(rig, doze, time)
	if bed > 0.5:
		# On a slope the grass comes up to meet a nodding head. The chin comes to rest on it, not in it.
		var nose := muzzle()
		var sunk: float = maxf(terrain.height_at(nose.x, nose.z), 0.0) + 0.14 * size / 0.42 - nose.y
		if sunk > 0.0:
			var nape := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("Neck1")).origin)
			swivel("Neck1", rig, 0.0, -atan2(sunk, maxf(0.3, Vector2(nose.x - nape.x, nose.z - nape.z).length())))
	if shake > 0.0 and bed < 0.1:
		var buzz := shake * sin(time * 43.0)
		swivel("Torso2", rig, 0.075 * buzz, 0.0)
		swivel("Neck1", rig, 0.24 * shake * sin(time * 43.0 - 0.9), 0.10 * shake)
		swivel("Head", rig, 0.31 * shake * sin(time * 43.0 - 1.7), 0.0)
	# Sample the jaw in head space after the last neck adjustment.
	var head := skeleton.get_bone_global_pose(skeleton.find_bone("Head"))
	var nibble := grazing * (0.5 + 0.5 * sin(9.4 * time + 0.83 * bite + (0.0 if male else 2.0)))
	# Slow and deep asleep, quick after a run, and always there.
	breathing += lapse * lerpf(2.1 + 3.2 * life.bounding, 1.35, bed)
	var chest := skeleton.get_bone_global_pose(skeleton.find_bone("Torso2")).origin.lerp(shift.origin, 0.30)
	var filled := lerpf(0.00026, 0.00120, bed) * (0.5 + 0.5 * sin(breathing))
	for mat in muzzle_materials:
		mat.set_shader_parameter("ribs", Vector4(chest.x, chest.y, chest.z, filled))
		mat.set_shader_parameter("head_frame", head)
		mat.set_shader_parameter("nibble", nibble)
	var delay := 0.7 if male else 2.1
	var twitch := exp(-30.0 * pow(fposmod(time + delay, 4.62) - 1.3, 2))
	# An ear turns to every rustle, even asleep. Now and then it flicks twice.
	var flick := exp(-53.0 * pow(fposmod(time + delay, 3.51) - 0.8, 2)) + 0.9 * exp(-70.0 * pow(fposmod(time + delay, 7.02) - 1.15, 2))
	flick *= 1.0 + 0.5 * bed
	swivel("Tail1", rig, twitch * 0.63, -0.29 * twitch)
	swivel("Ear1.L", rig, 0.69 * flick + 0.52 * attention + 0.39 * listen, -0.36 * flick)
	swivel("Ear1.R", rig, -0.27 * sin(time * 2.5) - 0.31 * listen + 0.31 * attention, 0.22 * flick)
	for i in legs.size():
		contact_shadow(i, legs[i].plant(skeleton, life, n, size, rig, kneel if legs[i].front else crouch, bed_side))
	skeleton.set_bone_pose_scale(crown, Vector3.ONE * bold)
	if absf(crouch - lain) > 0.002 or (crouch == 0.0) != (lain == 0.0):
		lain = crouch
		for mat in layers:
			mat.set_shader_parameter("lying", crouch)


## Fold the neck around until the chin rests against the haunch.
func curl_up(rig: Transform3D, amount: float, time: float) -> void:
	var side := bed_side
	var breath := 0.012 * sin(time * 1.55)
	for bend: Array in [["Neck1", "Neck2", Vector3(0.80, 0.12, 0.62)], ["Neck2", "Neck3", Vector3(0.96, -0.30, -0.02)],
			["Neck3", "Head", Vector3(0.52, -0.52, -0.76)], ["Head", "", Vector3(0.10, -0.20, -0.97)]]:
		var index := skeleton.find_bone(bend[0])
		var joint := rig * skeleton.get_bone_global_pose(index)
		var toward: Vector3 = bend[2] * Vector3(side, 1.0, 1.0) + Vector3.UP * breath
		var from := joint.basis.y
		if bend[1] != "":
			from = (rig * skeleton.get_bone_global_pose(skeleton.find_bone(bend[1]))).origin - joint.origin
		var turn := Quaternion.IDENTITY.slerp(Quaternion(from.normalized(), toward.normalized()), amount)
		joint.basis = Basis(turn) * joint.basis
		skeleton.set_bone_global_pose(index, rig.affine_inverse() * joint)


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


func mix_clips(cycle: float, rest_phase: float, idle_phase: float, walking: float, listening: float) -> void:
	mixer.set("parameters/WalkTime/seek_request", fposmod(cycle + 0.24, 1.0) * lengths.Walk)
	mixer.set("parameters/EatingTime/seek_request", rest_phase * lengths.Eating)
	mixer.set("parameters/IdleTime/seek_request", idle_phase * lengths.Idle)
	mixer.set("parameters/Rest/blend_amount", listening)
	mixer.set("parameters/Stride/blend_amount", walking)
	mixer.advance(0.0)
