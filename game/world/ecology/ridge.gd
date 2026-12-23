extends Node3D
## Ridge residents choose nearby terrain and respond to the weather and each other.
const Forms := preload("res://world/nest/forms.gd")
const HOMES := [Vector2(-14.12,-21.8),Vector2(-12.56,-21.13),Vector2(-5.98,-21.4)]
const HERD_CLEARANCE := 1.30
var herd := []
var birds := []
var ground: Node
var rng := RandomNumberGenerator.new()
var session_seed: int
var last := -1.0
var last_day := -1
var forage := {}


func setup(land: Node, session: int) -> void:
	ground = land
	session_seed = session
	for i in 3:
		herd.append(goat(i))
	for i in 4:
		birds.append(raptor(i == 0))


func air_threat() -> Vector3:
	if not birds.is_empty() and birds[0].body.is_visible_in_tree():
		return birds[0].body.global_position
	return Vector3.INF


func goat(index: int) -> Dictionary:
	var body := Node3D.new()
	add_child(body)
	var kid := index==1
	body.scale = Vector3.ONE * [0.732,0.49,0.67][index]
	var snow := Color("eadbc0").lerp(Color("fff1cc"),index*0.14)
	var side := Color("bca685")
	var dark := Color("554343")
	var black := Color("271f23")
	var mane := Forms.new()
	mane.loft([Vector4(-0.81,0.94,0.035,0.04),Vector4(-0.68,0.95,0.30,0.24),
		Vector4(-0.39,0.95,0.38,0.32),Vector4(0.14,0.96,0.37,0.31),
		Vector4(0.46,1.06,0.44,0.33),Vector4(0.67,1.08,0.29,0.21),
		Vector4(0.73,1.0,0.05,0.08)],[[snow,snow,side],[snow,snow,side]],9)
	mane.rod(Vector3(-0.62,1.07,0),Vector3(-0.91,1.25,0),0.105,0.036,snow)
	for i in 9:
		var x := -0.62+i*0.15
		mane.rod(Vector3(x,0.84,-0.14),Vector3(x-0.12,0.56+sin(i*4.)*0.064,-0.12),0.136,0.012,side)
	var mantle := mane.finish(body,"Mantle")
	var head := Node3D.new()
	body.add_child(head)
	head.position = Vector3(0.43,1.16,0)
	var mask := Forms.new()
	mask.rod(Vector3.ZERO,Vector3(0.39,0.46,0),0.32,0.20,snow,8)
	mask.loft([Vector4(0.24,0.49,0.06,0.05),Vector4(0.45,0.53,0.24,0.176),
		Vector4(0.62,0.48,0.185,0.155),Vector4(0.85,0.36,0.095,0.089),Vector4(0.89,0.36,0.066,0.09)],
		[[snow,side],[snow,snow,side],[snow,side],[dark]],8)
	mask.rod(Vector3(0.55,0.38,0),Vector3(0.51,0.06,0),0.115,0.008,side)
	for sign_z: float in [-1.,1.]:
		mask.oval(Vector3(0.61,0.516,sign_z*0.153),Vector3(0.04,0.034,0.021),black,5)
		mask.rod(Vector3(0.41,0.61,sign_z*0.09),Vector3(0.26,0.74,sign_z*0.29),0.09,0.012,side)
		var horn := Vector3(0.48,0.657,sign_z*0.105)
		for k in (2 if kid else 6):
			var next := horn+Vector3(0.012-0.026*k,0.113-0.013*k,sign_z*0.011)
			mask.rod(horn,next,0.066-k*0.010,0.054-k*0.010,black if k%2==0 else dark)
			horn = next
	mask.finish(head,"Horns and beard")
	var legs := []
	for k in 4:
		var thigh := Forms.new()
		var shin := Forms.new()
		var hoof := Forms.new()
		var side_color := side if k%2 else snow
		thigh.rod(Vector3.ZERO,Vector3.DOWN*0.43,0.151,0.087,side_color)
		shin.rod(Vector3.ZERO,Vector3.DOWN*0.43,0.091,0.047,side)
		hoof.rod(Vector3(0,0.02,0),Vector3(0.035,-0.106,0),0.060,0.073,black)
		var hip := Vector3(0.475 if k<2 else -0.475,0.92,0.19 if k%2 else -0.19)
		legs.append({hip=hip, upper=thigh.finish(body,"Thigh",hip),
			lower=shin.finish(body,"Shin"), hoof=hoof.finish(body,"Hoof")})
	return {body=body, head=head, legs=legs, coat=mantle}


func raptor(large: bool) -> Dictionary:
	var bird := Node3D.new()
	add_child(bird)
	var feathers := Forms.new()
	var brown := Color("392b26")
	var gold := Color("dda339")
	var pale := Color("fff5cf") if large else brown
	feathers.loft([Vector4(-0.59,0,0.03,0.036),Vector4(-0.22,0,0.116,0.14),
		Vector4(0.19,0.01,0.15,0.143),Vector4(0.45,0.06,0.093,0.102),
		Vector4(0.56,0.04,0.02,0.021)],[[brown],[brown],[pale],[gold]],7)
	for j in 5:
		feathers.feather(Vector3(-0.26,0,0),Vector3(-0.75,-0.02,0.092*(j-2)),Vector3(0,0.012,0.104),pale,pale)
	feathers.finish(bird,"Tail")
	var wings := []
	var tips := []
	for side: float in [-1.,1.]:
		var wing := Forms.new()
		wing.quad(Vector3(-0.45,0,0),Vector3(0.22,0,0),Vector3(0.30,0.16,1.18*side),Vector3(-0.42,0.09,1.22*side),brown)
		var flight_feathers := Forms.new()
		for k in 8:
			var root := Vector3(0.21-0.079*k,0.0,side*-0.19)
			var end := Vector3(0.25-0.15*k,0.12-0.022*k,side*(0.80-0.015*(k-2)*(k-2)))
			flight_feathers.feather(root,end,Vector3(0.142,0.019,0),Color("483023"),Color("281f21"))
		var arm := wing.finish(bird,"Inner wing")
		wings.append(arm)
		tips.append(flight_feathers.finish(arm,"Primaries",Vector3(0,0.1,side*1.06)))
	return {body=bird, wings=wings, tips=tips}


func reset(t: float) -> void:
	rng.seed = session_seed + 3891
	last = t
	forage.clear()
	for i in herd.size():
		var actor: Dictionary = herd[i]
		actor.at = HOMES[i]
		actor.start = actor.at
		actor.goal = actor.at
		actor.elapsed = 0.0
		actor.duration = 1.0
		actor.yaw = 0.3
		actor.from_yaw = actor.yaw
		actor.to_yaw = actor.yaw
		actor.hunger = 0.42 + i*0.09
		actor.browse = 0.0
		actor.mode = "listen"
	for i in birds.size():
		var actor: Dictionary = birds[i]
		actor.body.position = Vector3(2.0-i*2.3,13.1+i*0.26,-29.0-i*1.2)
		actor.goal = actor.body.position
		actor.velocity = Vector3.ZERO
		actor.scan = 0.0
		actor.released = false
		actor.body.hide()


func sample(t: float, day: int, light: float, wind: float, rain: float, mist: float) -> void:
	if last < 0.0 or t < last or day < last_day:
		reset(t)
	var dt := clampf(t-last,0.0,0.2)
	last = t
	last_day = day
	for i in birds.size():
		bird_step(birds[i],i,t,dt,day,light,wind,rain)
	for i in herd.size():
		goat_step(herd[i],i,t,dt,day,light,rain > 0.62 or mist > 0.78)


func bird_step(actor: Dictionary, index: int, t: float, dt: float, day: int, light: float, wind: float, rain: float) -> void:
	var body: Node3D = actor.body
	var large := index == 0
	if day < (260 if large else 60):
		body.hide()
		return
	var at := body.position
	var severe := rain >= 0.78
	var roosting := severe or light < 0.29
	if roosting:
		var roost := Vector3(-14.2+index*1.63,0.0,-35.8-index*0.71)
		roost.y = maxf(ground.height_at(roost.x,roost.z)+0.48,12.4)
		actor.goal = roost
		actor.scan = 0.0
		if not actor.released or at.distance_squared_to(roost) < 1.0:
			actor.velocity = Vector3.ZERO
			body.hide()
			return
	else:
		actor.released = true
		actor.scan -= dt
		if actor.scan <= 0.0 or at.distance_squared_to(actor.goal) < 1.25:
			bird_target(actor,index)
	body.show()
	var direction := at.direction_to(actor.goal)
	if not roosting:
		var ahead := at+direction*1.1
		var clearance: float = maxf(ground.height_at(at.x,at.z),ground.height_at(ahead.x,ahead.z))
		direction.y = maxf(direction.y,clampf((clearance+1.4-at.y)*0.8,0.0,1.0))
	var velocity: Vector3 = actor.velocity.lerp(direction*(5.7 if severe else 3.6),1.0-exp(-dt*1.8))
	actor.velocity = velocity
	body.position += velocity*dt
	body.position.y = maxf(body.position.y,ground.height_at(body.position.x,body.position.z)+0.38)
	var yaw := atan2(-velocity.z,velocity.x) if velocity.length_squared()>0.022 else body.rotation.y
	var bank := clampf(angle_difference(body.rotation.y,yaw),-0.62,0.62)
	body.rotation = Vector3(lerpf(body.rotation.x,bank,1.0-exp(-dt*3.0)),
		lerp_angle(body.rotation.y,yaw,1.0-exp(-dt*6.0)),clampf(velocity.y*0.15,-0.34,0.34))
	body.scale = Vector3.ONE*(0.795 if large else 0.22)
	var effort := clampf((0.29 if large else 0.61)+velocity.y*0.36+wind*0.17,0.08,0.96)
	var stroke := t*(12.4 if large else 26.6)+index*0.46
	var beat := (0.85*sin(stroke)+0.21*sin(stroke*2.0-1.34))*effort
	for j in 2:
		var sign_z := 1.0-2.0*j
		actor.wings[j].rotation.x = sign_z*(beat+0.11+0.047*sin(t*2.4+j))
		actor.tips[j].rotation.x = sign_z*(0.19+sin(stroke-0.92)*effort*0.60)


func bird_target(actor: Dictionary, index: int) -> void:
	var at: Vector3 = actor.body.position
	var heading: Vector3 = actor.velocity
	var eagle := air_threat() if index > 0 else Vector3.INF
	var kid: Node3D = herd[1].body
	var best := -INF
	for attempt in 7:
		var target := Vector3(clampf(at.x+rng.randf_range(-11.0,11.0),-15.0,15.0),0.0,
			clampf(at.z+rng.randf_range(-9.0,9.0),-39.0,-21.0))
		target.y = maxf(ground.height_at(target.x,target.z)+1.6,
			(13.7 if index == 0 else 12.3)+rng.randf_range(-0.66,0.96))
		var score := rng.randf_range(0.0,0.66)-0.04*absf(at.distance_to(target)-6.5)
		score += 0.49*heading.normalized().dot(at.direction_to(target))
		if eagle.is_finite():
			score -= 3.0/(1.0+0.19*target.distance_to(eagle))
		if index == 0 and kid.is_visible_in_tree() and at.distance_to(kid.global_position)<15.0:
			var gap := target.distance_to(kid.global_position)
			score += 2.6/(1.0+0.24*gap)
		for other in birds:
			if other != actor and other.body.visible:
				score -= 0.83*exp(-target.distance_squared_to(other.body.position)*0.11)
		if score > best:
			best = score
			actor.goal = target
	actor.scan = rng.randf_range(1.8,4.1)


func goat_step(actor: Dictionary, index: int, t: float, dt: float, day: int, light: float, shelter: bool) -> void:
	var body: Node3D = actor.body
	body.visible = day >= 180 and light > 0.17
	if not body.visible:
		return
	var at: Vector2 = actor.at
	var eagle := air_threat()
	var eye := Vector3(at.x,ground.height_at(at.x,at.y)+0.9,at.y)
	var alarm := eagle.is_finite() and eye.distance_squared_to(eagle) < 55.0
	var following: bool = index == 1 and at.distance_squared_to(herd[0].at)>5.76
	actor.elapsed += dt
	actor.hunger = minf(1.0,actor.hunger+dt*0.049)
	if actor.mode == "walk":
		var part := smoothstep(0.0,actor.duration,actor.elapsed)
		actor.at = actor.start.lerp(actor.goal,part)
		actor.yaw = lerpf(actor.from_yaw,actor.to_yaw,part)
		if part >= 1.0:
			actor.mode = "listen"
			actor.elapsed = 0.0
			actor.duration = rng.randf_range(0.35,0.91)
	elif (alarm or following or shelter) and actor.elapsed > 0.25:
		goat_target(actor,index,t,eagle if alarm else Vector3.INF,shelter)
	elif actor.mode == "browse":
		actor.hunger = maxf(0.16,actor.hunger-dt*0.097)
		if actor.elapsed >= actor.duration:
			forage[Vector2i(at*2.0)] = t
			actor.mode = "listen"
			actor.elapsed = 0.0
			actor.duration = rng.randf_range(0.68,1.74)
	elif actor.elapsed >= actor.duration:
		if actor.hunger > 0.31 and t-float(forage.get(Vector2i(at*2.0),-40.0)) > 9.0:
			actor.mode = "browse"
			actor.elapsed = 0.0
			actor.duration = rng.randf_range(2.1,4.6)
		else:
			goat_target(actor,index,t,Vector3.INF,false)
	actor.browse = move_toward(actor.browse,1.0 if actor.mode == "browse" and not alarm else 0.0,dt*2.8)
	goat_pose(actor,index,t,eagle if alarm else Vector3.INF)


func goat_target(actor: Dictionary, index: int, t: float, eagle: Vector3, shelter: bool) -> void:
	var at: Vector2 = actor.at
	var home: Vector2 = HOMES[0] if index == 1 else HOMES[index]
	var mother: Vector2 = herd[0].at
	var maternal_gap := at.distance_squared_to(mother)
	var herd_limit := maxf(12.25,maternal_gap-0.42)
	var chosen := at
	var best := -INF
	for attempt in 11:
		var candidate := at+Vector2.from_angle(rng.randf_range(0.0,TAU))*rng.randf_range(0.58,2.13)
		if candidate.distance_squared_to(home)>16.0 or (index == 1 and candidate.distance_squared_to(mother)>herd_limit):
			continue
		if not herd_path_clear(actor,at,candidate):
			continue
		var height: float = ground.height_at(at.x,at.y)
		var slope := 0.0
		for j in range(1,5):
			var point := at.lerp(candidate,j*0.25)
			var next: float = ground.height_at(point.x,point.y)
			slope = maxf(slope,absf(next-height))
			height = next
		if height < 0.6 or slope > 0.35 or ground.steepness_at(candidate.x,candidate.y)>0.23:
			continue
		var regrowth := clampf((t-float(forage.get(Vector2i(candidate*2.0),-40.0)))*0.09,0.0,1.0)
		var score := regrowth*0.86-slope*1.9+rng.randf_range(-0.14,0.14)
		if index == 1:
			score -= 0.57*absf(candidate.distance_to(mother)-1.66)
		for other in herd:
			if other != actor:
				score -= 2.3*exp(-candidate.distance_squared_to(other.at)*2.0)
		if eagle.is_finite():
			score += 0.63*candidate.distance_to(Vector2(eagle.x,eagle.z))
		if shelter:
			score -= absf(home.y-1.3-candidate.y)*0.73
		if score > best:
			best = score
			chosen = candidate
	actor.elapsed = 0.0
	if chosen == at:
		actor.mode = "listen"
		actor.duration = 0.62
		return
	actor.mode = "walk"
	actor.start = at
	actor.goal = chosen
	actor.from_yaw = actor.yaw
	var heading := atan2(at.y-chosen.y,chosen.x-at.x)
	actor.to_yaw = actor.yaw+angle_difference(actor.yaw,heading)
	actor.duration = 0.62+at.distance_to(chosen)*(0.71 if eagle.is_finite() else 1.17)


func herd_path_clear(actor: Dictionary, start: Vector2, end: Vector2) -> bool:
	# Reserve each remaining walking segment. Endpoints alone let a goat
	# cross through a partner that is walking toward a different patch.
	for other in herd:
		if other == actor:
			continue
		var here: Vector2 = other.at
		var there: Vector2 = other.goal if other.mode == "walk" else here
		if here.distance_squared_to(Geometry2D.get_closest_point_to_segment(here,start,end))<HERD_CLEARANCE*HERD_CLEARANCE:
			return false
		if here == there:
			continue
		if Geometry2D.segment_intersects_segment(start,end,here,there) != null:
			return false
		if there.distance_squared_to(Geometry2D.get_closest_point_to_segment(there,start,end))<HERD_CLEARANCE*HERD_CLEARANCE:
			return false
		if start.distance_squared_to(Geometry2D.get_closest_point_to_segment(start,here,there))<HERD_CLEARANCE*HERD_CLEARANCE:
			return false
		if end.distance_squared_to(Geometry2D.get_closest_point_to_segment(end,here,there))<HERD_CLEARANCE*HERD_CLEARANCE:
			return false
	return true


func goat_pose(actor: Dictionary, index: int, t: float, eagle: Vector3) -> void:
	var body: Node3D = actor.body
	var walking: bool = actor.mode == "walk"
	var at: Vector2 = actor.at
	var start: Vector2 = actor.start if walking else at
	var end: Vector2 = actor.goal if walking else at
	var phase := smoothstep(0.0,actor.duration,actor.elapsed) if walking else 0.0
	var yaw: float = actor.yaw
	var steps := maxi(1,ceili(start.distance_to(end)*2.7))
	var footfall := TAU*phase*steps
	var weight := sin(PI*phase)
	var bounce := weight*0.032*cos(footfall)
	body.position = Vector3(at.x,ground.height_at(at.x,at.y)+bounce,at.y)
	var fore := Vector2(cos(yaw),-sin(yaw))*0.43
	var flank := fore.orthogonal()*0.56
	var nose: float = ground.height_at(at.x+fore.x,at.y+fore.y)
	var rump: float = ground.height_at(at.x-fore.x,at.y-fore.y)
	var left: float = ground.height_at(at.x-flank.x,at.y-flank.y)
	var right: float = ground.height_at(at.x+flank.x,at.y+flank.y)
	var shift := weight*sin(footfall-0.42)
	var tuck := weight*cos(footfall*2.0-0.83)
	body.rotation = Vector3(clampf(atan2(left-right,2.0*flank.length()),-0.27,0.27)+0.059*shift,
		yaw,clampf(atan2(nose-rump,2.0*fore.length()),-0.37,0.37)+0.044*tuck)
	var shoulders := 0.068*shift
	actor.coat.rotation.y = shoulders
	actor.coat.position = Vector3(0.0,0.012*sin(t*2.05+index)-0.021*tuck,0.052*shift)
	actor.head.position = Vector3(0.43,1.16-0.026*tuck,0.052*shift-0.42*shoulders)
	for j in actor.legs.size():
		place_hoof(body,actor.legs[j],j,phase,steps,start,end,
			actor.from_yaw if walking else yaw,actor.to_yaw if walking else yaw)
	var search := sin(t*1.41+index)
	var watch := 0.13*search
	if eagle.is_finite():
		var sight := body.to_local(eagle)
		watch += clampf(atan2(-sight.z,sight.x),-0.91,0.91)
	elif index == 1:
		var dam: Node3D = herd[0].body
		var sight := body.to_local(dam.global_position)
		watch -= clampf(atan2(sight.z,maxf(0.46,sight.x)),-0.75,0.75)*0.53
	var muzzle := body.to_global(Vector3(0.89,0.0,0.0))
	var uphill: float = ground.height_at(muzzle.x,muzzle.z)-body.position.y
	var nod := -1.76+clampf(uphill/body.scale.y,-0.22,0.17)+0.07*search+0.035*sin(t*17.0+index)
	var browse: float = actor.browse
	actor.head.rotation.z = lerpf(0.045*search+bounce*1.6+(0.23 if eagle.is_finite() else 0.0),nod,browse)
	actor.head.rotation.y = shoulders+watch*(1.0-browse)+0.17*browse*sin(t*1.6+index)


func place_hoof(body: Node3D, leg: Dictionary, index: int, progress: float, steps: int,
	start: Vector2, end: Vector2, start_yaw: float, end_yaw: float) -> void:
	# Each swing has two terrain anchors. The hoof stays at its last anchor
	# until its turn to swing even as the chest passes over it.
	var delay: float = [0.03,0.49,0.70,0.25][index]
	var cycle := progress*steps
	var n := floorf(cycle-delay)
	var a := clampf(n/steps,0.0,1.0)
	var b := clampf((n+1.0)/steps,0.0,1.0)
	var swing := smoothstep(0.0,0.29,cycle-delay-n)
	if n < 0.0:
		a = 0.0
		b = 0.0
	var hip: Vector3 = leg.hip
	var offset := Vector2(hip.x+0.02,hip.z)*body.scale.x
	var takeoff := start.lerp(end,a)+offset.rotated(-lerpf(start_yaw,end_yaw,a))
	var touch := start.lerp(end,b)+offset.rotated(-lerpf(start_yaw,end_yaw,b))

	var land := takeoff.lerp(touch,swing)
	var climb := sin(PI*swing)*0.053*smoothstep(0.0,0.12,takeoff.distance_to(touch))
	var heel := body.to_local(to_global(Vector3(land.x,ground.height_at(land.x,land.y)+0.095*body.scale.y+climb,land.y)))
	var length := hip.distance_to(heel)
	var axis := (heel-hip).normalized()
	var bend := Vector3.RIGHT*(1.0 if index>=2 else -1.0)
	var knee := hip.lerp(heel,0.51)+(bend-axis*bend.dot(axis)).normalized()*sqrt(maxf(0.003,0.44*0.44-length*length*0.25))
	bone(leg.upper,hip,knee)
	bone(leg.lower,knee,heel)
	leg.hoof.position = heel
	leg.hoof.rotation.z = -0.31*sin(TAU*swing)


func bone(segment: Node3D, root: Vector3, tip: Vector3) -> void:
	var axis := tip-root
	segment.position = root
	segment.basis = Basis(Quaternion(Vector3.DOWN,axis.normalized())).scaled_local(Vector3(1,axis.length()/0.43,1))
