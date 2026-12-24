extends Node3D
## Extra residents come from a local pack. Each species can be installed
## independently. No external assets are needed to open the project.
const Prowler := preload("res://world/wildlife/prowler.gd")
const Forms := preload("res://world/nest/forms.gd")
const Fur := preload("res://world/wildlife/fur.gd")
const Bough := preload("res://world/nest/bough.gd")
const Paint := preload("res://world/wildlife/night.gdshader")
const Ground := preload("res://world/wildlife/ground_sense.gd")
const PACK := "res://art/night_local/"
const SPECIES := ["wolf", "raccoon", "owl", "bat"]
const OWL := 220
const SHORE := 240
const WOLF := 280
const BEATS := [5.4, 6.08, 5.76]
const Bedtime := preload("res://world/wildlife/bedtime.gd")
var world: Node3D
## The wolf and the raccoon walk with everyone else: valley.gd moves them and this draws them.
var valley
var wolf: Prowler
var raccoon: Prowler
var minds := {}
var owl: Node3D
var bats: Array[Node3D] = []
var branch: Node3D
var perch: Vector3
var roost: Vector3
## Deep in the needles of a fir, close to the trunk. The owl spends its days there, out of sight.
var fir := Vector3.INF
var days := 0
var seed_phase := 0.0
var materials := {}
var wolf_strength := 0.0
var loaded := {}
var hunting := false
var ground: Ground
var ponds: Array = []
var previous := -1.0
var owl_prey_node: Node3D
var owl_target := Vector3.INF
var owl_velocity := Vector3.ZERO
var owl_state := "perched"
var owl_energy := 1.0
var owl_focus := 0.0
var owl_scan_left := 0.0
var owl_awake := false
var owl_spread := 0.0
var owl_stroke := 0.0
var owl_rowing := 0.0
var owl_sway := Vector3.ZERO
var owl_down := 0.0
var owl_clearance := 0.54
var owl_wait := 0.0
## Lookouts, each with the way it faces there: the bough, two boulders and a ledge over the water.
var seats: Array[Vector4] = []
var seat := Vector3.ZERO
var seat_yaw := -0.79
## The way it quarters the meadow before it drops, and how long it has sat on this lookout.
var owl_course: Array[Vector3] = []
var owl_sat := 0.0
var strikes := 0
var dice := RandomNumberGenerator.new()
var session_seed := 0
var bedtimes := {}
var bat_minds := []
var bat_captures := 0
var diving := false
var seeking_roost := false


func present(land: Node3D, day: int, session: int) -> void:
	world = land
	if not ground:
		ground = Ground.new(world.terrain,Rect2(Vector2(-20,-25),Vector2(40,37)))
	days = day
	seed_phase = (session % 103) * 0.051
	if session_seed != session:
		dice.seed = session * 7 + 13
		session_seed = session
		bedtimes.clear()
	if day >= OWL and not loaded.has("owl"):
		owl = make_animal("owl", Node3D.new())
		if owl:
			build_perch()
			owl.scale = Vector3.ONE * 0.0175
	if day >= SHORE and not loaded.has("bat"):
		for i in 3:
			var bat := make_animal("bat", Node3D.new())
			if not bat:
				break
			bat.scale = Vector3.ONE * (0.088 + 0.002 * i)
			bats.append(bat)
			bat.position = Vector3(-1.8 + 1.9 * i,3.1 + 0.4 * i,0.7 - 1.25 * i)
			bat_minds.append({"velocity":Vector3(1.6,0.0,-1.5+i),"aim":Vector3.INF,
				"source":null,"id":-1,"next":0.0,"effort":0.0,"yaw":0.0,"place":""})
	if day >= SHORE and not loaded.has("raccoon"):
		raccoon = make_animal("raccoon", Prowler.new()) as Prowler
	if day >= WOLF and not loaded.has("wolf"):
		wolf = make_animal("wolf", Prowler.new()) as Prowler
	if owl:
		# A returning winter visitor on the first night of each later season.
		var snowy := days>=400 and (days-400)%30==0
		for mat in materials[owl]:
			mat.set_shader_parameter("snowy",snowy)
	if branch:
		branch.visible = days >= OWL
	visible = days >= OWL and not materials.is_empty()
	join("Wolf", wolf, days >= WOLF, 1.09)
	join("Raccoon", raccoon, days >= SHORE, 0.68)
	if days < SHORE:
		for i in bats.size():
			bats[i].hide()
			bat_minds[i].place = ""
	hunting = false


## Gives a prowler its place among the walkers, or takes it away again.
func join(kind: String, body: Prowler, earned: bool, size: float) -> void:
	if not body:
		return
	if not earned:
		if minds.has(kind):
			valley.remove(minds[kind])
			minds.erase(kind)
		body.hide()
		return
	if minds.has(kind):
		return
	minds[kind] = valley.add(kind, size)
	if not body.life:
		body.setup(world.terrain, body.get_child(0), minds[kind].life)
	body.life = minds[kind].life
	valley.settle(minds[kind])


## Each species keeps its own hours. The first sample puts everyone where
## that hour finds them. After that they only move on foot or on the wing.
func asleep(kind: String, who := 0) -> bool:
	if minds.has(kind):
		return valley.asleep(kind)
	var key := kind+str(who)
	if not bedtimes.has(key):
		bedtimes[key] = Bedtime.new(kind,session_seed+who*61)
	return bedtimes[key].asleep(world.lighting.hour)


func make_animal(kind: String, actor: Node3D) -> Node3D:
	var path := PACK + kind + ".glb"
	loaded[kind] = true
	if not ResourceLoader.exists(path):
		actor.free()
		return null
	var scene := load(path) as PackedScene
	if not scene:
		actor.free()
		return null
	var model := scene.instantiate() as Node3D
	actor.name = kind.capitalize()
	add_child(actor)
	actor.add_child(model)
	for surface in model.find_children("*", "MeshInstance3D", true, false):
		var original: StandardMaterial3D = surface.mesh.surface_get_material(0)
		var mat := ShaderMaterial.new()
		mat.shader = Paint
		mat.set_shader_parameter("species", SPECIES.find(kind))
		var fringe: bool = kind == "wolf" and surface.name == &"Object_7"
		mat.set_shader_parameter("fringe", fringe)
		mat.set_shader_parameter("eyes", kind == "wolf" and original != null and original.resource_name == "eyes")
		if original and original.albedo_texture and kind != "bat":
			mat.set_shader_parameter("paint", original.albedo_texture)
			mat.set_shader_parameter("mapped", true)
		if kind == "bat":
			surface.custom_aabb = AABB(Vector3(-5,-5,-3), Vector3(10,10,6))
		elif kind == "owl":
			surface.custom_aabb = AABB(Vector3(-62,-30,-55), Vector3(124,105,110))
		else:
			surface.extra_cull_margin = 1.75
		if kind == "raccoon":
			# Long on the back, the flanks and the tail, short on the cheeks. Paws, eyes and nose stay bare.
			surface.mesh = Fur.pelt(surface.mesh, 0.30, 0.85, Vector3(0.0, -0.30, -1.0), 9, func(p: Vector3) -> float:
				return 0.0 if p.y < 7.0 or p.z > 36.0 else lerpf(5.2, 2.2, smoothstep(18.0, 30.0, p.z)))
		if fringe or kind == "bat":
			surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		surface.material_override = mat
		if kind in ["bat", "owl"]:
			actor.set_meta("plumage", mat)
		if not materials.has(actor):
			materials[actor] = []
		materials[actor].append(mat)
	return actor


func build_perch() -> void:
	var root := world.TREE_SPOT as Vector2
	var origin := Vector3(root.x, world.terrain.height_at(root.x, root.y), root.y)
	var bough := Forms.new()
	var elbow := origin + Vector3(-0.93, 1.98, 0.76)
	perch = origin + Vector3(-2.44, 2.98, 2.13)
	var end := perch + Vector3(-0.39, 0.105, 0.08)
	bough.rod(origin + Vector3(0, 1.16, 0), elbow, 0.19, 0.135, Color("543530"))
	var fork := elbow + Vector3(-0.69, 0.49, 0.59)
	bough.rod(elbow, fork, 0.141, 0.115, Color("593733"))
	bough.rod(fork, perch, 0.119, 0.082, Color("654039"))
	bough.rod(perch, end, 0.082, 0.036, Color("795044"))
	bough.rod(end, end + Vector3(-0.28, 0.32, 0.14), 0.04, 0.012, Color("835745"))
	bough.rod(elbow, elbow + Vector3(-0.24, 0.5, -0.31), 0.08, 0.025, Color("503934"))
	for tip in [end + Vector3(-0.24, 0.22, 0.09), fork + Vector3(-0.25, 0.25, -0.18)]:
		bough.rod(tip + Vector3(0.22,-0.24,0.0), tip, 0.034, 0.018, Color("734633"))
		for j in 7:
			var fan := Vector3(0.32 * cos(j * 2.4), 0.08 + 0.19*sin(2.7*j), 0.23*sin(j*2.4))
			bough.feather(tip, tip + fan, Vector3(0.015,0.072,0.05), Color("48662e"), Color("273f26"))
	roost = origin + Vector3(0.0,2.86,-0.3)
	for k in 31:
		var angle := k*2.4
		var a := perch+Vector3(0.37*cos(angle),0.02+(k%5)*0.031,0.24*sin(angle))
		var b := a+Vector3(-0.31*sin(angle),0.043*sin(angle*2.),0.28*cos(angle))
		bough.rod(a,b,0.039,0.023,Color("9b663b") if k%3 else Color("70462e"))
	branch = bough.finish(self, "Lookout")
	Bough.snowy(branch)
	perch.y += 0.135
	seats = [Vector4(perch.x, perch.y, perch.z, -0.79)]
	seat = perch
	var stump: Vector3 = world.get_node("Forest").snag.top
	seats.append(Vector4(stump.x, stump.y, stump.z, 0.25))
	for stone: Array in [[Vector2(-10.6, 7.6), 1.6, 0.9], [Vector2(11.2, 7.2), 1.4, -0.9], [Vector2(12.5, -9.0), 1.1, -0.4]]:
		var top: Vector3 = world.get_node("Rocks").peak(stone[0], stone[1])
		if is_finite(top.y):
			seats.append(Vector4(top.x, top.y + 0.10, top.z, stone[2]))


func sample(t: float) -> void:
	if not visible:
		return
	var dt := clampf(t-previous,0.0,0.20) if previous >= 0.0 and not world.paused and not world.weather.quiet else 0.0
	previous = t
	var rain: float = world.weather.rain
	var storm: float = world.weather.storm
	seeking_roost = rain>0.61 or storm>0.29
	if owl:
		owl_awake = not asleep("Owl")
		owl_flight(t,dt)
	prowl("Wolf",wolf,dt)
	prowl("Raccoon",raccoon,dt)
	hunting = wolf != null and wolf.visible
	wolf_strength = move_toward(wolf_strength,float(hunting),dt*0.9) if dt>0.0 else float(hunting)
	if days>=SHORE:
		for i in bats.size():
			hunt_insects(i,t,dt)


## Out after dusk and home before the light. The den hides the rest.
func prowl(kind: String, body: Prowler, dt: float) -> void:
	if not body or not minds.has(kind):
		return
	var mind = minds[kind]
	var rest := asleep(kind)
	if dt<=0.0:
		# A held clock keeps every body in place and only follows the light.
		var still: bool = world.weather.quiet or world.weather.visitors != null and world.weather.visitors.reduced
		if still and rest != not valley.about(mind.life):
			valley.observe(valley.time)
			valley.settle(mind)
		body.visible = valley.about(mind.life) and not (still and rest)
		if body.visible:
			body.pose()
		return
	if not valley.about(mind.life) and not rest and world.weather.rain<0.4:
		valley.leave_den(mind)
	body.visible = valley.about(mind.life)
	if body.visible:
		body.pose()


## The nearest tall fir to the lookout, and a branch two thirds up behind its trunk.
func find_fir() -> Vector3:
	var best := INF
	var found := perch + Vector3(0.0, 4.0, -14.0)
	var forest: Node = world.get_node_or_null("Forest")
	if not forest:
		return found
	for layer in forest.get_children():
		if not layer is MultiMeshInstance3D or not String(layer.name).ends_with("_needles"):
			continue
		var tall: float = layer.multimesh.mesh.get_aabb().end.y
		for i in layer.multimesh.instance_count:
			var stand: Transform3D = layer.multimesh.get_instance_transform(i)
			var height := tall * stand.basis.y.length()
			var far := Vector2(stand.origin.x - perch.x, stand.origin.z - perch.z).length()
			if height > 6.0 and stand.origin.z < perch.z - 3.0 and far < best:
				best = far
				found = stand.origin + Vector3(0.0, height * 0.56, -0.35)
	return found


func owl_flight(t: float, dt: float) -> void:
	owl.position -= owl_sway
	owl_sway = Vector3.ZERO
	var settled := not owl_awake or seeking_roost
	if not fir.is_finite():
		fir = find_fir()
		owl.rotation.y = -0.79
		owl_state = "away" if settled else "perched"
		owl.position = fir if settled else seat
	if dt <= 0.0 and world.weather.quiet:
		owl_state = "away" if settled else "perched"
		owl.position = fir if settled else seat
	if dt > 0.0:
		if owl_state == "away":
			owl_wait = owl_wait - dt if not settled else 2.5
			if owl_wait <= 0.0:
				owl_state = "return"
				take_seat()
				owl_velocity = (seat - fir).normalized() * 1.4
		elif settled and owl_state != "leave":
			owl_state = "leave"
			owl_prey_node = null
			owl_velocity = (owl_velocity + (fir - owl.position).normalized() * 1.2 + Vector3.UP * 1.3).limit_length(5.6)
		if owl_state == "perched":
			owl_energy = move_toward(owl_energy,1.0,dt*0.31)
			owl_scan_left -= dt
			owl_sat += dt
			# Between flights it sits and listens for a good while.
			owl_wait -= dt
			if owl_wait <= 0.0 and owl_prey_node == null and owl_energy >= 0.92:
				# Mostly it hunts voles: a slow pass or two over the grass, then straight down.
				var roll := dice.randf()
				if roll < 0.50 and plan_quartering():
					owl_state = "quarter"
					owl_velocity = Vector3(sin(seat_yaw), 0.5, cos(seat_yaw)) * 2.0
				elif roll < 0.72 and owl_sat > 25.0:
					take_seat()
					owl_state = "return"
					owl_velocity = Vector3.UP * 1.3 + (seat - owl.position).normalized() * 1.5
				else:
					owl_wait = dice.randf_range(3.0, 8.0)
			elif owl_scan_left<=0.0 and owl_wait<=2.0:
				owl_scan_left = 0.21
				var seen: Node3D = find_owl_prey()
				if seen != owl_prey_node:
					owl_focus = 0.0
				owl_prey_node = seen
			owl_focus = move_toward(owl_focus,1.0 if owl_prey_node else 0.0,dt*0.69)
			if owl_prey_node and owl_energy>=0.92 and owl_focus>=1.0:
				owl_state = "approach"
				owl_target = owl_prey_node.global_position + Vector3.UP*1.24
				owl_velocity = (owl_target-owl.position).normalized()*2.25 + Vector3.UP*1.6
		elif owl_state == "ground":
			# Wings half open over whatever it has under its feet. A look round, then off with it.
			owl_wait -= dt
			owl_down += dt
			if owl_wait <= 0.0:
				strikes += 1
				take_seat()
				owl_state = "return"
				owl_velocity = Vector3.UP * 2.3 + (seat - owl.position).normalized() * 1.2
		elif owl_state != "away":
			fly_owl(dt)
	owl.visible = owl_state != "away"
	diving = owl_state in ["dive", "strike"]
	if not owl.visible:
		return
	var airborne := owl_state not in ["perched", "ground"]
	# Both lids come down together every few seconds.
	var doze := pow(maxf(0.0,sin(t*0.83)),90.0)+pow(maxf(0.0,sin(t*0.61+2.0)),140.0) if not airborne else 0.0
	var yaw := owl.rotation.y
	var pitch := owl.rotation.x
	var bank := owl.rotation.z
	var flare := 0.0
	# Unfold on takeoff and fold again as the feet take the weight.
	# On the ground it covers what it has caught for a moment, then shakes the wings into place.
	owl_spread = move_toward(owl_spread,1.0 if airborne else (0.5*smoothstep(0.75,0.35,owl_down) if owl_state=="ground" else 0.0),dt*(4.4 if airborne else 2.7))
	if not airborne:
		var spot := owl_target if owl_state == "ground" else seat
		owl.position = owl.position.lerp(spot,1.0-exp(-dt*9.0)) if dt>0.0 else spot
		if owl_state == "perched":
			yaw = lerp_angle(yaw,seat_yaw,1.0-exp(-dt*4.5))
		elif owl_down > 0.7:
			# It comes about in the grass until it has the clearing in front of it.
			yaw = lerp_angle(yaw,0.35 if yaw>0.0 else -0.35,1.0-exp(-dt*2.6))
		pitch = lerpf(pitch,0.0,1.0-exp(-dt*7.0))
		bank = lerpf(bank,0.0,1.0-exp(-dt*7.0))
	else:
		var bearing := atan2(owl_velocity.x,owl_velocity.z)
		bank = clampf(-angle_difference(yaw,bearing)*1.9,-0.72,0.72)
		yaw = lerp_angle(yaw,bearing,1.0-exp(-dt*8.0))
		pitch = -atan2(owl_velocity.y,Vector2(owl_velocity.x,owl_velocity.z).length())*0.72
		flare = 1.0-smoothstep(0.0,2.1,owl.position.distance_to(seat)) if owl_state=="return" else 0.0
		if owl_state == "hover":
			flare = 1.0-smoothstep(0.8,2.4,owl.position.distance_to(owl_target+Vector3.UP*1.75))
		elif owl_state == "strike":
			# Feet first, wings high.
			flare = 1.0
			pitch = lerpf(owl.rotation.x+0.32*flare,-0.25,1.0-exp(-dt*12.0))
			yaw = owl.rotation.y
			bank = 0.0
	owl.rotation = Vector3(pitch-0.32*flare,yaw,bank)
	# A turn of the head, a hold, and another turn. It hears more than it sees.
	var tempo := 1.05 if owl_state == "ground" else 0.42
	var beat := floorf(t*tempo)
	var gaze := lerpf(1.15*sin(beat*12.9898),1.15*sin((beat+1.0)*12.9898),smoothstep(0.62,0.86,fposmod(t*tempo,1.0))) if not airborne else 0.15*sin(t*1.6)
	var head_pitch := 0.10*sin(beat*4.1) if not airborne else 0.0
	if owl_state == "ground":
		head_pitch = 0.42*pow(maxf(0.0,sin(t*5.2)),3.0)
	if owl_prey_node and not airborne:
		var vector := owl_prey_node.global_position-owl.global_position
		gaze = clampf(angle_difference(yaw,atan2(vector.x,vector.z)),-1.48,1.48)
		head_pitch = clampf(atan2(-vector.y,Vector2(vector.x,vector.z).length())-0.11,-0.33,0.54)
	var plumage: ShaderMaterial = owl.get_meta("plumage")
	plumage.set_shader_parameter("spread",smoothstep(0.0,1.0,owl_spread))
	# Slow deep strokes and long glides while it quarters. Quick ones when it brakes or climbs.
	var working := 0.88
	if owl_state == "quarter":
		working = 0.74*smoothstep(-0.25,0.35,sin(t*1.9))
	elif owl_state == "hover":
		# It rows on the spot, now deep, now shallow, as it follows what moves below.
		working = 1.28+0.34*sin(t*3.1)
	elif diving or owl_state == "strike":
		working = 0.12
	owl_stroke += dt*(12.0 if owl_state == "quarter" else (24.0 if owl_state == "hover" else 18.2))
	var stroke := sin(owl_stroke)*working+(1.05 if owl_state=="strike" else 0.45)*flare
	plumage.set_shader_parameter("stroke",stroke)
	owl_rowing = move_toward(owl_rowing,float(owl_state=="hover"),dt*3.0)
	plumage.set_shader_parameter("sweep",lerpf(stroke,1.45*cos(owl_stroke)*working,owl_rowing))
	# Every stroke lifts it, and the wind never lets it hang quite still.
	owl_sway = owl_rowing*Vector3(0.40*sin(t*2.1)+0.12*sin(t*5.3),0.12*cos(owl_stroke)+0.24*sin(t*2.9),0.22*cos(t*1.6))
	owl.position += owl_sway
	owl.rotation.z += 0.26*owl_rowing*sin(t*2.1+0.9)
	plumage.set_shader_parameter("head_turn",gaze)
	plumage.set_shader_parameter("head_pitch",head_pitch)
	plumage.set_shader_parameter("doze",doze)
	plumage.set_shader_parameter("flare",flare)


func find_owl_prey() -> Node3D:
	var visitors = world.weather.visitors
	if not visitors or not visitors.ecology:
		return null
	var best := 18.5
	var target: Node3D
	for resident in visitors.ecology.understory.residents:
		var prey: Node3D = resident.body
		if not prey.is_visible_in_tree() or Vector2(resident.at).distance_squared_to(resident.den)<0.26:
			continue
		var distance := seat.distance_to(prey.global_position)
		if distance < best and ground.sight(seat,prey.global_position+Vector3.UP*0.38):
			best = distance
			target = prey
	if target:
		return target
	for bat in bats:
		if not bat.is_visible_in_tree():
			continue
		var distance := seat.distance_to(bat.global_position)
		if distance<minf(best,13.0) and ground.sight(seat,bat.global_position):
			best = distance
			target = bat
	return target


func fly_owl(dt: float) -> void:
	var has_prey := is_instance_valid(owl_prey_node) and owl_prey_node.is_visible_in_tree()
	var aim := owl_target
	var pace := 5.0
	if owl_state in ["approach","dive"]:
		owl_energy = maxf(0.0,owl_energy-dt*0.17)
		if has_prey:
			var prey := owl_prey_node.global_position
			var distance := Vector2(prey.x-owl.position.x,prey.z-owl.position.z).length()
			if distance < 4.6:
				owl_state = "dive"
			owl_target = prey + Vector3.UP*(0.46 if owl_state=="dive" else 1.62)
			aim = owl_target
			pace = 6.1 if owl_state=="dive" else 4.8
		if not has_prey or owl.position.distance_to(owl_target)<0.72 or owl_energy < 0.19:
			owl_state = "climb"
			owl_prey_node = null
			var onward := Vector3(owl_velocity.x,0.0,owl_velocity.z).normalized()
			owl_target = owl.position + onward*2.4 + Vector3.UP*2.0
			aim = owl_target
	elif owl_state=="climb" and owl.position.distance_to(owl_target)<0.93:
		take_seat()
		owl_state = "return"
	if owl_state == "quarter":
		aim = owl_course[0]
		pace = 3.5
		if owl.position.distance_to(aim) < 1.7:
			owl_course.remove_at(0)
			if owl_course.is_empty():
				owl_state = "hover"
				owl_wait = 0.62
	if owl_state == "hover":
		# It has heard something. It stops in the air over the place on beating wings.
		aim = owl_target + Vector3.UP*1.75
		pace = minf(3.5,owl.position.distance_to(aim)*3.0)
		if owl.position.distance_to(aim) < 0.75:
			owl_wait -= dt
			if owl_wait <= 0.0:
				# Somebody large has stepped in the way. It thinks better of it.
				var free := open_grass(Vector2(owl_target.x, owl_target.z))
				owl_state = "strike" if free else "return"
				if not free:
					take_seat()
	if owl_state == "strike":
		aim = owl_target
		pace = 7.4
		if owl.position.distance_to(owl_target) < 0.24:
			owl_state = "ground"
			owl_down = 0.0
			owl_wait = dice.randf_range(2.6, 5.2)
			# The grass flies apart around it.
			RenderingServer.global_shader_parameter_set("bank_gust", Vector3(owl.position.x, owl.position.z, world.shader_time() - 1.0))
			owl_velocity = Vector3.ZERO
			if world.weather.visitors and world.weather.visitors.valley:
				world.weather.visitors.valley.make_noise(Vector2(owl.position.x, owl.position.z), 6.0)
			return
	if owl_state == "leave":
		# Up over the meadow and into the needles.
		var left := owl.position.distance_to(fir)
		aim = fir + Vector3.UP*1.1*smoothstep(1.0,6.0,left)
		pace = clampf(left*1.6,1.3,4.7)
		if left<0.3:
			owl_state = "away"
			owl_velocity = Vector3.ZERO
			return
	if owl_state == "return":
		# Up first, over whatever stands between, then down onto the lookout.
		var left := Vector2(owl.position.x-seat.x,owl.position.z-seat.z).length()
		aim = seat + Vector3.UP*minf(1.5,0.24*left)*smoothstep(0.4,2.2,left)
		pace = clampf(owl.position.distance_to(seat)*1.85,1.0,4.35)
		if owl.position.distance_to(seat)<0.16:
			owl_state = "perched"
			owl_velocity = Vector3.ZERO
			owl_sat = 0.0
			owl_wait = dice.randf_range(9.0,28.0)
			return
	var floor_height: float = world.terrain.height_at(owl.position.x,owl.position.z)
	# It may come down to the grass to strike. Leaving, it needs a wingbeat or two to clear it again.
	owl_clearance = 0.10 if owl_state == "strike" else move_toward(owl_clearance,0.54,dt*0.9)
	var above := owl_clearance
	aim.y = maxf(aim.y,floor_height+above)
	var desired := (aim-owl.position).normalized()*pace
	var turn := 10.4
	if owl_state in ["quarter","return","leave"]:
		# On long legs it swings from side to side and rounds its corners.
		var far := smoothstep(2.0,5.0,owl.position.distance_to(aim))
		desired = desired.rotated(Vector3.UP,far*(0.42*sin(world.time*0.71)+0.22*sin(world.time*1.13+2.0)))
		turn = lerpf(10.4,3.2,far)
	elif owl_state == "strike":
		turn = 26.0
	owl_velocity = owl_velocity.move_toward(desired,dt*turn)
	owl.position += owl_velocity*dt
	owl.position.y = maxf(owl.position.y,world.terrain.height_at(owl.position.x,owl.position.z)+minf(0.48,above))


## Another lookout than the last one. It seldom sits in the same place twice running.
func take_seat() -> void:
	var choice := dice.randi_range(0, seats.size() - 1)
	if Vector3(seats[choice].x, seats[choice].y, seats[choice].z).distance_to(seat) < 0.5 and dice.randf() < 0.8:
		choice = (choice + 1) % seats.size()
	seat = Vector3(seats[choice].x, seats[choice].y, seats[choice].z)
	seat_yaw = seats[choice].w


## No large animal at this spot, nor right in front of it, where it would hide the owl.
func open_grass(spot: Vector2) -> bool:
	var ecology = world.weather.visitors.ecology
	var others: Array[Vector2] = []
	for mind in world.weather.visitors.valley.minds:
		if world.weather.visitors.valley.about(mind.life):
			others.append(mind.life.at)
	if ecology and ecology.year.stag and ecology.year.stag.visible:
		others.append(Vector2(ecology.year.stag.position.x, ecology.year.stag.position.z))
	for other in others:
		var off := other - spot
		if off.length() < 2.8 or off.y > 0.0 and off.y < 4.5 and absf(off.x) < 1.9:
			return false
	return true


## Two or three points low over the open meadow, and the spot in the grass where something moved.
func plan_quartering() -> bool:
	var visitors = world.weather.visitors
	if not visitors or not visitors.valley:
		return false
	var land = visitors.valley.land
	var spots: Array[Vector2] = []
	for attempt in 40:
		var p := Vector2(dice.randf_range(-12.0, 13.5), dice.randf_range(-12.0, 9.2))
		if land.on_stage(p) < 0.55 or not land.fits(p, 0.8) or not open_grass(p):
			continue
		if spots.is_empty() or p.distance_to(spots[-1]) > 4.0 and p.distance_to(spots[-1]) < 11.0:
			spots.append(p)
		if spots.size() == 3:
			break
	if spots.size() < 2:
		return false
	owl_course.clear()
	for i in spots.size() - 1:
		owl_course.append(Vector3(spots[i].x, maxf(0.0, world.terrain.height_at(spots[i].x, spots[i].y)) + dice.randf_range(1.5, 2.3), spots[i].y))
	var mark: Vector2 = spots[-1]
	owl_target = Vector3(mark.x, world.terrain.height_at(mark.x, mark.y) + 0.13, mark.y)
	# The last pass comes in over the mark, a little above it.
	owl_course.append(owl_target + Vector3(0.0, 1.35, 0.0))
	return true


func get_bat_target(i: int, state: Dictionary, t: float) -> void:
	var bat := bats[i]
	var source: Node
	var id := -1
	var best := 13.0*13.0
	for pond in ponds:
		if not is_instance_valid(pond) or not pond.flies.has_method("prey_at"):
			continue
		var index: int = pond.flies.prey_at(bat.global_position,12.0)
		if index < 0:
			continue
		var claimed := false
		for other in range(bat_minds.size()):
			if other!=i and bat_minds[other].source==pond.flies and bat_minds[other].id==index:
				claimed = true
		if claimed:
			continue
		var prey: Vector3 = pond.flies.prey_position(index)
		var gap := bat.global_position.distance_squared_to(prey)
		if gap < best:
			best = gap
			source = pond.flies
			id = index
	if world.lanterns.visible:
		for j in world.lanterns.approach.size():
			if world.lanterns.caught.has(j) or world.time-float(world.lanterns.startled.get(j,-10.0))<2.0:
				continue
			var claimed := false
			for other in range(bat_minds.size()):
				if other != i and bat_minds[other].source == world.lanterns and bat_minds[other].id == j:
					claimed = true
			var gap: float = bat.global_position.distance_squared_to(world.lanterns.approach[j])
			if not claimed and gap<best:
				best = gap
				source = world.lanterns
				id = j
	state.source = source
	state.id = id
	state.next = t+0.24
	if id < 0:
		var forward: Vector3 = state.velocity.normalized()
		var toward_water := Vector3(0.0,3.6,0.0)-bat.position
		if toward_water.length()>10.0:
			forward = toward_water.normalized()
		var wander := forward.rotated(Vector3.UP,sin(t*0.79+i*2.1)*0.89)
		state.aim = bat.position + wander*4.5 + Vector3.UP*(3.55+0.37*i-bat.position.y)


func hunt_insects(i: int, t: float, dt: float) -> void:
	var bat := bats[i]
	var state: Dictionary = bat_minds[i]
	# They hang in the crown by day, behind the leaves, and leave one by one.
	var hook := roost + Vector3(-0.2+0.2*i,0.0,0.0)
	var rest := seeking_roost or asleep("Bat",i)
	if state.place.is_empty():
		state.place = "crown" if rest else "out"
	if dt<=0.0:
		bat.visible = not rest
	elif state.place=="crown":
		if not rest:
			state.place = "out"
			bat.position = hook
			state.velocity = Vector3(-1.4,0.9,2.2+0.4*i)
			state.id = -1
			state.source = null
			state.next = t+0.9
			state.aim = hook+Vector3(-3.4+0.8*i,0.5,3.2)
	elif rest and bat.position.distance_squared_to(hook)<0.07:
		state.place = "crown"
	if dt>0.0:
		bat.visible = state.place=="out"
	if not bat.visible:
		return
	if dt > 0.0:
		if rest:
			state.id = -1
			state.source = null
			state.aim = hook
		elif t>=state.next and state.id<0:
			get_bat_target(i,state,t)
		var prey := Vector3.INF
		if state.id >= 0 and is_instance_valid(state.source):
			if state.source == world.lanterns and world.lanterns.visible and not world.lanterns.caught.has(state.id):
				prey = world.lanterns.approach[state.id]
			elif state.source.has_method("prey_position"):
				prey = state.source.prey_position(state.id)
		if state.id>=0 and not prey.is_finite():
			get_bat_target(i,state,t)
		if prey.is_finite():
			state.aim = prey + Vector3.UP*0.22
			var gap := bat.global_position.distance_to(prey)
			if gap<0.43:
				if state.source == world.lanterns:
					world.lanterns.scatter(state.id,world.time,gap<0.32)
					if world.lanterns.caught.get(state.id,-1.0)==world.time:
						bat_captures += 1
				elif state.source.take_prey(state.id,bat.global_position,0.43):
					bat_captures += 1
				state.id = -1
				state.source = null
				state.next = t+0.57
				state.aim = bat.position + Vector3(state.velocity.x,0.0,state.velocity.z).normalized()*2.5 + Vector3.UP*1.65
		var aim: Vector3 = state.aim
		if owl and owl_prey_node==bat and owl_state in ["approach","dive"] and bat.position.distance_to(owl.position)<5.8:
			var away := (bat.position-owl.position).normalized()
			aim = bat.position + away.rotated(Vector3.UP,0.57+0.41*i)*4.2
		var velocity: Vector3 = state.velocity
		var pace := minf(4.65,maxf(1.12,bat.position.distance_to(hook)*2.1)) if rest else 5.1
		velocity = velocity.move_toward((aim-bat.position).normalized()*pace,dt*9.5)
		# Climb ahead of rising ground, so a cliff never shoves the bat upward.
		var ahead := bat.position+velocity*0.35
		var clearance: float = maxf(0.0,maxf(world.terrain.height_at(ahead.x,ahead.z),world.terrain.height_at(bat.position.x,bat.position.z)))+0.55
		velocity.y = maxf(velocity.y,minf((clearance-bat.position.y)*5.0,6.0))
		bat.position += velocity*dt
		bat.position.y = maxf(bat.position.y,0.31)
		state.velocity = velocity
		var yaw := atan2(velocity.x,velocity.z)
		var pitch := -atan2(velocity.y,Vector2(velocity.x,velocity.z).length())
		var bank := clampf(-2.8*angle_difference(float(state.yaw),yaw),-0.66,0.66)
		bat.rotation = Vector3(pitch,yaw,lerpf(bat.rotation.z,bank,1.0-exp(-dt*10.0)))
		state.yaw = lerp_angle(float(state.yaw),yaw,dt*9.0)
		state.effort = move_toward(float(state.effort),1.0 if prey.is_finite() else 0.0,dt*3.0)
	var stroke: float = t*TAU*BEATS[i]+0.56*sin(t*3.8+i)
	var plumage: ShaderMaterial = bat.get_meta("plumage")
	plumage.set_shader_parameter("stroke",stroke)
	plumage.set_shader_parameter("firelight",float(state.effort)*(1.0-smoothstep(0.21,1.57,bat.position.distance_to(state.aim))))
	plumage.set_shader_parameter("spread",1.0-0.66*smoothstep(0.11,0.60,bat.rotation.x))
