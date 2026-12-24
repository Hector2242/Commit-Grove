extends Node3D
## A wind-bent pine growing out of the cliff. The bowl is six courses of
## woven twigs, with the last layer of dry grass tucked inside the rim.
const Forms := preload("res://world/nest/forms.gd")
const NEEDLES := [Color("234435"), Color("326447"), Color("658943"), Color("aac552")]
const BARK := [Color("341f20"), Color("55332a"), Color("714432"), Color("976144")]
const STRAW := [Color("774222"), Color("925328"), Color("b07639"), Color("d0994e"), Color("edbe67"), Color("f9d383")]
const PERCH := Vector3(-1.035, 0.25, 0.028)
var tiers: Array[MeshInstance3D] = []
var shells: Array[MeshInstance3D] = []
var seams: Array[MeshInstance3D] = []
var chips: Array[MeshInstance3D] = []
var rng := RandomNumberGenerator.new()


func build() -> void:
	rng.seed = 11817
	var tree := Forms.new()
	var trunk := [Vector3(-6.62,-2.75,-10.40),Vector3(-4.18,-0.69,-1.95),
		Vector3(-2.17,-0.245,-0.43),Vector3(-1.58,-0.29,-0.15),
		Vector3(-0.84,-0.103,0.095),Vector3(-0.1,-0.11,0.061),
		Vector3(0.62,0.01,-0.08),Vector3(1.13,0.22,-0.21),Vector3(1.78,0.30,-0.38)]
	branch(tree, trunk, 0.232)
	# Roots sink into the rock shelf behind the brook.
	branch(tree, [trunk[1],Vector3(-5.33,-1.12,-3.68),Vector3(-4.62,-3.06,-8.42)],0.168)
	sprig(tree,trunk[1],Vector3(-5.38,0.16,-1.66),0.69)
	sprig(tree,trunk[1],Vector3(-4.74,-1.07,-1.35),0.42)
	branch(tree, [trunk[3],Vector3(-1.30,0.056,0.07),PERCH-Vector3(0.02,0.054,0),Vector3(-0.81,0.195,0.017)],0.088)
	branch(tree, [trunk[4],Vector3(-0.46,0.07,0.36),Vector3(-0.14,0.16,0.49)],0.081)
	branch(tree, [trunk[5],Vector3(0.35,0.06,0.42),Vector3(0.72,0.26,0.37)],0.073)
	sprig(tree,trunk[2],Vector3(-2.46,0.58,-0.48),0.41)
	sprig(tree,trunk[2],Vector3(-1.92,0.33,-0.884),0.34)
	sprig(tree,trunk[3],Vector3(-1.76,-0.63,0.24),0.29)
	sprig(tree,trunk[6],Vector3(1.31,-0.27,0.17),0.36)
	sprig(tree,trunk[7],Vector3(1.41,0.56,-0.64),0.32)
	sprig(tree,trunk[7],Vector3(1.95,0.18,-0.18),0.31)
	snowy(tree.finish(self,"PineSpur"))
	for i in 6:
		tiers.append(course(i))
	for i in 2:
		var at := Vector3(-0.242 + i*0.466,0.535,-0.015)
		var egg := Forms.new()
		egg.oval(Vector3.ZERO,Vector3(0.184,0.243,0.174), Color("a1e9e0"),14)
		for k in 11:
			var spot := rng.randf_range(-0.78,0.78)
			var v := rng.randf_range(-0.35,0.7)
			var p := shell_point(spot*0.176,v*0.216)
			egg.oval(p,Vector3.ONE*rng.randf_range(0.008,0.017),Color("587685"),5)
		var shell := egg.finish(self,"Egg",at)
		shell.rotation.z = 0.18 if i==0 else -0.21
		shells.append(shell)
		var split := Forms.new()
		var line := [Vector2(-0.148,-0.04),Vector2(-0.077,0.028),Vector2(-0.032,-0.035),
			Vector2(0.026,0.04),Vector2(0.091,-0.016),Vector2(0.157,0.037)]
		for k in range(1,line.size()):
			var a: Vector2 = line[k-1]
			var b: Vector2 = line[k]
			split.rod(shell_point(a.x,a.y), shell_point(b.x,b.y),0.017,0.018,Color("302434"))
		split.rod(shell_point(0.026,0.04),shell_point(0.008,0.14),0.016,0.009,Color("302434"))
		seams.append(split.finish(shell,"Split"))
		for side in [-1,1]:
			var cap := Forms.new()
			for k in 7:
				var phi := k*PI/7.0
				var a := Vector3(side*0.183*sin(phi),0,0.173*cos(phi))
				var b := Vector3(side*0.183*sin(phi+PI/7),0,0.173*cos(phi+PI/7))
				var tip := Vector3(0,0.213,0)
				var color := Color("bdeee6") if k%2==0 else Color("8fcfc5")
				cap.triangle(a, (a+b)*0.47-Vector3.UP*0.069, b, color)
				cap.quad(a,b,b*0.66+tip*0.72,a*0.66+tip*0.72,color)
				cap.triangle(a*0.66+tip*0.72,b*0.66+tip*0.72,tip,color)
			chips.append(cap.finish(self,"ShellCap",at))


## Branches stay put long enough for snow to settle on them.
static func snowy(part: MeshInstance3D) -> void:
	(part.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("catches_snow", 1.0)


func shell_point(x: float,y: float) -> Vector3:
	var z := sqrt(maxf(0.0,1.0-pow(x/0.184,2.0)-pow(y/0.243,2.0)))
	return Vector3(x,y,0.175*z+0.008)


func branch(tree: Forms, points: Array, size: float) -> void:
	for j in range(1,points.size()):
		var a: Vector3 = points[j-1]
		var b: Vector3 = points[j]
		var taper := size / points.size()
		var r := size - (j-1)*taper
		tree.rod(a,b,r,r-taper,BARK[1],7)
		for k in 5:
			var theta := 0.48*k
			var grain := Vector3(0,cos(theta),sin(theta))
			tree.rod(a+grain*r*0.88, b+grain*(r-taper)*0.93, 0.18*r, 0.12*r, BARK[rng.randi_range(1,3)] if k<3 else BARK[0])
		if size > 0.18:
			for k in 12:
				var p := a.lerp(b,rng.randf())+Vector3(0,r*0.74,r*0.45)
				tree.oval(p,Vector3(0.078,0.049,0.054),NEEDLES[rng.randi_range(0,2)],5)


func sprig(tree: Forms, start: Vector3, end: Vector3, size: float) -> void:
	tree.rod(start,end,0.059,0.012,BARK[2])
	for i in 6:
		var tip := end + Vector3(rng.randf_range(-1,1),rng.randf_range(-0.4,0.52),rng.randf_range(-0.8,0.82))*size
		tree.rod(start.lerp(end,0.41),tip,0.032,0.011,BARK[1])
		for n in 17:
			var angle := rng.randf()*TAU
			var blade := Vector3(cos(angle),rng.randf_range(-0.7,0.81),sin(angle))*size*rng.randf_range(0.44,1.0)
			var width := Vector3(-blade.y,blade.x,0).normalized()*0.047
			var shade := 1 if blade.y>0 else 0
			tree.feather(tip-blade*0.24,tip+blade,width,NEEDLES[shade],NEEDLES[shade+rng.randi_range(1,2)])


func course(layer: int) -> MeshInstance3D:
	var twigs := Forms.new()
	var radius := 0.43 + 0.064 * mini(layer,4)
	var base := 0.045 + layer*0.077
	if layer == 0:
		for i in 14:
			var a := Vector3(rng.randf_range(-0.7, -0.34),0.03,rng.randf_range(-0.3,0.3))
			var b := Vector3(rng.randf_range(0.35,0.69),0.07,rng.randf_range(-0.3,0.3))
			twigs.rod(a,b,0.036,0.021,STRAW[rng.randi_range(0,3)])
	for n in 4:
		var bend := rng.randf_range(0.0,TAU)
		var prev := Vector3.ZERO
		for k in 18:
			var phi := k * TAU / 16.0 + bend
			var h := base - 0.053 * sin(phi) + 0.016*n + 0.043*sin(4.0*phi+bend)
			var outer := radius - 0.031*n + rng.randf_range(-0.032,0.04)
			var here := Vector3(outer*cos(phi),h,0.81*outer*sin(phi))
			if k > 0:
				var shade := clampi(rng.randi_range(0,3) + (1 if n==3 else 0) + (1 if layer==5 else 0),0,5)
				twigs.rod(prev,here,0.043,0.037,STRAW[shade],5)
				if k%6==1:
					twigs.rod(prev,here+(here-prev)*0.78+Vector3(0,0.09,0),0.022,0.009,STRAW[4])
			prev = here
	if layer == 5:
		twigs.oval(Vector3(0,0.305,0),Vector3(0.58,0.082,0.424),Color("553327"),12)
	return twigs.finish(self,"Straw")


func arrange(age: int, time: float, first: float, second: float) -> void:
	for i in 6:
		tiers[i].visible = i < age
	for i in 2:
		var open := first if i == 0 else second
		for k in 2:
			var piece := chips[2*i+k]
			piece.visible = open > 0.16 and open < 1.0
			if piece.visible:
				var side := 2*k-1
				var p := (open-0.16)/0.84
				piece.position = Vector3(-0.242+i*0.466+side*p*0.23,0.535+sin(p*PI)*0.16-p*p*0.28,0.055+0.15*p)
				piece.rotation.z = -side*p*1.92
		var egg := shells[i]
		egg.visible = age >= 7+i and open < 0.52
		if not egg.visible:
			continue
		var fracture := clampf((age-8.0-i)*0.36,0.0,1.0)
		var wobble := sin(time*13+i)*pow(maxf(0.0,sin(2.3*time+2*i)),6.0)
		egg.rotation.z = (0.18 if i==0 else -0.21)+0.12*fracture*wobble
		egg.position.y = 0.535 + maxf(wobble,0.0)*fracture*0.041 - smoothstep(0.16,0.52,open)*0.275
		seams[i].visible = fracture > 0
		seams[i].scale.x = maxf(0.43,fracture)
