extends RefCounted
## Each move ends on a real foot contact. On bark the belly faces the tree
## even while turning round to descend head first.
const Needs := preload("res://world/wildlife/needs.gd")
const Forms := preload("res://world/nest/forms.gd")
const ROOT := Vector2(8.86,-1.02)
const PERCH := 1.83
const WALL := Vector3(0.83,0.12,0.54)
var mind: Needs
var land: Node
var model: MeshInstance3D
var rng := RandomNumberGenerator.new()
var at := Vector2.ZERO
var cache := false
var height := 0.
var target := Vector2.ZERO
var target_height := 0.
var origin := Vector2.ZERO
var start_height := 0.
var elapsed := 0.
var duration := 0.
var steps := 0
var posture := Basis.IDENTITY
var start_pose := Basis.IDENTITY
var end_pose := Basis.IDENTITY
var landing_pose := Basis.looking_at(Vector3(WALL.x,0.,WALL.z).normalized(),Vector3.UP,true)
var turn := 0.
var wait := 1.76
var held: MeshInstance3D
var fingers: MeshInstance3D
var still_time := 0.
var length := 0.
var pivot := Vector3.ZERO
var mount := 0.
var landing := 0.
var flipping := false
var twist := 0.
var arc := 0.
var feeding_pose := Basis.IDENTITY
var carrying := false
var collecting := false
var visits := 0
var gesture := 0.
var tail := 0.
var turn_sign := 1.
var scan := 0.


func _init(body: MeshInstance3D, ground: Node, seed_value: int) -> void:
	model = body
	land = ground
	rng.seed = seed_value ^ 7691
	mind = Needs.new("Squirrel",seed_value)
	mind.home = ROOT
	mind.water = Vector2(9.18,0.54)
	at = ROOT
	at = forage()
	collecting = mind.hunger>0.44
	cache = collecting and rng.randf()<0.65
	posture = Basis(Vector3.UP,1.07)
	feeding_pose = posture
	var nut := Forms.new()
	nut.oval(Vector3.ZERO,Vector3(0.29,0.32,0.26),Color("692e18"),8)
	nut.oval(Vector3(0.,0.14,0.),Vector3(0.31,0.145,0.28),Color("ffda87"),8)
	nut.rod(Vector3(0.,0.18,0.),Vector3(0.11,0.32,0.),0.062,0.034,Color("804425"))
	held = nut.finish(model,"Acorn")
	var paws := Forms.new()
	for side: float in [-1.,1.]:
		var toe := Vector3(side*0.238,-0.107,0.01)
		paws.rod(Vector3(side*0.31,-0.26,-0.42),toe,0.116,0.104,Color("e9ae63"))
		paws.oval(toe,Vector3(0.094,0.119,0.156),Color("ffdc95"),6)
	fingers = paws.finish(held,"Fingers")
	place(0.,0.,0.,0.)


func depart(goal: Vector2, elevation: float, urgent: bool) -> void:
	origin = at
	start_height = height
	target = goal
	target_height = elevation
	var climbing := absf(elevation-height)>0.01
	var delta := target-origin
	var distance := absf(elevation-height) if climbing else delta.length()
	if distance<0.001:
		return
	var forward := Vector3.UP*signf(elevation-height) if climbing else Vector3(delta.x,0.,delta.y).normalized()
	var up := WALL.normalized() if climbing else Vector3.UP
	end_pose = Basis.looking_at(forward,up,true)
	start_pose = posture
	var angle := start_pose.get_rotation_quaternion().angle_to(end_pose.get_rotation_quaternion())
	turn = (0.11+angle*0.117)*(0.72 if urgent else 1.)
	flipping = height>0.6 and start_pose.z.dot(end_pose.z)<-0.95
	if flipping:
		turn = 0.86
	elif climbing and angle<0.08:
		turn = 0.028
	elif start_height==0. and climbing:
		turn = 0.23
	turn_sign = signf(start_pose.z.cross(end_pose.z).dot(up))
	steps = maxi(1,roundi(distance/0.305) if climbing else ceili(distance/0.48))
	length = distance/steps
	duration = steps*rng.randf_range(0.245,0.29)*(0.88 if urgent else 1.)*(1.14 if climbing else 1.)
	elapsed = 0.
	collecting = false


func decide(danger: bool) -> void:
	if height>0.:
		if danger or mind.fatigue>0.45:
			wait = 0.32
			return
		depart(ROOT,0.,false)
	elif at.distance_to(ROOT)<0.015 and (carrying or danger or mind.action=="rest"):
		# Occasionally grip the trunk and look down before the last scramble.
		depart(ROOT,0.91 if not danger and rng.randf()<0.52 else PERCH,danger)
	elif danger or carrying or mind.action=="rest":
		depart(ROOT,0.,danger)
	else:
		depart(forage(),0.,false)


func forage() -> Vector2:
	var best := -INF
	var goal := ROOT
	for i in 12:
		var p := ROOT + Vector2(rng.randf_range(0.22,2.52),rng.randf_range(-1.18,1.95))
		if p.distance_to(at)<0.36 or land.steepness_at(p.x,p.y)>0.17 or land.height_at(p.x,p.y)<0.68:
			continue
		var last: float = mind.reached.get(Vector2i(p.round()),-80.)
		var score := rng.randf()*0.47 + clampf((mind.last_review-last)/18.,0.,1.)
		if mind.action=="drink":
			score -= 1.7*p.distance_to(mind.water)
		elif mind.action=="feed":
			score += 0.34*(1.-absf(p.distance_to(ROOT)-1.53))
		else:
			score += 0.28*p.distance_to(at)
		if score>best:
			best = score
			goal = p
	return goal


func arrive(danger: bool) -> void:
	at = target
	height = target_height
	duration = 0.
	posture = landing_pose if start_height>0. and height==0. else end_pose
	still_time = 0.
	landing = 1.
	collecting = false
	if height>=PERCH:
		visits += 1
		carrying = false
		wait = rng.randf_range(1.04,1.86)
	elif height>0.:
		wait = 0.22
	elif at==ROOT:
		wait = 0.07 if danger else 0.10
	else:
		collecting = not danger and mind.action!="drink" and (mind.action=="feed" or rng.randf()<0.28)
		cache = collecting and rng.randf()<0.52+0.32*(1.-mind.hunger)
		feeding_pose = Basis(Vector3.UP,1.02 if posture.z.x>0. else -1.0)
		wait = rng.randf_range(1.82,2.48) if collecting else rng.randf_range(0.54,1.45)


func sample(t: float, dt: float, light: float, wet: float, danger: bool) -> void:
	mind.sleeping = height>=PERCH and duration==0.
	mind.review(t,at,duration>0.,collecting and wait<0.86,1. if danger else 0.,light,wet,0.)
	var hide := mind.fear>0.3 or wet>0.62 or light<0.26
	model.visible = light>0.17 or (light>0.06 and height<PERCH)
	if dt<=0.:
		return
	landing = maxf(0.,landing-dt*4.5)
	pivot = Vector3.ZERO
	arc = 0.
	if duration<=0.:
		wait -= dt
		still_time += dt
		if collecting:
			posture = posture.slerp(feeding_pose,1.-exp(-dt*10.))
		if collecting and wait<=0.32:
			carrying = cache
		if wait<=0. or (hide and height<PERCH):
			if height>0. and height<PERCH:
				depart(ROOT,PERCH,hide)
			else:
				decide(hide)
	var cycle := 0.
	var weight := 0.
	var leap := 0.
	var bend := 0.
	if duration>0.:
		elapsed += dt
		var rotate := smoothstep(0.,turn,elapsed)
		posture = start_pose.slerp(end_pose,rotate).orthonormalized()
		if flipping and elapsed<turn:
			# The outer forepaw steps down in two reaches. Swing the
			# shoulders towards the viewer around the fixed rear toes.
			var a := elapsed/turn
			rotate = 0.48*smoothstep(0.,0.53,a)+0.52*smoothstep(0.42,1.,a)
			posture = start_pose.rotated(start_pose.y,PI*rotate)
			var foot := Vector3(0.059,0.,-0.061)
			pivot = (start_pose*foot-posture*foot)*(1.-smoothstep(0.66,1.,rotate))
			arc = sin(PI*rotate)
		elif at==ROOT and elapsed<turn and target_height==0.:
			pivot = (start_pose.z-posture.z)*0.083*sin(PI*rotate)
		bend = sin(PI*rotate)*turn_sign
		var phase := clampf((elapsed-turn)/duration,0.,1.)*steps
		cycle = fposmod(phase,1.)
		var advance := (floorf(phase)+smoothstep(0.08,0.91,cycle))/steps
		at = origin.lerp(target,advance)
		height = lerpf(start_height,target_height,advance)
		if start_height==0. and target_height>0.:
			# Keep leaning into the bark until the first hindfoot moves up.
			pivot = Vector3(-0.054,0.058,-0.035)*rotate*(1.-smoothstep(0.,0.36,height))
		if start_height>0. and target_height==0. and height<0.37:
			# Reach out from the bark before the nose can meet the ground.
			# Unfold the spine over the last two catches, then load the feet.
			posture = end_pose.slerp(landing_pose,1.-smoothstep(0.,0.37,height))
		leap = sin(PI*clampf((cycle-0.12)/0.73,0.,1.))
		weight = smoothstep(0.,0.36,phase)*smoothstep(0.,0.39,steps-phase)
		if elapsed>=turn+duration:
			arrive(hide)
	gesture = move_toward(gesture,smoothstep(0.,0.33,wait) if collecting and duration<=0. and not hide and still_time>0.16 else 0.,dt*5.)
	mount = move_toward(mount,1. if height>0. and duration==0. else 0.,dt*6.)
	scan = lerpf(scan,0.93*sin(4.6*still_time) if height>0. and duration<=0. else 0.,1.-exp(-dt*9.))
	var flick := pow(maxf(0.,sin(t*3.91+0.54*sin(t*2.8))),9.)
	tail = lerpf(tail,1.1*bend+0.84*flick+weight*0.59*sin(cycle*TAU-1.17),1.-exp(-dt*12.))
	twist = lerpf(twist,arc,1.-exp(-dt*7.4))
	place(t,leap,weight,cycle)


func place(t: float, leap: float, weight: float, cycle: float) -> void:
	var bark := smoothstep(0.,0.3,height)
	var climb := height/PERCH
	var level: float = land.height_at(at.x,at.y)
	var contact := Vector3(at.x-0.27*climb-0.029*sin(PI*climb),level+height,at.y-0.044*climb)
	var lift := leap*(0.093-0.075*bark)
	var load := weight*pow(maxf(0.,cos(cycle*TAU)),3.)
	var settle := sin(PI*landing)
	var pitch := weight*(0.24-0.162*bark)*sin(cycle*TAU-0.46)+0.05*settle
	model.position = contact+posture.y*(lift-0.021*load-0.009*settle)+pivot
	model.basis = posture*Basis(Vector3.RIGHT,pitch).scaled(Vector3.ONE*0.163)
	var skin: ShaderMaterial = model.material_override
	skin.set_shader_parameter("gait",weight)
	skin.set_shader_parameter("stroke",cycle*TAU)
	skin.set_shader_parameter("turn",tail)
	skin.set_shader_parameter("scan",scan)
	var bite := sin(PI*clampf((still_time-0.38)/0.39,0.,1.))+sin(PI*clampf((still_time-0.91)/0.38,0.,1.))
	var tuck := smoothstep(1.30,1.69,still_time)
	var swallow := sin(PI*clampf((still_time-1.32)/0.31,0.,1.))
	var grip := Vector3(0.,1.09+0.49*bite-0.25*tuck,1.25-0.14*bite-0.15*tuck)
	held.visible = gesture>0.24 or carrying
	held.position = Vector3(0.,0.91,1.68).lerp(grip,gesture)
	held.scale = Vector3.ONE*(0.72+0.28*gesture)
	fingers.visible = gesture>0.54
	fingers.scale = Vector3.ONE*maxf(0.001,smoothstep(0.54,0.93,gesture))
	skin.set_shader_parameter("sit",gesture)
	skin.set_shader_parameter("grip",grip)
	skin.set_shader_parameter("dip",gesture*(0.60+0.15*bite-0.19*swallow+0.024*sin(t*24.))+bark*(0.42-0.56*mount))
	skin.set_shader_parameter("sit_load",settle)
	skin.set_shader_parameter("stride_length",length/0.163)
	skin.set_shader_parameter("wall",bark)
	skin.set_shader_parameter("lead",sin((height/0.305+0.4)*PI))
	skin.set_shader_parameter("pivot_turn",arc)
	skin.set_shader_parameter("reach",elapsed/turn if flipping and duration>0. else 0.)
	skin.set_shader_parameter("tail_drag",twist)
	skin.set_shader_parameter("breath",0.033*sin(6.2*t))
