extends Node3D
## One mallard, built the way the ducklings are. The drake has the green head, the chestnut breast
## and the black stern, the hen is all brown and streaked. Both show a blue mirror in the wing.
## The bill points along +z when nothing is turned.
const Forms := preload("res://world/nest/forms.gd")
const Fur := preload("res://world/wildlife/fur.gd")

var hull := Node3D.new()
var neck := Node3D.new()
var feet: Array[Node3D] = []
var wings: Array[Node3D] = []
var stern: Node3D
var petticoat: MeshInstance3D


func build(drake: bool, seed_value: int) -> void:
	add_child(hull)
	hull.rotation.y = -PI * 0.5
	var back := Color("6d6055") if drake else Color("7b5535")
	var side := Color("b5afa4") if drake else Color("a47a4c")
	var low := Color("cfc9bd") if drake else Color("bd9662")
	var breast := Color("6e3a22") if drake else Color("8d6239")
	var rump := Color("262224") if drake else Color("6b4a2e")
	var tail := Color("ded6c6") if drake else Color("a98a62")
	var body := Forms.new()
	body.loft([Vector4(-0.36, 0.142, 0.026, 0.060), Vector4(-0.27, 0.110, 0.080, 0.118), Vector4(-0.13, 0.080, 0.128, 0.162),
			Vector4(0.03, 0.068, 0.146, 0.176), Vector4(0.18, 0.075, 0.136, 0.156), Vector4(0.29, 0.096, 0.094, 0.104), Vector4(0.355, 0.112, 0.022, 0.028)],
		[[rump, rump], [rump, back, side, side], [back, side, low, low], [back, side, low, low], [breast, breast, breast, breast.lightened(0.06)], [breast]], 14)
	var coat := body.finish(hull, "Body")
	coat.mesh = Fur.coat(coat.mesh, 900.0 if drake else 1500.0, 0.050, 0.013, Vector3(-1.0, 0.10, 0.0), seed_value)
	# The folded wings lie along the flanks with their tips crossed over the rump.
	var folded := Forms.new()
	var wing := Color("85786a") if drake else Color("80593a")
	var pale := Color("a79b8b") if drake else Color("b18a5c")
	for z: float in [-1.0, 1.0]:
		for row in 3:
			for k in 4 - row:
				var from := Vector3(0.10 - 0.105 * k, 0.176 - 0.040 * row - 0.006 * k, z * (0.100 + 0.030 * row))
				var to := from + Vector3(-0.185, -0.012 + 0.012 * k, -z * 0.020)
				folded.feather(from, to, Vector3(0.0, 0.034, z * 0.016), wing if k % 2 else wing.darkened(0.12), pale)
		folded.feather(Vector3(-0.17, 0.158, z * 0.075), Vector3(-0.405, 0.172, z * 0.030), Vector3(0.0, 0.024, z * 0.014), wing.darkened(0.30), wing.darkened(0.12))
		# The mirror: blue between two white bars.
		folded.quad(Vector3(-0.045, 0.116, z * 0.176), Vector3(-0.150, 0.122, z * 0.166), Vector3(-0.146, 0.092, z * 0.170), Vector3(-0.045, 0.086, z * 0.180), Color("2f5fc4"))
		folded.quad(Vector3(-0.030, 0.118, z * 0.177), Vector3(-0.045, 0.118, z * 0.177), Vector3(-0.045, 0.084, z * 0.181), Vector3(-0.030, 0.084, z * 0.181), Color("f3efe4"))
		folded.quad(Vector3(-0.150, 0.124, z * 0.167), Vector3(-0.166, 0.124, z * 0.165), Vector3(-0.162, 0.090, z * 0.169), Vector3(-0.146, 0.090, z * 0.171), Color("f3efe4"))
	folded.finish(hull, "Folded")
	# A fan of tail feathers, and the drake's two black curls over it.
	stern = Node3D.new()
	hull.add_child(stern)
	stern.position = Vector3(-0.33, 0.145, 0.0)
	var fan := Forms.new()
	for k in 7:
		var angle := (k - 3) * 0.20
		var root := Vector3(0.02, 0.0, 0.012 * (k - 3))
		fan.feather(root, root + Vector3(-0.150 * cos(angle), 0.030 - 0.006 * absf(k - 3.0), 0.150 * sin(angle)), Vector3(0.0, 0.008, 0.026), tail if k % 2 else tail.darkened(0.10), tail.darkened(0.22))
	if drake:
		for z: float in [-0.022, 0.022]:
			fan.rod(Vector3(0.03, 0.035, z), Vector3(-0.055, 0.074, z), 0.014, 0.012, Color("1c191b"), 4)
			fan.rod(Vector3(-0.055, 0.074, z), Vector3(-0.040, 0.108, z), 0.012, 0.005, Color("1c191b"), 4)
	fan.finish(stern, "Tail")
	# The pale feathers under the tail. They only show when it stands on its head.
	var under := Forms.new()
	var white := Color("f2ead9") if drake else Color("d8c19a")
	under.loft([Vector4(-0.43, 0.150, 0.010, 0.012), Vector4(-0.37, 0.142, 0.044, 0.060), Vector4(-0.29, 0.118, 0.080, 0.104), Vector4(-0.20, 0.094, 0.108, 0.140)],
		[[white, white], [white, white, white.darkened(0.08)], [white.darkened(0.05), white.darkened(0.16)], [rump, rump]], 12)
	petticoat = under.finish(hull, "Petticoat")
	petticoat.visible = false
	build_head(drake, seed_value)
	for z: float in [-1.0, 1.0]:
		var foot := Node3D.new()
		hull.add_child(foot)
		foot.position = Vector3(-0.09, -0.035, z * 0.075)
		var web := Forms.new()
		var orange := Color("e0762a")
		web.rod(Vector3.ZERO, Vector3(-0.02, -0.105, 0.0), 0.014, 0.011, orange, 5)
		web.triangle(Vector3(-0.02, -0.100, 0.0), Vector3(-0.120, -0.125, 0.045), Vector3(-0.120, -0.125, -0.045), orange)
		web.triangle(Vector3(-0.02, -0.100, 0.0), Vector3(-0.120, -0.125, -0.045), Vector3(-0.120, -0.125, 0.045), orange.darkened(0.15))
		web.finish(foot, "Web").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		foot.visible = false
		feet.append(foot)
		wings.append(spread(z, wing, pale, drake))


func build_head(drake: bool, seed_value: int) -> void:
	hull.add_child(neck)
	neck.position = Vector3(0.235, 0.150, 0.0)
	var green := Color("1c6e48")
	var hood := green if drake else Color("9b7443")
	var column := Forms.new()
	if drake:
		column.rod(Vector3(0.0, -0.045, 0.0), Vector3(0.022, 0.030, 0.0), 0.082, 0.066, Color("6e3a22"), 10)
		column.rod(Vector3(0.022, 0.030, 0.0), Vector3(0.028, 0.050, 0.0), 0.067, 0.064, Color("f1ece0"), 10)
		column.rod(Vector3(0.028, 0.050, 0.0), Vector3(0.056, 0.160, 0.0), 0.062, 0.052, green, 10)
	else:
		column.rod(Vector3(0.0, -0.045, 0.0), Vector3(0.056, 0.160, 0.0), 0.080, 0.050, hood, 10)
	column.oval(Vector3(0.080, 0.190, 0.0), Vector3(0.086, 0.068, 0.060), hood, 10)
	if not drake:
		column.oval(Vector3(0.066, 0.222, 0.0), Vector3(0.070, 0.040, 0.046), Color("5b4027"), 8)
	var skin := column.finish(neck, "Head")
	skin.mesh = Fur.coat(skin.mesh, 2200.0, 0.022, 0.0065, Vector3(-0.7, -0.7, 0.0), seed_value + 5)
	var face := Forms.new()
	var bill := Color("e2b73a") if drake else Color("cf7a35")
	face.loft([Vector4(0.150, 0.182, 0.026, 0.026), Vector4(0.190, 0.172, 0.016, 0.027), Vector4(0.238, 0.168, 0.010, 0.032), Vector4(0.262, 0.167, 0.004, 0.022)],
		[[bill, bill.darkened(0.12)], [bill, bill.darkened(0.15)], [Color("3a3026") if drake else bill.darkened(0.25), bill.darkened(0.2)]], 8)
	for z: float in [-1.0, 1.0]:
		if not drake:
			face.quad(Vector3(0.150, 0.203, z * 0.050), Vector3(0.060, 0.207, z * 0.064), Vector3(0.060, 0.194, z * 0.065), Vector3(0.150, 0.192, z * 0.052), Color("4a3320"))
		face.oval(Vector3(0.112, 0.205, 0.050 * z), Vector3(0.016, 0.017, 0.011), Color("15100f"), 7)
		face.oval(Vector3(0.118, 0.212, 0.060 * z), Vector3(0.0055, 0.0055, 0.004), Color("ffffff"), 4)
	face.finish(neck, "Face").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## One open wing, only shown while it beats.
func spread(z: float, wing: Color, pale: Color, drake: bool) -> Node3D:
	var arm := Node3D.new()
	hull.add_child(arm)
	arm.position = Vector3(0.10, 0.165, z * 0.085)
	var vane := Forms.new()
	vane.quad(Vector3(0.05, 0.0, 0.0), Vector3(0.06, 0.012, z * 0.24), Vector3(-0.06, 0.010, z * 0.26), Vector3(-0.10, 0.0, 0.0), wing)
	vane.quad(Vector3(0.06, 0.012, z * 0.24), Vector3(0.00, 0.0, z * 0.50), Vector3(-0.05, 0.0, z * 0.48), Vector3(-0.06, 0.010, z * 0.26), wing.darkened(0.15))
	for k in 9:
		var out := k / 8.0
		var root := Vector3(-0.05 + 0.02 * out, 0.004, z * lerpf(0.03, 0.47, out))
		var tip := root + Vector3(lerpf(-0.17, -0.10, out), -0.006, z * lerpf(0.0, 0.17, out * out))
		vane.feather(root, tip, Vector3(0.0, 0.004, 0.030), Color("2f5fc4") if k in [2, 3] else wing.darkened(0.10 + 0.25 * out), Color("f3efe4") if k in [1, 4] else (pale if drake else pale.darkened(0.1)))
	vane.finish(arm, "Open").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arm.visible = false
	return arm


## `turn` and `dip` move the head, `tip` is 1 with the tail straight up, `beat` is how hard the
## wings work and `kick` drives the feet.
func pose(t: float, turn: float, dip: float, tip: float, beat: float, wag: float) -> void:
	neck.rotation = Vector3(0.0, turn, -dip)
	# Folding the neck back brings the head down onto the shoulders.
	neck.position = Vector3(0.235 - 0.05 * absf(turn) / PI, 0.150 - 0.018 * smoothstep(0.4, 1.0, dip), 0.0)
	# Upended it wags to stay down, and paddles in the air for balance.
	stern.rotation = Vector3(0.0, 0.30 * wag * sin(t * 26.0) + 0.34 * tip * sin(t * 9.4), 0.10 * sin(t * 1.3) + 0.30 * tip)
	stern.scale = Vector3.ONE * (1.0 + 0.55 * tip)
	petticoat.visible = tip > 0.10
	petticoat.scale = Vector3(1.0 + 0.05 * tip, 1.0 + 0.10 * tip, 1.0 + 0.10 * tip)
	hull.rotation.x = 0.20 * tip * sin(t * 6.3)
	for i in 2:
		var z := -1.0 if i == 0 else 1.0
		feet[i].visible = tip > 0.12
		feet[i].position = Vector3(-0.09 - 0.17 * tip, -0.035 + 0.030 * tip, z * (0.075 + 0.045 * tip))
		feet[i].scale = Vector3.ONE * (1.0 + 0.85 * tip)
		feet[i].rotation.z = lerpf(0.9, 0.2, tip) + 0.95 * sin(t * 9.4 + i * PI)
		wings[i].visible = beat > 0.03
		var stroke := sin(t * 38.0)
		wings[i].rotation = Vector3(-z * (0.35 + 0.95 * stroke) * beat, 0.0, 0.18 * cos(t * 38.0) * beat)
		wings[i].scale = Vector3(1.0, 1.0, maxf(0.05, smoothstep(0.0, 0.5, beat)))
