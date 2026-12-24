extends Node3D
## The late-year residents borrow the same locomotion and contact solvers
## as their parents. All clock and encounter state belongs to this view.
const Walker := preload("res://world/wildlife/walker.gd")
const Creature := preload("res://world/wildlife/creature.gd")
var rng := RandomNumberGenerator.new()
var readiness := 0.84
var drift := 0.
var heading_x := 1.
var migrating := false
var visit := 0.
var patience := 0.
var return_after := 0.
var flock: Array[Dictionary] = []
## Eleven geese share five shapes: a body, two arms and two hands. Each shape is one draw for all of them.
var skein: Array[MultiMeshInstance3D] = []
var stag: Walker
var spirit: Creature
var next_step := 0.
var stag_glow: MeshInstance3D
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
	for bird in flock:
		bird.body.hide()
	season = maxi(0,day-340)/30%4
	if day>=340 and flock.is_empty():
		for i in 11:
			var bird: Dictionary = eco.ridge.goose()
			bird.body.hide()
			bird.effort = true
			bird.parts = bird.body.find_children("*","MeshInstance3D",true,false)
			flock.append(bird)
		share_shapes()
	show_skein(0)


func share_shapes() -> void:
	for k in flock[0].parts.size():
		var all := MultiMeshInstance3D.new()
		all.multimesh = MultiMesh.new()
		all.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		all.multimesh.mesh = flock[0].parts[k].mesh
		all.multimesh.instance_count = flock.size()
		all.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		all.layers = preload("res://world/water/mirror.gd").HIDDEN
		all.custom_aabb = AABB(Vector3(-60.,0.,-70.),Vector3(120.,40.,70.))
		add_child(all)
		skein.append(all)
		for bird in flock:
			bird.parts[k].mesh = null


## Draws the first `count` geese where their bodies are now.
func show_skein(count: int) -> void:
	for k in skein.size():
		skein[k].visible = count>0
		skein[k].multimesh.visible_instance_count = count
		for i in count:
			skein[k].multimesh.set_instance_transform(i,flock[i].parts[k].global_transform)


## Shows one goose to the renderer before the first skein comes, so that its shaders are ready.
func rehearse(on: bool) -> void:
	if not skein.is_empty() and not migrating:
		show_skein(1 if on else 0)


func sample(eco, t: float, dt: float, light: float) -> void:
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


func fly(eco, t: float, dt: float, light: float) -> void:
	if not migrating:
		heading_x = 1. if season<2 else -1.
	var direction := heading_x
	var count: int = [9,7,11,8][season]
	var threat: Vector3 = eco.ridge.air_threat()
	var storm: bool = light<0.2 or eco.rain>0.46 or eco.world.weather.snow>0.25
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
			bird.body.position = origin+Vector3(-absf(flank)*1.75*direction,0.24*flank,flank*1.5)
			bird.body.scale = Vector3.ONE*0.56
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
			var lift := maxf(0.,ground+2.4-minf(p.y,ahead.y))
			var place := (1. if i%2 else -1.)*ceilf(i*0.5)
			# The far arm flies a little higher, so the V opens toward the viewer.
			var cruise: float = 13.4+0.3*bird.energy+eco.wind*0.5+place*0.26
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
				wish += (matching/mates-wish)*0.34+close*0.8
			# Hold a place on the arm of the skein, behind and beside the bird ahead.
			var lead: Vector3 = flock[0].body.position
			wish += (lead+Vector3(-absf(place)*1.75*direction,0.,place*1.5)-p).limit_length(1.4)*0.75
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
		var stroke := 8.6*t+i*1.69
		var flap := smoothstep(0.11,0.69,bird.energy+eco.wind*0.37+maxf(v.y,0.))
		bird.energy = clampf(bird.energy+dt*(-0.58 if bird.effort else 0.5),0.,1.)
		if bird.energy<0.14 or bird.energy>0.90:
			bird.effort = bird.energy>0.9
		for j in 2:
			bird.wings[j].rotation.x = (1.-2.*j)*(0.16+0.62*maxf(flap,0.45)*sin(stroke))
			bird.tips[j].rotation.x = (1.-2.*j)*(0.10+0.52*maxf(flap,0.45)*sin(stroke-1.02))
	show_skein(count)
	if passed:
		migrating = false
		for bird in flock:
			bird.body.hide()
		show_skein(0)
		readiness = 0.


func build_stag(eco) -> void:
	stag = Walker.new()
	add_child(stag)
	eco.world.lanterns.crossing = stag
	spirit = Creature.new("Stag",0.558,eco.visitors.valley.land,eco.visitors.session_seed)
	stag.setup(eco.world.terrain,spirit,eco.visitors.session_seed)
	for mat in stag.layers:
		if mat.shader == Walker.Coat:
			mat.set_shader_parameter("ivory",true)
	var pool := ShaderMaterial.new()
	pool.shader = preload("res://world/ecology/stag_glow.gdshader")
	pool.set_shader_parameter("heights",eco.world.terrain.height_texture)
	pool.set_shader_parameter("area",eco.world.terrain.area_vector())
	var sheet := PlaneMesh.new()
	sheet.size = Vector2.ONE*6.4
	sheet.subdivide_width = 14
	sheet.subdivide_depth = 14
	sheet.material = pool
	stag_glow = MeshInstance3D.new()
	stag_glow.name = "Glow"
	stag_glow.mesh = sheet
	stag_glow.extra_cull_margin = 2.0
	stag_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stag.add_child(stag_glow)
	# It has not arrived yet. Until its first visit nothing stands in the pond.
	stag.hide()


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
		for attempt in 30:
			var p := Vector2(rng.randf_range(4.6,10.5),rng.randf_range(3.6,8.6))
			if spirit.land.fits(p,0.6) and eco.visitors.valley.free_for(spirit,p,1.6):
				origin = p
				break
		spirit.place(origin,rng.randf_range(-2.35,-1.13))
		next_step = 5.
	var wolf = eco.visitors.night.wolf if eco.visitors.night else null
	var near := 0.
	if wolf and wolf.visible:
		near = 1.-smoothstep(2.5,9.6,(wolf.position as Vector3).distance_to(stag.position))
	if eco.still:
		set_aurora(clear,0.)
		show_stag(clear)
		stag.pose()
		return
	if t<return_after:
		return
	if clear<0.7 and visit<=0.:
		return
	visit += dt
	# A wolf nearby shortens the visit. The leaving itself always takes its time.
	patience -= dt*(1.+(near*4.6+(1.-clear)*2. if patience>5. else 0.))
	var glow := clear*smoothstep(0.,5.4,visit)*smoothstep(0.,4.6,patience)
	set_aurora(glow,visit)
	show_stag(smoothstep(0.35,0.97,glow))
	if patience<=0.:
		return_after = t+rng.randf_range(129.,310.)
		clear_since = -1.
		return
	if stag.visible and dt>0.:
		wander(eco,dt,wolf,near)
		stag.pose()


## It walks through the sleeping herd without waking anyone, and stops to look at the water.
func wander(eco,dt: float,wolf,near: float) -> void:
	spirit.others = eco.visitors.valley.minds.filter(func(mind): return eco.visitors.valley.about(mind.life)).map(func(mind): return mind.life)
	spirit.gaze = Vector2(wolf.position.x,wolf.position.z) if near>0. else Vector2(-3.,-4.)
	spirit.interest = maxf(near,0.45 if spirit.speed<0.1 else 0.)
	spirit.wants_alert = 0.18+0.76*near
	if visit>=next_step and not spirit.travelling():
		next_step = visit+rng.randf_range(7.,14.)
		var middle: Vector2 = spirit.at.lerp(Vector2(2.,7.),0.35)
		var goal: Vector2 = spirit.land.somewhere(middle,4.2,0.8,rng)
		if goal.is_finite() and eco.visitors.valley.free_for(spirit,goal,1.2):
			spirit.go(goal,0.66)
	var steps := maxi(1,ceili(dt/0.05))
	for i in steps:
		spirit.advance(dt/steps)


func show_stag(amount: float) -> void:
	stag.emerge(amount)
	stag_glow.mesh.material.set_shader_parameter("glow",amount)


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
