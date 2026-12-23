extends Node3D
## A rabbit feeds on the open side of the meadow. The smaller chipmunk
## forages in short runs between the oak and its den.
const Forms := preload("res://world/nest/forms.gd")
const Needs := preload("res://world/wildlife/needs.gd")
const DENS := [Vector2(-3.28, 8.42), Vector2(7.73, 6.06)]
const DEW := [Vector2(-0.84,7.70),Vector2(5.71,5.35)]
var rng := RandomNumberGenerator.new()
var residents := []
var terrain: Node


func setup(land: Node, seed_value: int) -> void:
	terrain = land
	rng.seed = seed_value ^ 27191
	var fungi := Forms.new()
	for i in 2:
		var den: Vector2 = DENS[i]
		var animal := build(i == 0)
		animal.den = den
		animal.mind = Needs.new("Rabbit" if i==0 else "Chipmunk",seed_value)
		animal.mind.home = den
		animal.mind.water = DEW[i]
		animal.at = den
		animal.at = forage(animal,i,0.,null)
		animal.goal = animal.at
		animal.yaw = 0.2 if i == 0 else 2.7
		animal.wait = 0.78 + i*0.53
		residents.append(animal)
		var entrance := surface(den)
		fungi.oval(entrance, Vector3(0.28,0.072,0.18), Color("34251b"))
		for j in 7:
			var base := surface(den + Vector2(cos(j*1.7)*0.25 + (-0.62 if i==0 else 0.62), sin(j*2.5)*0.31))
			var h := 0.097 + 0.049*sin(j*2.46)
			fungi.rod(base-Vector3.UP*0.045,base+Vector3.UP*h,0.031,0.022,Color("f7daa1"))
			fungi.oval(base+Vector3.UP*h,Vector3(h*0.83,h*0.51,h*0.83),Color("be5326") if j%2 else Color("df902f"))
	fungi.finish(self,"Toadstools")


func surface(p: Vector2) -> Vector3:
	return Vector3(p.x, terrain.height_at(p.x,p.y), p.y)


func build(rabbit: bool) -> Dictionary:
	var body := Node3D.new()
	add_child(body)
	body.scale = Vector3.ONE * (1.0 if rabbit else 0.55)
	var back := Color("987054") if rabbit else Color("ad5724")
	var fur := Color("ba9270") if rabbit else Color("d9873c")
	var cream := Color("fff1cb")
	var dark := Color("301d19")
	var torso := Forms.new()
	var tail := Forms.new()
	torso.oval(Vector3(-0.06,0.22,0),Vector3(0.266,0.172,0.143),back)
	torso.oval(Vector3(0.08,0.177,0),Vector3(0.146,0.113,0.122),cream)
	if rabbit:
		tail.oval(Vector3(-0.098,0.023,0),Vector3(0.077,0.09,0.074),cream)
	else:
		tail.rod(Vector3.ZERO,Vector3(-0.244,0.108,0),0.044,0.077,back)
		tail.rod(Vector3(-0.244,0.108,0),Vector3(-0.36,0.269,0),0.077,0.044,fur)
	var face := Forms.new()
	face.oval(Vector3(0.033,0.04,0),Vector3(0.15,0.145,0.125),fur)
	face.oval(Vector3(0.137,-0.015,0),Vector3(0.091,0.068,0.085),cream)
	face.oval(Vector3(0.219,0.002,0), Vector3(0.027,0.024,0.035),dark)
	var head := face.finish(body,"Snout",Vector3(0.165,0.301,0))
	var rear := tail.finish(body,"Tail",Vector3(-0.22,0.221,0))
	var ears := []
	var feet := []
	for side in [-1.0,1.0]:
		if not rabbit:
			for j in 3:
				var a := Vector3(-0.249,0.302+0.021*j,(0.092-0.019*j)*side)
				var mid := Vector3(-0.077,0.35+0.011*j,(0.096-0.023*j)*side)
				var b := Vector3(0.13,0.321+0.017*j,(0.089-0.016*j)*side)
				torso.rod(a,mid,0.01,0.012,cream if j==1 else dark)
				torso.rod(mid,b,0.012,0.008,cream if j==1 else dark)
		torso.oval(Vector3(-0.15,0.151,0.08*side),Vector3(0.131,0.145,0.082),fur)
		var eye := Forms.new()
		eye.oval(Vector3(0.094,0.079,0.104*side),Vector3(0.03,0.034,0.026),dark)
		eye.oval(Vector3(0.102,0.092,0.127*side),Vector3.ONE*0.009,cream)
		eye.finish(head,"Eye")
		var ear := Forms.new()
		var tip := Vector3(-0.057,0.16 if rabbit else 0.057,0)
		ear.oval(tip,Vector3(0.055,tip.y+0.012,0.042),back)
		ear.oval(tip+Vector3(0.022,0,0.022*side),Vector3(0.037,tip.y*0.86,0.022),Color("ea9b80"))
		ears.append(ear.finish(head,"Ear",Vector3(-0.012,0.128,side*0.055)))
		for j in 2:
			var leg := Forms.new()
			leg.rod(Vector3.ZERO,Vector3(0,-0.126,0),0.049,0.031,back)
			leg.oval(Vector3(0.045,-0.134,0),Vector3(0.084,0.033,0.039),fur)
			feet.append(leg.finish(body,"Paw",Vector3(-0.138+0.28*j,0.159,0.079*side)))
	torso.finish(body,"Coat")
	if rabbit:
		for piece in body.find_children("*","MeshInstance3D",true,false):
			piece.mesh.surface_get_material(0).set_shader_parameter("dusk_rim",0.67)
	return {body=body, head=head, ears=ears, feet=feet, tail=rear,
		at=Vector2.ZERO, goal=Vector2.ZERO, launch=Vector2.ZERO, landing=Vector2.ZERO,
		age=0.0, duration=0.0, wait=0.0, fear=0.0, yaw=0.0,
		listen=0.0, watch=0.0, feeding=0.0, pause=0.0,
		startled=false, passer=false, step_count=0}


func sample(t: float, dt: float, light: float, wet: float, owl, wolf, deer) -> void:
	var step := minf(dt,0.25)
	for i in residents.size():
		var animal: Dictionary = residents[i]
		var body: Node3D = animal.body
		var p: Vector2 = animal.at
		var from_ground := surface(p)
		var overhead := nearby(owl,from_ground,3.12,5.65)
		# The open meadow gives the rabbit a longer sightline than the
		# chipmunk foraging among the roots on the other bank.
		var threat := overhead or nearby(wolf,from_ground,8.6 if i==0 else 4.8,3.0)
		animal.fear = 3.0 if threat else maxf(0.0,float(animal.fear)-step)
		var mind: Needs = animal.mind
		var home: bool = p.distance_squared_to(animal.den)<0.01 and animal.duration==0.
		mind.sleeping = home and mind.fatigue>=0.16
		mind.review(t,p,animal.duration>0.,animal.feeding>0.46 and not home and animal.wait>0. and mind.action!="drink",1. if threat else 0.,light,wet,0.)
		if home and not mind.sleeping and mind.action=="rest":
			mind.action = "feed"
		var shelter := wet > 0.39 or light < (0.04 if i == 0 else 0.34) or mind.action in ["rest","shade"]
		var fleeing := shelter or float(animal.fear) > 0
		var passing := nearby(deer,from_ground,3.1,3.0)
		var in_path := nearby(deer,from_ground,1.54,3.0)
		animal.pause = maxf(0.0,float(animal.pause)-step)
		if threat and not animal.startled:
			animal.pause = 0.23
		elif passing and not animal.passer and not fleeing:
			animal.pause = 0.56
		animal.startled = threat
		animal.passer = passing
		if passing or threat:
			var subject: Node3D = deer
			if threat:
				subject = owl if overhead else wolf
			var toward := subject.global_position - body.global_position
			animal.watch = atan2(-toward.z,toward.x)
		var alert := 1.0 if threat or float(animal.pause)>0.0 else (0.69 if passing else 0.0)
		animal.listen = move_toward(float(animal.listen),alert,step*(10.0 if alert>float(animal.listen) else 2.4))
		animal.wait = maxf(0.0,float(animal.wait)-step)
		var goal: Vector2 = animal.den if fleeing else animal.goal
		if float(animal.duration) == 0.0 and p.distance_to(goal) < 0.025 and not fleeing and float(animal.wait) == 0.0:
			goal = forage(animal,i,t,deer)
			animal.goal = goal
		var may_bound := float(animal.duration) == 0.0 and (shelter or float(animal.pause) == 0.0)
		if may_bound and p.distance_to(goal) >= 0.025 and (fleeing or (not in_path and float(animal.wait) == 0.0)):
			begin_bound(animal,goal,i,fleeing,step)
		if float(animal.duration) > 0.0:
			animal.age = minf(float(animal.age)+step,float(animal.duration))
			var travel := smoothstep(0.08,0.93,float(animal.age)/float(animal.duration))
			animal.at = (animal.launch as Vector2).lerp(animal.landing,travel)
		pose(animal,i,t,step)
		if float(animal.duration) > 0.0 and float(animal.age) >= float(animal.duration):
			animal.duration = 0.0
			if (animal.at as Vector2).distance_to(goal) < 0.025 and not fleeing:
				animal.wait = (1.7 if i==0 else 1.05) + 1.32*(0.5+0.5*sin(float(animal.step_count)*2.71))


func forage(animal: Dictionary, i: int, t: float, deer) -> Vector2:
	var mind: Needs = animal.mind
	var goal: Vector2 = animal.at
	var best := -INF
	for j in 12:
		var along := rng.randf_range(0.51,2.80) if i==0 else -rng.randf_range(0.48,2.33)
		var p: Vector2 = animal.den + Vector2(along,rng.randf_range(-0.94,0.81))
		if p.distance_to(animal.at)<0.41 or terrain.height_at(p.x,p.y)<0.48 or terrain.steepness_at(p.x,p.y)>0.11:
			continue
		if nearby(deer,surface(p),1.74,2.) or nearby(deer,surface(p.lerp(animal.at,0.5)),1.38,2.):
			continue
		var age: float = t-mind.reached.get(Vector2i(p.round()),-30.)
		var score := clampf(age/12.,0.,1.) + rng.randf()*0.37
		if mind.action=="drink":
			score -= p.distance_to(mind.water)
		elif mind.action=="feed":
			score -= terrain.steepness_at(p.x,p.y)*4.
		else:
			score += 0.24*p.distance_to(animal.at)
		if score>best:
			goal = p
			best = score
	if best==-INF:
		animal.wait = 0.41
	return goal


func nearby(visitor: Node3D, p: Vector3, radius: float, ceiling: float) -> bool:
	if not is_instance_valid(visitor) or not visitor.is_visible_in_tree():
		return false
	var delta := visitor.global_position - to_global(p)
	return absf(delta.y) < ceiling and Vector2(delta.x,delta.z).length_squared() < radius*radius


func begin_bound(animal: Dictionary, goal: Vector2, i: int, fleeing: bool, dt: float) -> void:
	var p: Vector2 = animal.at
	var toward := goal - p
	var heading := atan2(-toward.y,toward.x)
	animal.yaw = lerp_angle(float(animal.yaw),heading,1.0-exp(-dt*(20.0 if fleeing else 10.0)))
	if absf(angle_difference(float(animal.yaw),heading)) > 0.28 and p.distance_to(animal.den) > 0.07:
		return
	animal.yaw = heading
	animal.age = 0.0
	animal.step_count += 1
	var stride := (0.64 if i==0 else 0.38) * (1.24 if fleeing else 1.0)
	stride *= 0.93 + 0.09*sin(float(animal.step_count)*2.91)
	animal.launch = p
	animal.landing = p.move_toward(goal,stride)
	animal.duration = (0.50 if i==0 else 0.32) * (0.73 if fleeing else 1.0)


func pose(animal: Dictionary, index: int, t: float, dt: float) -> void:
	var body: Node3D = animal.body
	var active := float(animal.duration) > 0.0
	var beat := float(animal.age)/float(animal.duration) if active else 0.0
	var lift := sin(PI*clampf(inverse_lerp(0.15,0.91,beat),0.0,1.0))
	var load := sin(PI*clampf(beat/0.18,0.0,1.0))
	var stride: float = (animal.launch as Vector2).distance_to(animal.landing) if active else 0.0
	var effort := smoothstep(0.0,0.27,stride)
	var attention: float = animal.listen
	var listening := attention*(1.0-lift)*(1.0-load)
	var pitch := effort*(0.34*lift*cos(PI*beat) - 0.19*load)+0.19*listening
	var distance := (animal.at as Vector2).distance_to(animal.den)
	var tunnel := 1.0-smoothstep(0.04,0.29,distance)
	body.visible = distance > 0.04
	body.position = surface(animal.at)+Vector3.UP*((0.15 if index==0 else 0.085)*lift*effort-0.037*load*effort-0.39*tunnel)
	body.rotation = Vector3(0,float(animal.yaw),pitch)
	var settling := 1.0-smoothstep(0.12,0.39,float(animal.wait))
	var feeding: float = move_toward(float(animal.feeding), (1.0-0.55*settling)*(1.0-attention) if not active else 0.0,dt*5.0)
	animal.feeding = feeding
	var chewing := sin(t*26.0+2.9*index)
	animal.head.rotation.z = -0.79*feeding+(0.43+chewing*0.019)*attention-0.47*pitch+chewing*0.045*feeding
	var glance := clampf(angle_difference(float(animal.yaw),float(animal.watch)),-1.08,1.08)
	animal.head.rotation.y = glance*attention+0.12*sin(t*1.9+index)*feeding
	animal.tail.rotation.z = (0.25 if index==0 else 0.64)*lift-0.11*sin(t*4.3)*feeding
	animal.tail.rotation.y = 0.28*sin(t*3.5-0.83)*feeding-0.29*lift*sin(PI*beat)
	for j in 2:
		var twitch := pow(maxf(0.0,sin(t*2.1+4.1*j)),18.0)
		var side := 2.0*j-1.0
		var toward := 0.5+0.5*side*sin(glance)
		animal.ears[j].rotation.z = 0.06+0.17*twitch+0.75*lift*effort+0.29*load-0.47*listening*toward
		animal.ears[j].rotation.x = side*(0.15+0.16*twitch+0.42*listening*toward)
		animal.ears[j].rotation.y = glance*0.86*listening
	for k in 4:
		var paw: Node3D = animal.feet[k]
		var front := k%2 == 1
		var swing := (0.74-1.46*beat) if front else (1.6*beat-0.98)
		var base := Vector3(-0.138+0.28*(k%2),0.159,0.079 if k>=2 else -0.079)
		paw.rotation.z = swing*lift*effort
		paw.position = base + Vector3(swing*0.10*lift,0.036*lift,0)*effort
		var pad := body.to_global(paw.position + paw.basis*Vector3(0.045,-0.16,0))
		var ground_y: float = terrain.height_at(pad.x,pad.z)-0.39*tunnel
		paw.position.y += (ground_y-pad.y)/body.scale.y * (1.0-lift)
