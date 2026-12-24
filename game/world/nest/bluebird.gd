extends Node3D
## Perched and airborne poses share the same head, primaries, feet and tail.
const Forms := preload("res://world/nest/forms.gd")
const INK := Color("151627")
const BREAST := Color("de7035")
const THROAT := Color("ffac55")
const BELLY := Color("ffebbd")
const BLUE := Color("2863aa")
const SKY := Color("61beeb")
const NAVY := Color("182f58")
const TOES := Color("8a4b2c")
var chest := Node3D.new()
var head := Node3D.new()
var wings: Array[Node3D] = []
var feet: MeshInstance3D
var tail: MeshInstance3D
var jaw: MeshInstance3D
var twig: MeshInstance3D
var meal: MeshInstance3D
var juvenile := false
var asleep: Array[Node3D] = []
var eyes: Array[Node3D] = []


func build(young: bool) -> void:
	juvenile = young
	add_child(chest)
	chest.add_child(head)
	var back := Color("997462") if young else BLUE
	var cap := Color("c89361") if young else SKY
	var body := Forms.new()
	var rump := [cap, back, back, back, BELLY, BELLY]
	var bib := [cap, back, back, BREAST, THROAT, BELLY]
	body.loft([Vector4(-0.53, 0.04, 0, 0), Vector4(-0.31, 0, 0.19, 0.17),
		Vector4(-0.05, 0, 0.32, 0.265), Vector4(0.19, 0.018, 0.305, 0.239),
		Vector4(0.327, 0.085, 0.17, 0.17), Vector4(0.37, 0.1, 0, 0)],
		[rump, rump, bib, [cap, BREAST, BREAST, THROAT, THROAT, BELLY], [THROAT]])
	body.finish(chest, "Breast")
	var crown := Forms.new()
	var plumage := [cap, back, back, NAVY, THROAT, BREAST]
	crown.loft([Vector4(-0.29, 0, 0, 0), Vector4(-0.20, 0.02, 0.172, 0.174),
		Vector4(-0.052, 0.023, 0.242, 0.218), Vector4(0.108, 0.02, 0.231, 0.211),
		Vector4(0.208, 0.01, 0.156, 0.161), Vector4(0.25, -0.005, 0.067, 0.09),
		Vector4(0.27, 0, 0, 0)], [plumage, plumage, plumage, plumage,
		[cap, back, NAVY, THROAT, THROAT, BELLY], [TOES]])
	if young:
		for i in 3:
			var root := Vector3(-0.03 + i * 0.049, 0.218, 0.0)
			crown.feather(root, root + Vector3(-0.11, 0.137-i*0.018, 0), Vector3(0.038, 0.008, 0), cap, THROAT)
	for side in [-1.0, 1.0]:
		var eye := Vector3(0.108, 0.04, side * 0.199)
		var open := Forms.new()
		open.oval(eye, Vector3(0.075, 0.074, 0.027), Color("dbe9cf"))
		open.oval(eye + Vector3(0,0,side*0.018), Vector3(0.060,0.065,0.032), INK)
		open.oval(eye + Vector3(0.018,0.022,side*0.051), Vector3(0.018,0.018,0.01), Color.WHITE, 6)
		eyes.append(open.finish(head,"Eye"))
		var lid := Forms.new()
		lid.rod(eye + Vector3(-0.065,0.018,side*0.022),eye + Vector3(0,-0.004,side*0.025),0.014,0.022,INK)
		lid.rod(eye + Vector3(0,-0.004,side*0.025),eye + Vector3(0.057,0.017,side*0.009),0.022,0.012,INK)
		asleep.append(lid.finish(head,"Lid"))
		var cheek := Vector3(0.05,-0.066,side*0.201)
		crown.feather(cheek,cheek+Vector3(-0.171,-0.042,-side*0.017),Vector3(0,0.024,0),BELLY,THROAT)
	var gold := Color("ffbc42") if young else Color("544034")
	crown.loft([Vector4(0.17,-0.015,0.058,0.10),Vector4(0.28,-0.008,0.045,0.071),
		Vector4(0.467,-0.044,0.006,0.003)],[[gold,gold,INK]], 6)
	crown.finish(head,"Crown")
	var beak := Forms.new()
	beak.loft([Vector4(0,0,0.043,0.096),Vector4(0.124,0,0.029,0.075),
		Vector4(0.251,0.014,0,0)],[[Color("6e311c"),THROAT,gold]],6)
	jaw = beak.finish(head,"Bill",Vector3(0.176,-0.072,0))
	var fan := Forms.new()
	for i in range(-2,3):
		fan.feather(Vector3.ZERO,Vector3(-0.605+0.043*abs(i),-0.045,0.086*i),
			Vector3(0,0.026,0.083), [NAVY,BLUE,back][2-abs(i)], SKY if abs(i)==2 else NAVY)
	tail = fan.finish(chest, "Tail",Vector3(-0.30,0.02,0))
	var legs := Forms.new()
	for side in [-1.0,1.0]:
		var heel := Vector3(0.032,0.026,side*0.11)
		legs.rod(Vector3(-0.05,0.247,side*0.10),heel,0.033,0.022,TOES)
		legs.rod(heel,heel+Vector3(0.13,-0.02,side*0.021),0.027,0.009,THROAT)
		legs.rod(heel,heel+Vector3(-0.09,-0.019,-side*0.036),0.026,0.009,TOES)
		wings.append(build_wing(side,back,cap))
	feet = legs.finish(self, "Claws")
	if not young:
		var straw := Forms.new()
		straw.rod(Vector3(-0.12,-0.13,-0.32),Vector3(0.16,0.14,0.31),0.022,0.016,Color("e9b759"))
		straw.rod(Vector3(0.08,0.06,0.14),Vector3(0.27,0.025,0.19),0.016,0.008,Color("ffd994"))
		twig = straw.finish(head,"Straw",Vector3(0.34,-0.05,0))
		var grub := Forms.new()
		grub.rod(Vector3(-0.014,-0.065,-0.119),Vector3(0.01,0,0.008),0.038,0.043,Color("d0e761"))
		grub.rod(Vector3(0.01,0,0.008),Vector3(0.029,-0.11,0.102),0.042,0.024,Color("a9ce43"))
		meal = grub.finish(head,"Grub",Vector3(0.37,-0.05,0))
		twig.visible = false
		meal.visible = false


func build_wing(side: float, back: Color, cap: Color) -> Node3D:
	var wing := Forms.new()
	for i in 7:
		var angle := -0.24 + 0.114*i
		var end := Vector3(-cos(angle),-sin(angle),0.112*side)*(0.72+0.14*sin(0.76*i))
		var width := Vector3(-sin(angle), cos(angle), 0.04*side)*0.093
		var tip := Color("99d8e4") if i==1 or i==4 else back
		wing.feather(Vector3(-0.034,0,0),end,width,NAVY,tip)
		wing.feather(Vector3(-0.084,0,0.045*side), end*0.74+Vector3(0,0,side*0.045), width,back,BLUE)
	wing.oval(Vector3(-0.16,0,0.10*side), Vector3(0.296,0.168,0.067),back)
	wing.feather(Vector3(0.055,0.107,side*0.137),Vector3(-0.45,0.028,side*0.165),Vector3(0,0.055,0),cap,back)
	wing.feather(Vector3(-0.09,0.033,side*0.174),Vector3(-0.39,-0.054,side*0.153),Vector3(0,0.035,0),SKY,NAVY)
	return wing.finish(chest,"Wing",Vector3(0.047,0.023,0.147*side))


## `stroke` is the wingbeat's own phase in turns. `flare` brakes for a landing, `crouch` loads the legs
## before a takeoff, and `sit` settles the breast into the nest.
func pose(t: float, flight: float, look: float, call: float, sleeping: bool, lift := 0.0, stroke := -1.0, flare := 0.0, crouch := 0.0, sit := 0.0) -> void:
	var blink := sleeping or fposmod(t, 4.37) < 0.098
	for i in 2:
		eyes[i].visible = not blink
		asleep[i].visible = blink
	var breathing := sin(t*3.77) * 0.009
	feet.visible = (flight < 0.42 or flare > 0.35) and sit < 0.5
	feet.rotation.z = 0.7*flare
	chest.position.y = lerpf(0.458,0.32,flight) + breathing + call*0.092 - (0.128 if sleeping else 0.0) - 0.11*crouch - 0.20*sit
	chest.rotation.z = lerpf(0.304,0.035,flight) + lift + 0.62*flare - 0.24*crouch - 0.16*sit
	head.position = Vector3(0.219,0.216,0) if sleeping else Vector3(0.236+0.134*flight,0.294-0.216*flight,0)
	head.rotation.z = -chest.rotation.z + look + call*0.21
	head.rotation.y = 0.38*sin(t*0.94+1.2) * (1.0-flight) if not sleeping else 0.92
	head.scale = Vector3.ONE * (1.21 if juvenile else 1.0)
	jaw.rotation.z = -call * 0.76
	tail.rotation.z = lerpf(0.04+0.09*sin(t*2.1),-0.10,flight)
	tail.rotation.z -= 0.45*flare
	tail.scale = Vector3(0.51 if juvenile else 1.0,1.0,1.0+0.7*flare)
	var beat := sin(t*TAU*6.15+0.4*sin(t*8.0)) if stroke < 0.0 else sin(stroke*TAU)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var sweep := (0.32 + 1.14*beat) * flight
		var spread := 1.24 * flight
		var axis := Basis(Vector3.RIGHT,-side*sweep) * Basis(Vector3.UP,side*spread)
		wings[i].basis = axis.scaled_local(Vector3(0.79+0.56*flight,0.75+0.56*flight,1))
