extends Node3D
## One of two reusable fish. The armature supplies the tail beat. Replace
## its turntable rotation with the heading of the actual swim path.
const Model := preload("res://art/wildlife/salmon.glb")
const Scales := preload("res://world/wildlife/salmon.gdshader")
const CLIP := "ArmatureAction"
const LENGTH := 1.05
var player: AnimationPlayer
var arm: Node3D
var rest: Quaternion
var duration: float
var skin := ShaderMaterial.new()
var wake_strength := 0.0


func _ready() -> void:
	var scene := Model.instantiate()
	add_child(scene)
	player = scene.find_children("*", "AnimationPlayer", true, false)[0]
	arm = scene.find_child("Armature_7", true, false)
	rest = arm.quaternion
	scene.position = -to_local(arm.global_position)
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	player.play(CLIP)
	duration = player.get_animation(CLIP).length
	var body: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
	skin.shader = Scales
	skin.render_priority = 1
	skin.set_shader_parameter("pattern", body.mesh.surface_get_material(0).albedo_texture)
	body.material_override = skin
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.extra_cull_margin = 1.2
	visible = false


func swim(at: Vector3, velocity: Vector3, phase: float, fade: float, held: bool, chew: float, waterline := 0.0, proportion := 1.0) -> void:
	visible = true
	wake_strength = 0.0 if held else fade * (1.0 - smoothstep(0.08, 0.27, at.y-waterline))
	var lip := at
	var grip := smoothstep(0.0, 0.18, phase) if held else 0.0
	# Out of the water it throws itself about: broadside, bent and flashing silver. From behind it
	# would be a black stick.
	var air := smoothstep(0.02, 0.22, at.y - waterline) if not held else 0.0
	var tilt := clampf(atan2(velocity.y, Vector2(velocity.x, velocity.z).length()), -0.65 - 0.35 * air, 0.65 + 0.35 * air)
	var yaw := atan2(-velocity.z, velocity.x)
	if air > 0.0:
		yaw = lerp_angle(yaw, 0.35 if cos(yaw) >= -0.05 else PI - 0.35, 0.86 * air)
	if held:
		at.y -= grip * (0.085 + 0.035 * chew)
		at.z += 0.08 * grip
		yaw = lerp_angle(yaw, 0.0, grip)
		var flop := sin(phase * 15.2) * 0.33 * (1.0 - smoothstep(0.2, 1.17, phase))
		# Turn the head of the fish into the mouth. The tail hangs
		# down, slipping past the jaw in time with the last bite.
		var swallow := smoothstep(1.35, 2.39, phase)
		tilt = lerpf(tilt, flop + 1.13 * swallow + 0.12 * chew, grip)
		yaw += 0.84 * swallow
		at += Vector3(0.15, 0.18, -0.16) * swallow
	# Local +X points toward the snout after undoing the source's diagonal pose.
	var basis_swim := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, tilt)
	var clip := Vector4.ZERO
	if held:
		var axis := basis_swim.x
		# Draw the remaining tail along its own axis through the lip.
		# A world-space offset would let the tip drift away as the jaw turns.
		var pull := smoothstep(1.86, 2.51, phase)
		var grip_point := lip + Vector3(0.024, 0.032, 0.080)
		at = at.lerp(grip_point + axis * (0.040 + 0.368 * pull), smoothstep(1.45, 1.94, phase))
		var beyond := 1.0 - smoothstep(1.35, 2.00, phase)
		clip = Vector4(axis.x, axis.y, axis.z, -axis.dot(lip) - beyond - 0.076)
	skin.set_shader_parameter("bite_plane", clip)
	var size := LENGTH * proportion / 1.995 * (0.5 + 0.5 * fade if held else 1.0 + 0.42 * air)
	var shape := Basis.from_scale(Vector3(1.0, 0.87, 1.0)) * Basis(Vector3.UP, 2.47)
	transform = Transform3D(basis_swim * shape.scaled(Vector3.ONE * maxf(size, 0.001)), at)
	var beat := 0.84 * (1.0 - exp(-phase * 1.32)) if held else phase
	player.seek(fposmod(beat * 1.84 + 0.35 * air * sin(phase * 9.0), duration), true)
	skin.set_shader_parameter("airborne", air if not held else 1.0)
	arm.quaternion = rest
	skin.set_shader_parameter("opacity", 1.0 - smoothstep(2.28, 2.48, phase) if held else fade)
	skin.set_shader_parameter("waterline", waterline)
	var up := basis_swim.y / proportion
	skin.set_shader_parameter("body_up", Vector4(up.x, up.y, up.z, -at.dot(up)))
