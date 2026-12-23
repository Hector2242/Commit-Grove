extends Node3D
## The late-year residents borrow the same locomotion and contact solvers
## as their parents. All clock and encounter state belongs to this view.
const Walker := preload("res://world/wildlife/walker.gd")
const Offspring := preload("res://world/ecology/offspring.gd")
const Needs := preload("res://world/wildlife/needs.gd")
const Lake := preload("res://world/ecology/lake_swim.gd")
var rng := RandomNumberGenerator.new()
var readiness := 0.84
var drift := 0.
var heading_x := 1.
var migrating := false
var brood: Array[Dictionary] = []
var visit := 0.
var patience := 0.
var return_after := 0.
var calf: Walker
var fawn: Walker
var young: Array[MeshInstance3D] = []
var flock: Array[Dictionary] = []
var stag: Walker
var sky: ShaderMaterial
var lake: ShaderMaterial
var aurora := 0.0
var clear_since := -1.0
var last_sky := -1.0
var season := 0
var lilies := Node3D.new()


func configure(eco, day: int) -> void:
	if not lilies.get_parent():
		rng.seed = eco.visitors.session_seed ^ 5041
		add_child(lilies)
	lilies.visible = day>=130
	if lilies.visible and lilies.get_child_count()==0:
		make_lilies()
	sky = eco.world.weather.sky
	lake = eco.world.weather.lake
	if day<340:
		migrating = false
		readiness = 0.84
	if day<365:
		return_after = 0.
		clear_since = -1.
		set_aurora(0.,0.)
		if stag:
			stag.hide()
	if calf:
		calf.hide()
	if fawn:
		fawn.hide()
	for bird in flock:
		bird.body.hide()
	for duckling in young:
		duckling.hide()
	season = maxi(0,day-340)/30%4
	if day>=320 and young.is_empty() and eco.shore.ducks.size()==2:
		for i in 3:
			var baby := MeshInstance3D.new()
			baby.mesh = eco.shore.ducks[1].mesh
			baby.material_override = eco.shore.paint(4)
			baby.scale = Vector3.ONE*(0.76-0.035*i)
			baby.hide()
			add_child(baby)
			young.append(baby)
			brood.append({flank=0.32 if i%2 else -0.35,probe=0.,next=0.,velocity=Vector2.ZERO,goal=Vector2.ZERO})
	if day>=340 and flock.is_empty():
		for i in 9:
			var bird: Dictionary = eco.ridge.raptor(false)
			bird.body.hide()
			bird.effort = true
			bird.body.hide()
			flock.append(bird)


func sample(eco, t: float, dt: float, light: float) -> void:
	if eco.day<320:
		return
	if eco.encounter.elk:
		calf = child(eco,eco.encounter.elk,eco.visitors.bear,calf,0.325,dt)
	fawn = child(eco,eco.visitors.doe,eco.visitors.buck,fawn,0.272,dt)
	if not young.is_empty():
		paddle(eco,t,dt)
	if eco.day>=340:
		fly(eco,t,dt,light)
	if eco.day>=365:
		ancient(eco,t,dt,light)


func make_lilies() -> void:
	var cluster := [Vector2(3.15,-2.21),Vector2(3.73,-2.48),Vector2(3.64,-1.84),
		Vector2(-6.85,1.14),Vector2(-7.45,0.81),Vector2(-6.66,0.59)]
	for i in cluster.size():
		var pad := MeshInstance3D.new()
		var shape := PlaneMesh.new()
		shape.size = Vector2.ONE*(1.36-0.19*(i%3))
		pad.mesh = shape
		pad.position = Vector3(cluster[i].x,0.097,cluster[i].y)
		pad.rotation.y = i*2.47
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://world/wildlife/pond.gdshader")
		mat.render_priority = 1
		mat.set_shader_parameter("flower",i%3==0)
		pad.material_override = mat
		pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lilies.add_child(pad)


func child(eco, parent: Walker, other: Walker, infant: Walker, size: float, dt: float) -> Walker:
	if not parent.visible:
		if infant:
			infant.hide()
			infant.trail.active = false
		return infant
	if not infant:
		infant = Walker.new()
		add_child(infant)
		var seed_value: int = eco.visitors.session_seed ^ (13 if size<0.3 else 442)
		infant.setup(eco.world.terrain,"Doe",size,null,seed_value)
		infant.trail = Offspring.new(eco.world.terrain,"Doe",null,seed_value)
		for mat in infant.layers:
			if mat.shader==Walker.Coat:
				mat.set_shader_parameter("calf",true)
	var track := infant.trail as Offspring
	var wolf = eco.visitors.night.wolf if eco.visitors.night and eco.visitors.night.hunting else null
	track.observe(parent,other,wolf,eco.storm,parent==eco.visitors.doe and not eco.encounter.fleeing.is_empty(),dt)
	var pose := track.route(track.elapsed)
	var focus := track.hazard if track.alarm and track.hazard!=Vector2.INF else track.parent_at
	var delta := focus-Vector2(pose.x,pose.y)
	var look := clampf(angle_difference(pose.z,atan2(delta.x,delta.y)),-0.89,0.89)
	infant.emerge(parent.visibility_amount)
	infant.pose(track.elapsed,look*0.76,maxf(track.attention,smoothstep(2.,3.6,delta.length())))
	return infant


func paddle(eco, t: float, dt: float) -> void:
	var shore = eco.shore
	var mother: MeshInstance3D = shore.ducks[1]
	var front := mother.basis.z.normalized()
	var right := mother.basis.x.normalized()
	var stress: float = maxf(shore.frightened,eco.storm)
	for i in young.size():
		var baby := young[i]
		var entering := not baby.visible
		baby.visible = mother.visible
		if not baby.visible:
			continue
		var state: Dictionary = brood[i]
		if entering:
			var launch := Vector2(mother.position.x,mother.position.z)
			var flank: Vector3 = right*state.flank-front*(0.45+0.26*i)
			var offset := Lake.heading(eco.world.terrain,launch,Vector2(flank.x,flank.z).normalized(),0.02,flank.length())
			baby.position = mother.position+Vector3(offset.x,0.,offset.y)*flank.length()
			baby.rotation.y = mother.rotation.y
			state.velocity = Vector2.ZERO
			state.next = t
		if t>=state.next:
			var spot := Vector2(baby.position.x,baby.position.z)
			var heading := front
			var gap := baby.position.distance_to(mother.position)
			if gap<1.45 and stress<0.1 and rng.randf()<0.21:
				state.probe = rng.randf_range(0.45,1.6)
			var goal: Vector3 = mother.position-heading*(0.45+0.26*i)+right*state.flank
			if state.probe>0. and stress<0.14 and gap<1.8:
				goal += right*state.flank*1.05
			var wish := Vector2(goal.x,goal.z)-spot
			for other in young:
				if other!=baby:
					var diff := spot-Vector2(other.position.x,other.position.z)
					wish += diff.normalized()*maxf(0.,0.52-diff.length())*2.65
			var desired := Lake.heading(eco.world.terrain,spot,wish.normalized(),0.02,0.31)
			state.goal = desired*minf(1.85+stress,wish.length()*2.5)
			state.next = t+0.115+0.012*i
		state.probe = maxf(0.,state.probe-dt)
		var velocity: Vector2 = state.velocity.lerp(state.goal,1.-exp(-6.1*dt))
		state.velocity = velocity
		var next := Vector2(baby.position.x,baby.position.z)+velocity*dt
		if Lake.water(eco.world.terrain,next,0.01):
			baby.position.x = next.x
			baby.position.z = next.y
		else:
			state.next = t
		if velocity.length_squared()>0.01:
			baby.rotation.y = lerp_angle(baby.rotation.y,atan2(velocity.x,velocity.y),1.-exp(-6.*dt))
		baby.position.y = 0.045+0.012*sin(t*6.23+i)
		baby.rotation.z = 0.07*sin(t*5.2+i)
		baby.material_override.set_shader_parameter("turn",0.39*sin(2.91*t+i))
		baby.material_override.set_shader_parameter("dip",smoothstep(0.,0.76,state.probe)*(1.-stress))


func fly(eco, t: float, dt: float, light: float) -> void:
	if not migrating:
		heading_x = 1. if season<2 else -1.
	var direction := heading_x
	var count: int = [7,5,9,4][season]
	var threat: Vector3 = eco.ridge.air_threat()
	var storm: bool = light<0.2 or eco.rain>0.46
	if not migrating:
		var safe := smoothstep(4.2,11.,threat.distance_to(Vector3(-32.*direction,14.,-33.)))
		var support: float = light*safe*(1.-eco.rain)*clampf(1.-0.63*eco.wind,0.23,1.)
		readiness = clampf(readiness+dt*(support/(49.+9.*season)-0.012*float(storm)),0.,1.)
		if storm or readiness<1. or safe<0.75:
			return
		migrating = true
		drift = rng.randf_range(-0.72,0.72)
		var origin := Vector3(-34.*direction,rng.randf_range(13.1,14.2),rng.randf_range(-39.,-29.))
		for i in count:
			var bird := flock[i]
			var flank := (1. if i%2 else -1.)*ceilf(i*0.5)
			bird.body.position = origin+Vector3(-absf(flank)*direction,0.08*flank,flank*1.44)
			bird.body.scale = Vector3.ONE*0.365
			bird.velocity = Vector3(direction*3.5,0.,0.)
			bird.aim = bird.velocity
			bird.next = t
			bird.energy = rng.randf_range(0.74,1.)
	var passed := true
	for i in flock.size():
		var bird := flock[i]
		var body: Node3D = bird.body
		body.visible = i<count
		if i>=count:
			continue
		var p := body.position
		if p.x*direction<35.:
			passed = false
		if t>=bird.next:
			var ahead: Vector3 = p+bird.velocity*0.85
			var ground: float = eco.world.terrain.height_at(ahead.x,ahead.z)
			var lift := maxf(0.,ground+3.25-minf(p.y,ahead.y))
			var cruise: float = 13.48+0.7*bird.energy+eco.wind*0.5
			var wish := Vector3(direction*(5.6 if storm else 3.86),0.74*(cruise-p.y)+lift,drift)
			wish.z += clampf(-42.-p.z,0.,2.)-clampf(p.z+25.,0.,2.)
			var close := Vector3.ZERO
			var matching := Vector3.ZERO
			var mates := 0
			for j in count:
				if j==i:
					continue
				var delta: Vector3 = flock[j].body.position-p
				var d := delta.length_squared()
				if d<19.:
					matching += flock[j].velocity
					mates += 1
					close += delta*(0.11-0.51/maxf(0.35,d))
			if mates:
				wish += (matching/mates-wish)*0.34+close
			var alarm := 1.-smoothstep(1.2,7.2,p.distance_to(threat))
			if alarm>0.:
				wish += ((p-threat).normalized()+Vector3.UP)*alarm*2.9
			wish.z += rng.randf_range(-0.35,0.35)*(1.+eco.wind)
			bird.aim = wish
			bird.next = t+rng.randf_range(0.16,0.29)
		var v: Vector3 = bird.velocity.lerp(bird.aim,1.-exp(-dt*2.9))
		bird.velocity = v
		body.position += v*dt
		body.rotation = Vector3(0.,atan2(-v.z,v.x),clampf(v.y*0.38,-0.48,0.48))
		var stroke := 14.4*t+i*1.69
		var flap := smoothstep(0.11,0.69,bird.energy+eco.wind*0.37+maxf(v.y,0.))
		bird.energy = clampf(bird.energy+dt*(-0.58 if bird.effort else 0.5),0.,1.)
		if bird.energy<0.14 or bird.energy>0.90:
			bird.effort = bird.energy>0.9
		for j in 2:
			bird.wings[j].rotation.x = (1.-2.*j)*(0.11+0.73*flap*sin(stroke))
			bird.tips[j].rotation.x = (1.-2.*j)*(0.18+0.56*flap*sin(stroke-1.02))
	if passed:
		migrating = false
		for bird in flock:
			bird.body.hide()
		readiness = 0.


func build_stag(eco) -> void:
	stag = Walker.new()
	add_child(stag)
	eco.world.lanterns.crossing = stag
	stag.setup(eco.world.terrain,"Buck",0.558,null,eco.visitors.session_seed)
	for mat in stag.layers:
		if mat.shader == Walker.Coat:
			mat.set_shader_parameter("ivory",true)
	stag.trail.needs = Needs.new("Stag",eco.visitors.session_seed)
	stag.trail.needs.home = Vector2(7.37,5.4)
	stag.trail.needs.water = Vector2(0.41,5.65)


func ancient(eco,t: float,dt: float,light: float) -> void:
	var clear: float = (1.-smoothstep(0.03,0.26,light))*(1.-smoothstep(0.04,0.65,maxf(eco.rain,eco.snow)))
	if clear<0.001:
		clear_since = -1.
		if stag:
			stag.hide()
		set_aurora(0.,0.)
		return
	if not stag:
		build_stag(eco)
	if clear_since<0. or t<clear_since:
		clear_since = t
		visit = 0.
		patience = rng.randf_range(37.,71.)
		var origin := Vector2(6.14,7.38)
		for attempt in 18:
			var p := Vector2(rng.randf_range(5.3,9.72),rng.randf_range(4.1,8.61))
			if stag.trail.passable(p,0.18) and stag.trail.room_to_turn(p):
				origin = p
				break
		stag.trail.relocate(origin,rng.randf_range(-2.35,-1.13),0.)
	var wolf = eco.visitors.night.wolf if eco.visitors.night else null
	var near := 0.
	var look := 0.
	if wolf and wolf.visible:
		var delta: Vector3 = wolf.position-stag.position
		near = 1.-smoothstep(2.5,9.6,delta.length())
		look = clampf(angle_difference(stag.rotation.y,atan2(delta.x,delta.z)),-1.,1.)*near
	if eco.still:
		set_aurora(clear,0.)
		stag.emerge(clear)
		stag.pose(visit)
		return
	if t<return_after:
		return
	if clear<0.7 and visit<=0.:
		return
	visit += dt
	patience -= dt*(1.+near*4.6+(1.-clear)*2.)
	var glow := clear*smoothstep(0.,3.1,visit)*smoothstep(0.,3.9,patience)
	set_aurora(glow,visit)
	stag.emerge(smoothstep(0.35,0.97,glow))
	if patience<=0.:
		return_after = t+rng.randf_range(129.,310.)
		clear_since = -1.
		return
	if stag.visible:
		var leg := stag.trail.outing(visit)
		var moving := visit<leg.finish()-leg.pause
		var spot := Vector2(stag.position.x,stag.position.z)
		stag.trail.needs.review(visit,spot,moving,not moving and not leg.alert,near,light,eco.rain,eco.snow)
		stag.trail.prepare(visit)
		stag.pose(visit,look,0.18+0.76*near)


func set_aurora(amount: float, age: float) -> void:
	if amount==0. and aurora==0.:
		return
	if age>=last_sky and age-last_sky<0.07 and amount>0.:
		return
	last_sky = age
	aurora = amount
	sky.set_shader_parameter("aurora",amount)
	sky.set_shader_parameter("veil_time",age*0.37)
	lake.set_shader_parameter("aurora",amount)
