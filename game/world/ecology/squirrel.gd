extends RefCounted
## Each move ends on a real foot contact. On bark the belly faces the tree
## even while turning round to descend head first. It lives in the knothole: acorns go in there,
## and so does the squirrel when an owl comes over, when it rains and at night.
const Needs := preload("res://world/wildlife/needs.gd")
const Forms := preload("res://world/nest/forms.gd")
const Bedtime := preload("res://world/wildlife/bedtime.gd")
const ROOT := Vector2(8.545,-0.905)
## The hold under the knothole, where the climb ends.
const PERCH := 1.13
const WALL := Vector3(0.83,0.12,0.54)
## Compass angle on the trunk at the foot of the climb and at its end. The viewer stands a little to
## the left of the tree, so this runs up the middle of what can be seen of it.
const UP_FROM := -0.08
const UP_TO := 0.10
## The knothole above the last hold: how high it is and which way it faces.
const HOLE_HEIGHT := 1.68
const HOLE_ANGLE := 0.17
## Seconds it looks round from the opening before it comes out.
const PEEK := 2.4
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
var hours: Bedtime
var trunk := Vector3.ZERO
## 0 on the bark outside, 1 curled up inside the hollow.
var burrow := 0.
var outward := false
var peek := 0.
var placed := false
## Seconds it still wants to spend indoors, putting an acorn away.
var chore := 0.
## Stops on a longer errand, the next one first, with the last leg home at the end of it.
var errand: Array[Vector2] = []
var stay := 0
## How many more places it goes to before it turns for home.
var tours := 0
## It has an acorn in its mouth and means to bury it in the meadow instead of taking it home.
var burying := false
var westward := true
var valley
var scamper := 0.
## The way up the bark, a few centimeters at a time, as points and the way the bark faces.
var hole := Vector3.ZERO
var inward := Vector3.FORWARD
var holds := PackedVector3Array()
var faces := PackedVector3Array()


func _init(body: MeshInstance3D, ground: Node, seed_value: int) -> void:
	model = body
	land = ground
	rng.seed = seed_value ^ 7691
	mind = Needs.new("Squirrel",seed_value)
	hours = Bedtime.new("Squirrel",seed_value)
	var stem := preload("res://world/world.gd").TREE_SPOT
	trunk = Vector3(stem.x,ground.height_at(stem.x,stem.y),stem.y)
	feel_bark(null)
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


## Finds the bark under the climb and the place for the knothole on whichever tree stands here.
## Without a grown trunk it falls back to a plain cone.
func feel_bark(wood: Mesh) -> void:
	var shape := wood.generate_triangle_mesh() if wood else null
	holds.clear()
	faces.clear()
	for i in 25:
		var h := PERCH*i/24.
		var hold := bark_from(shape,h+0.02,lerpf(UP_FROM,UP_TO,smoothstep(0.30,PERCH,h)))
		holds.append(hold)
	for pass_number in 3:
		var smooth := holds.duplicate()
		for i in range(1,24):
			smooth[i] = (holds[i-1]+holds[i]*2.+holds[i+1])*0.25
		holds = smooth
	for i in 25:
		var angle := lerpf(UP_FROM,UP_TO,smoothstep(0.30,PERCH,PERCH*i/24.))
		var out := Vector3(sin(angle),0.,cos(angle))
		var rise := (holds[mini(i+2,24)]-holds[maxi(i-2,0)]).normalized()
		faces.append((out-rise*out.dot(rise)).normalized())
	hole = trunk+bark_from(shape,HOLE_HEIGHT,HOLE_ANGLE)-Vector3(sin(HOLE_ANGLE),0.09,cos(HOLE_ANGLE)).normalized()*0.12
	inward = -Vector3(sin(HOLE_ANGLE),0.09,cos(HOLE_ANGLE)).normalized()


## The surface of the trunk at a height, seen from a compass direction.
func bark_from(shape: TriangleMesh, h: float, angle: float) -> Vector3:
	var out := Vector3(sin(angle),0.,cos(angle))
	var core := Vector3(0.,h,0.)
	if not shape:
		return core+out*lerpf(0.60,0.40,h/HOLE_HEIGHT)
	for pass_number in 2:
		var sum := Vector3.ZERO
		var found := 0
		for k in 10:
			var side := Vector3(sin(TAU*k/10.),0.,cos(TAU*k/10.))
			var hit := shape.intersect_ray(core+side*1.1,-side)
			if not hit.is_empty():
				sum += hit.position
				found += 1
		if found>5:
			core = sum/found
			core.y = h
	var front := shape.intersect_ray(core+out*1.1,-out)
	return front.position if not front.is_empty() else core+out*0.45


## Where the feet hold at a height, and how the body turns to lie along the bark there.
func hold_at(h: float) -> Vector3:
	var k := clampf(h/PERCH,0.,1.)*24.
	var i := mini(int(k),23)
	return trunk+holds[i].lerp(holds[i+1],k-i)


func lie_at(h: float) -> Quaternion:
	var k := clampf(h/PERCH,0.,1.)*24.
	var i := mini(int(k),23)
	var out := faces[i].slerp(faces[i+1],k-i)
	var lean := Quaternion(WALL.normalized(),out)
	var plain := lean*(Vector3.UP-WALL.normalized()*WALL.normalized().y).normalized()
	var along := (holds[i+1]-holds[i]).normalized()
	along = (along-out*along.dot(out)).normalized()
	return Quaternion(out,plain.signed_angle_to(along,out))*lean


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
	duration = steps*rng.randf_range(0.245,0.29)*(0.88 if urgent else 1.)*(0.84 if climbing else 1.)
	elapsed = 0.
	collecting = false


func decide(danger: bool) -> void:
	var homing := carrying and (danger or not burying)
	if height>0.:
		if danger or mind.fatigue>0.45:
			wait = 0.32
			return
		depart(ROOT,0.,false)
	elif at.distance_to(ROOT)<0.015 and (homing or danger or mind.action=="rest"):
		# Straight up in one scramble.
		depart(ROOT,PERCH,danger)
	elif not errand.is_empty():
		# Dash, freeze, dash. In a fright it drops the errand and runs for the oak.
		if (danger or homing) and errand[-1]!=ROOT:
			homeward()
		depart(errand.pop_front(),0.,danger)
	elif at.distance_to(ROOT)>2.9:
		stay -= 1
		var near := beside() if stay>0 and not (danger or homing or mind.action=="rest") else Vector2.INF
		if near.is_finite():
			depart(near,0.,false)
		elif tours>0 and not (danger or homing or mind.action=="rest") and set_out():
			# On to the next place it has thought of, without going home first.
			tours -= 1
			depart(errand.pop_front(),0.,false)
		else:
			homeward()
			depart(errand.pop_front(),0.,danger)
	elif danger or homing or mind.action=="rest":
		depart(ROOT,0.,danger)
	elif valley and rng.randf()<0.74 and set_out():
		tours = rng.randi_range(2,4)
		depart(errand.pop_front(),0.,false)
	else:
		depart(forage(),0.,false)


## Out into the meadow for what grows there, by a way around the pond, the stones and the big feet.
func set_out() -> bool:
	for attempt in 14:
		# Once this way, once that way. On the left the meadow runs along in front of the pond.
		var bearing := rng.randf_range(0.42*PI,0.80*PI) if westward and attempt<9 else rng.randf()*TAU
		var p := ROOT + Vector2.from_angle(bearing)*rng.randf_range(4.0,13.5)
		if p.distance_to(at)<3.0 or not valley.land.fits(p,0.5) or valley.land.on_stage(p)<0.5 or land.height_at(p.x,p.y)<0.36:
			continue
		var crowded := false
		for other in valley.minds:
			crowded = crowded or valley.about(other.life) and other.life.at.distance_to(p)<2.4
		if crowded:
			continue
		errand = legs_to(p)
		stay = rng.randi_range(3,6)
		if not errand.is_empty():
			westward = p.x>ROOT.x
			return true
	return false


func homeward() -> void:
	errand = legs_to(ROOT)
	if errand.is_empty() or errand[-1]!=ROOT:
		errand.append(ROOT)


## The way there in dashes of a couple of meters.
func legs_to(goal: Vector2) -> Array[Vector2]:
	var stops: Array[Vector2] = []
	if not valley:
		return stops
	var points: PackedVector2Array = valley.land.way(at,goal,0)
	var from := at
	for i in range(1,points.size()):
		var many := maxi(1,ceili(from.distance_to(points[i])/rng.randf_range(1.7,2.8)))
		for k in many:
			stops.append(from.lerp(points[i],(k+1.)/many))
		from = points[i]
	return stops


## Another mouthful a hop or two from here.
func beside() -> Vector2:
	for attempt in 8:
		var p := at + Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(0.45,1.3)
		if valley.land.fits(p,0.4) and land.height_at(p.x,p.y)>0.36:
			return p
	return Vector2.INF


func forage() -> Vector2:
	var best := -INF
	var goal := ROOT
	for i in 12:
		var p := ROOT + Vector2(rng.randf_range(-2.3,2.5),rng.randf_range(-1.18,1.95))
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
		burying = false
		# An acorn always goes into the store. Without one it still looks in most times.
		chore = rng.randf_range(2.6,5.5) if carrying else (rng.randf_range(1.2,3.6) if rng.randf()<0.7 else 0.)
		wait = rng.randf_range(0.6,1.5)
	elif height>0.:
		wait = 0.22
	elif at==ROOT:
		wait = 0.07 if danger else 0.10
	else:
		collecting = not danger and mind.action!="drink" and (mind.action=="feed" or rng.randf()<0.28)
		cache = collecting and rng.randf()<0.52+0.32*(1.-mind.hunger)
		feeding_pose = Basis(Vector3.UP,1.02 if posture.z.x>0. else -1.0)
		wait = rng.randf_range(1.82,2.48) if collecting else rng.randf_range(0.54,1.45)
		if carrying:
			cache = true
			if burying and errand.is_empty():
				# This will do. It scrapes a hole, pushes the acorn in and pats the grass over it.
				collecting = true
				cache = false
				burying = false
				wait = rng.randf_range(2.0,2.9)
		if not errand.is_empty():
			# Half way there. A look round, no longer.
			collecting = false
			wait = 0.05 if danger else (rng.randf_range(0.12,0.5) if rng.randf()<0.7 else rng.randf_range(0.8,1.7))


## The way through the knothole, from the hold below it (0) to deep inside (1). Going in, the
## squirrel climbs over the lower lip and follows its nose. Coming out it leaves nose first and
## turns down the bark.
func doorway(u: float) -> Transform3D:
	var way := inward
	var up := Vector3.UP
	var foot := hold_at(PERCH)
	var lie := Basis(lie_at(PERCH))
	var wall := WALL.normalized()
	var keys: Array
	if outward:
		keys = [[0.,foot,lie*Basis.looking_at(Vector3.DOWN,wall,true)],
			[0.24,hole-way*0.20-up*0.40,Basis.looking_at(-up-way*0.30,-way,true)],
			[0.44,hole-way*0.12-up*0.23,Basis.looking_at(-way-up*0.55,up,true)],
			[0.64,hole+way*0.13-up*0.21,Basis.looking_at(-way,up,true)],
			[1.,hole+way*0.50-up*0.21,Basis.looking_at(-way,up,true)]]
	else:
		keys = [[0.,foot,lie*Basis.looking_at(Vector3.UP,wall,true)],
			[0.30,hole-way*0.18-up*0.37,Basis.looking_at(up+way*0.42,-way,true)],
			[0.54,hole-way*0.13-up*0.23,Basis.looking_at(way+up*0.30,up,true)],
			[0.76,hole+way*0.12-up*0.21,Basis.looking_at(way,up,true)],
			[1.,hole+way*0.59-up*0.21,Basis.looking_at(way,up,true)]]
	var i := 0
	while i<keys.size()-2 and u>keys[i+1][0]:
		i += 1
	var a: Array = keys[i]
	var b: Array = keys[i+1]
	var share := clampf(inverse_lerp(a[0],b[0],u),0.,1.)
	var before: Vector3 = keys[maxi(i-1,0)][1]
	var after: Vector3 = keys[mini(i+2,keys.size()-1)][1]
	return Transform3D((a[2] as Basis).orthonormalized().slerp((b[2] as Basis).orthonormalized(),share),
		(a[1] as Vector3).cubic_interpolate(b[1],before,after,share))


## Climb into the hollow head first and come out nose first, with a good look round before the
## rest follows. True while it is busy there.
func use_hollow(t: float, dt: float, wants_in: bool, danger: bool) -> bool:
	if burrow<=0. and (not (wants_in or chore>0.) or height<PERCH or duration>0. or still_time<(0.05 if danger else 0.24)):
		return false
	if burrow<=0.:
		outward = false
	var step := 0.
	if (wants_in or chore>0.) and not outward:
		peek = 0.
		# Once the shoulders are through it pulls the rest after it in one go.
		step = dt*(1.35 if danger else 0.62)*lerpf(1.,1.9,smoothstep(0.50,0.66,burrow))
		burrow = move_toward(burrow,1.,step)
		if burrow>=1.:
			carrying = false
			chore = maxf(0.,chore-dt)
	elif burrow>=1. and not outward:
		# Turn round inside and wait a moment before showing.
		outward = true
		peek = -rng.randf_range(0.4,1.5)
	elif outward and wants_in:
		step = dt*1.2
		burrow = move_toward(burrow,1.,step)
		if burrow>=1.:
			outward = false
	elif outward and peek<PEEK:
		peek += dt
		if peek>0.:
			step = dt*0.7
			burrow = move_toward(burrow,0.66,step)
	else:
		step = dt*0.66
		burrow = move_toward(burrow,0.,step)
		if burrow<=0.:
			outward = false
			posture = Basis.looking_at(Vector3.DOWN,WALL.normalized(),true)
			wait = 0.5
			still_time = 0.
			chore = 0.
			return false
	model.visible = burrow<1.
	gesture = 0.
	collecting = false
	mind.sleeping = burrow>=1. and wants_in
	place(t,0.,0.,0.)
	var door := doorway(burrow)
	var busy := step>0. and burrow>0. and burrow<1.
	scamper = fposmod(scamper+step*4.2,1.)
	model.position = door.origin
	model.basis = door.basis.scaled(Vector3.ONE*0.163)
	var skin: ShaderMaterial = model.material_override
	skin.set_shader_parameter("scan",0.85*sin(t*2.3)*smoothstep(0.2,0.7,peek) if outward else 0.)
	skin.set_shader_parameter("dip",0.22*sin(t*1.7) if outward else 0.12)
	skin.set_shader_parameter("wall",1.-smoothstep(0.1,0.4,burrow))
	skin.set_shader_parameter("gait",0.7 if busy else 0.)
	skin.set_shader_parameter("stroke",scamper*TAU)
	skin.set_shader_parameter("stride_length",0.24/0.163)
	# The brush goes through last, with a flick.
	skin.set_shader_parameter("turn",0.5*sin(t*11.)*smoothstep(0.55,0.8,burrow)*float(not outward))
	return true


func sample(t: float, dt: float, light: float, wet: float, danger: bool, hour: float, still: bool) -> void:
	var sleepy := hours.asleep(hour)
	if not placed or still:
		# Launched at night, it is already curled up inside.
		if sleepy:
			at = ROOT
			height = PERCH
			duration = 0.
			burrow = 1.
			outward = false
		elif placed and burrow>0.:
			burrow = 0.
			outward = false
		placed = true
		model.visible = not sleepy
	mind.sleeping = height>=PERCH and duration==0.
	mind.review(t,at,duration>0.,collecting and wait<0.86,1. if danger else 0.,light,wet,0.)
	var hide := mind.fear>0.3 or wet>0.62 or sleepy
	if height<PERCH and burrow<=0.:
		chore = 0.
	if dt<=0.:
		return
	if duration<=0. and burrow<=0.:
		model.visible = true
	if use_hollow(t,dt,hide,danger):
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
			if cache and not carrying:
				# Some of what it finds goes into the store in the oak. The rest it buries out here.
				burying = valley!=null and rng.randf()<0.62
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
	var level: float = land.height_at(at.x,at.y)
	var contact := Vector3(at.x,level+height,at.y).lerp(hold_at(height),bark)
	var lie := Basis(Quaternion.IDENTITY.slerp(lie_at(height),bark))
	var lift := leap*(0.093-0.075*bark)
	var load := weight*pow(maxf(0.,cos(cycle*TAU)),3.)
	var settle := sin(PI*landing)
	var pitch := weight*(0.24-0.162*bark)*sin(cycle*TAU-0.46)+0.05*settle
	model.position = contact+lie*(posture.y*(lift-0.021*load-0.009*settle)+pivot)
	model.basis = lie*posture*Basis(Vector3.RIGHT,pitch).scaled(Vector3.ONE*0.163)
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
