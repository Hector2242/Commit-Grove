extends RefCounted
## Retarget a Quaternius leg from the animated shoulder to a planted hoof.
## The ankle is a separate root in this rig, not a child of the lower leg.
var thigh: int
var upper: int
var lower: int
var ankle: int
var upper_length: float
var lower_length: float
var offset: Vector2
var delay: float
var front: bool
var bind: Basis


func _init(sk: Skeleton3D, rig: Transform3D, foreleg: bool, left: bool) -> void:
	front = foreleg
	var prefix := "Front" if front else "Back"
	var suffix := ".L" if left else ".R"
	upper = sk.find_bone(prefix + "UpperLeg" + suffix)
	thigh = sk.get_bone_parent(upper)
	lower = sk.find_bone(prefix + "LowerLeg" + suffix)
	ankle = sk.find_bone("IK" + prefix + "Leg" + suffix)
	var knee := rig * sk.get_bone_global_rest(lower)
	var foot := rig * sk.get_bone_global_rest(ankle)
	bind = foot.basis
	upper_length = knee.origin.distance_to(rig * sk.get_bone_global_rest(upper).origin)
	lower_length = knee.origin.distance_to(foot.origin)
	var side := 1.0 if left else -1.0
	offset = Vector2(foot.origin.x * 1.12, foot.origin.z + (0.0 if front else 0.24) + side * (0.085 if front else 0.075))
	delay = (0.0 if left else 0.5) + (0.22 if front else 0.0)


func plant(sk: Skeleton3D, trail: RefCounted, n: float, size: float, rig: Transform3D) -> Vector4:
	var mark: Vector4 = trail.foot(n, offset * size, delay, 0.60, size * (0.335 if front else 0.292))
	var ankle_world := Vector3(mark.x, mark.y + 0.31486 * size, mark.z)
	var target := rig * sk.to_local(ankle_world)
	var swing := clampf((fposmod(n - delay, 1.0) - 0.60) / 0.40, 0.0, 1.0)
	var lift := mark.y - float(trail.terrain.height_at(mark.x, mark.z))
	if front:
		# A short supporting step loads the shoulder blade. Let it glide
		# up along the ribs rather than taking the full bend at the wrist.
		var socket := rig * sk.get_bone_global_pose(upper)
		var slack := upper_length + lower_length - socket.origin.distance_to(target)
		var support := 1.0 - smoothstep(0.0, size * 0.30, lift)
		var glide := rig * sk.get_bone_global_pose(thigh)
		glide.origin.y += (0.042 + 0.078 * support) * smoothstep(0.0, 0.32, slack)
		glide.origin.z += 0.086 * tanh(1.6 * (target.z - socket.origin.z))
		sk.set_bone_global_pose(thigh, rig.affine_inverse() * glide)
	else:
		# Let the stifle follow the hoof before solving the hock. Without
		# this third joint a long trailing step straightens the entire leg.
		var rump := rig * sk.get_bone_global_pose(thigh)
		var lever := rig * sk.get_bone_global_pose(upper).origin - rump.origin
		var sweep := clampf((target.z - rump.origin.z) * 0.54 + 0.52, -0.66, 0.98)
		var direction := Vector3(lever.x, -cos(sweep), sin(sweep))
		rump.basis = align_y(rump.basis, direction)
		sk.set_bone_global_pose(thigh, rig.affine_inverse() * rump)
	var hip := rig * sk.get_bone_global_pose(upper)
	var shin := rig * sk.get_bone_global_pose(lower)
	var aim := target - hip.origin
	var reach := aim.length()
	var axis := aim / reach
	# The wrist folds forward, the hock backward. Keep a small bend when
	# reaching downhill so a fully extended joint never snaps through.
	var pole := Vector3.BACK if front else Vector3.FORWARD
	var flex := pole.slide(axis).normalized()
	var along := (upper_length ** 2 + reach ** 2 - lower_length ** 2) / (2.0 * reach)
	# Ease into extension. A hard clamp on the squared height makes
	# the knee pop forward on the very first frame after full reach.
	var height_sq := upper_length ** 2 - along ** 2
	var cushion := 0.066 if front else 0.083
	var soft_height := 0.5 * (height_sq + sqrt(height_sq * height_sq + cushion * cushion))
	var bend := sqrt(soft_height + (0.004 if front else 0.062))
	var knee := hip.origin + axis * along + flex * bend
	hip.basis = align_y(hip.basis, knee - hip.origin)
	shin.origin = knee
	shin.basis = align_y(shin.basis, target - knee)
	var ankle_pose := Transform3D(bind, target)
	var model_basis := (sk.global_basis * rig.basis.inverse()).orthonormalized()
	var roll := 0.61 * sin(PI * (swing + 0.085 * sin(PI * swing))) * smoothstep(0.0, size * 0.16, lift)
	ankle_pose.basis = model_basis.inverse() * Basis(Vector3.UP, mark.w) * Basis(Vector3.RIGHT, roll) * bind
	var inv := rig.affine_inverse()
	sk.set_bone_global_pose(upper, inv * hip)
	sk.set_bone_global_pose(lower, inv * shin)
	sk.set_bone_global_pose(ankle, inv * ankle_pose)
	return mark


func align_y(basis: Basis, direction: Vector3) -> Basis:
	return Basis(Quaternion(basis.y.normalized(), direction.normalized())) * basis
