extends Node3D
## Extra residents come from a local pack. Each species can be installed
## independently. No external assets are needed to open the project.
const Patrol := preload("res://world/wildlife/night_trail.gd")
const Forms := preload("res://world/nest/forms.gd")
const Paint := preload("res://world/wildlife/night.gdshader")
const Ground := preload("res://world/wildlife/ground_sense.gd")
const PACK := "res://art/night_local/"
const SPECIES := ["wolf", "raccoon", "owl", "bat"]
const OWL := 220
const SHORE := 240
const WOLF := 280
const BEATS := [5.4, 6.08, 5.76]
var world: Node3D
var wolf: Patrol
var raccoon: Patrol
var owl: Node3D
var bats: Array[Node3D] = []
var branch: Node3D
var perch: Vector3
var hollow: Vector3
var days := 0
var seed_phase := 0.0
var materials := {}
var wolf_strength := 0.0
var last_daylight := -1.0
var loaded := {}
var hunting := false
var ground: Ground
var ponds: Array = []
var previous := -1.0
var opening := 0.0
var owl_prey_node: Node3D
var owl_target := Vector3.INF
var owl_velocity := Vector3.ZERO
var owl_state := "perched"
var owl_energy := 1.0
var owl_focus := 0.0
var owl_scan_left := 0.0
var wolf_prey_node: Node3D
var wolf_scent := Vector2.INF
var wolf_confidence := 0.0
var wolf_effort := 0.0
var wolf_retiring := false
var next_scan := 0.0
var wolf_emergence := 0.0
var last_wolf_emergence := -1.0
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
				"source":null,"id":-1,"next":0.0,"effort":0.0,"yaw":0.0})
	if day >= SHORE and not loaded.has("raccoon"):
		raccoon = make_animal("raccoon", Patrol.new()) as Patrol
		if raccoon:
			raccoon.setup(world.terrain, raccoon.get_child(0), false, session)
	if day >= WOLF and not loaded.has("wolf"):
		wolf = make_animal("wolf", Patrol.new()) as Patrol
		if wolf:
			wolf.setup(world.terrain, wolf.get_child(0), true, session)
	if owl:
		# A returning winter visitor on the first night of each later season.
		var snowy := days>=400 and (days-400)%30==0
		for mat in materials[owl]:
			mat.set_shader_parameter("snowy",snowy)
	if branch:
		branch.visible = days >= OWL
	visible = days >= OWL and not materials.is_empty()
	last_daylight = -1.0
	last_wolf_emergence = -1.0
	hunting = false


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
		if original and original.albedo_texture and kind != "bat":
			mat.set_shader_parameter("paint", original.albedo_texture)
			mat.set_shader_parameter("mapped", true)
		if kind == "bat":
			surface.custom_aabb = AABB(Vector3(-5,-5,-3), Vector3(10,10,6))
		elif kind == "owl":
			surface.custom_aabb = AABB(Vector3(-62,-30,-55), Vector3(124,105,110))
		else:
			surface.extra_cull_margin = 1.75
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
	hollow = origin + Vector3(-0.075,1.68,0.39)
	bough.oval(hollow,Vector3(0.31,0.41,0.141),Color("603c28"))
	bough.oval(hollow+Vector3(0,0,0.073),Vector3(0.194,0.284,0.114),Color("201513"))
	for k in 31:
		var angle := k*2.4
		var a := perch+Vector3(0.37*cos(angle),0.02+(k%5)*0.031,0.24*sin(angle))
		var b := a+Vector3(-0.31*sin(angle),0.043*sin(angle*2.),0.28*cos(angle))
		bough.rod(a,b,0.039,0.023,Color("9b663b") if k%3 else Color("70462e"))
	branch = bough.finish(self, "Lookout")
	perch.y += 0.135


func sample(t: float) -> void:
	if not visible:
		return
	var daylight: float = world.lighting.phase.x
	var strength := 1.0-smoothstep(0.82,0.99,daylight)
	var dt := clampf(t-previous,0.0,0.20) if previous >= 0.0 and not world.paused and not world.weather.quiet else 0.0
	previous = t
	var rain: float = world.weather.rain
	var storm: float = world.weather.storm
	var was_seeking_roost := seeking_roost
	seeking_roost = rain>0.61 or storm>0.29
	if daylight != last_daylight or was_seeking_roost != seeking_roost:
		wolf_strength = 1.0-smoothstep(0.33,0.60,daylight)
		if owl:
			emerge(owl,smoothstep(0.0,0.10,strength))
		for bat in bats:
			emerge(bat,strength if days>=SHORE else 0.0)
		if raccoon:
			emerge(raccoon,(1.0-smoothstep(0.14,0.44,daylight)) if days>=SHORE else 0.0)
		last_daylight = daylight
	if owl and owl.visible:
		owl_flight(t,dt)
	if wolf:
		var den_gap := wolf.at.distance_to(wolf.home)
		if dt>0.0 and days>=WOLF:
			if wolf_retiring:
				wolf_effort = move_toward(wolf_effort,0.0,dt*(0.037 if den_gap>1.3 else 0.15))
				wolf_retiring = wolf_effort>0.23 or den_gap>3.6
			elif wolf_confidence>0.2:
				wolf_effort = minf(1.0,wolf_effort+dt*(0.049+0.044*wolf.speed))
				if wolf_effort>=1.0:
					wolf_retiring = true
					wolf_scent = Vector2.INF
					wolf_prey_node = null
					wolf_confidence = 0.0
					wolf.destination = Vector2.INF
			else:
				wolf_effort = move_toward(wolf_effort,0.0,dt*0.052)
			if not wolf_retiring and t>=next_scan:
				find_wolf_prey()
				next_scan = t+0.22
		wolf_confidence = move_toward(wolf_confidence,0.0,dt*0.14)
		var drawn_out := smoothstep(0.05,0.68,wolf_confidence)
		if wolf_retiring:
			drawn_out = smoothstep(1.25,3.5,den_gap)
		var amount := maxf(wolf_strength,drawn_out)*(1.0-smoothstep(0.48,0.87,world.weather.rain)) if days>=WOLF else 0.0
		wolf_emergence = move_toward(wolf_emergence,amount,dt*1.35) if dt>0.0 else amount
		hunting = wolf_emergence>0.02
		if last_wolf_emergence != wolf_emergence:
			emerge(wolf,wolf_emergence)
			last_wolf_emergence = wolf_emergence
		if hunting or (wolf_retiring and days>=WOLF):
			var live := false
			if wolf_prey_node and wolf_scent.is_finite():
				var prey := Vector2(wolf_prey_node.position.x,wolf_prey_node.position.z)
				live = prey.distance_squared_to(wolf_scent)<0.91
			wolf.pose(t,wolf_scent if wolf_confidence>0.0 else Vector2.INF,Vector2.INF,daylight,rain,dt>0.0,live,wolf_retiring)
	if raccoon and raccoon.visible:
		var threat := Vector2.INF
		if owl and diving and owl.position.distance_to(raccoon.position)<4.5:
			threat = Vector2(owl.position.x,owl.position.z)
		if hunting and wolf.position.distance_to(raccoon.position)<6.2:
			threat = wolf.at
		raccoon.pose(t,Vector2.INF,threat,daylight,world.weather.rain,dt>0.0)
	if strength>0.0 and days>=SHORE:
		for i in bats.size():
			hunt_insects(i,t,dt)


func find_wolf_prey() -> void:
	var visitors = world.weather.visitors
	if not visitors:
		return
	var best := INF
	var local_target: Node3D
	for animal: Node3D in [visitors.doe,visitors.buck]:
		if not animal or not animal.is_visible_in_tree():
			continue
		var distance := wolf.position.distance_to(animal.position)
		if distance >= minf(best,15.5):
			continue
		var toward := wolf.at.direction_to(Vector2(animal.position.x,animal.position.z))
		var facing := Vector2(sin(wolf.yaw),cos(wolf.yaw))
		var seen := facing.dot(toward)>-0.25 and ground.sight(wolf.position+Vector3.UP*0.93,animal.position+Vector3.UP*0.93)
		var heard := distance<6.2
		# Odor carries around the rocks and down the exposed shore. Sight
		# remains necessary at greater distances across the open lake.
		var smelled: bool = distance<10.8 and (distance<8.2 or world.weather.wind<0.52)
		if seen or heard or smelled:
			best = distance
			local_target = animal
	if not local_target and raccoon and raccoon.is_visible_in_tree() and wolf.mind.hunger>0.71:
		var distance := wolf.position.distance_to(raccoon.position)
		if distance<7.7 and ground.sight(wolf.position+Vector3.UP*0.92,raccoon.position+Vector3.UP*0.37):
			local_target = raccoon
	var changed := local_target != wolf_prey_node
	wolf_prey_node = local_target
	if local_target:
		var prey := Vector2(local_target.position.x,local_target.position.z)
		# Follow the last confirmed track across the ground. A newer
		# sighting takes over after the nose reaches that section.
		if not wolf_scent.is_finite() or wolf_confidence<=0.0 or wolf.at.distance_to(wolf_scent)<0.74 or changed:
			wolf_scent = prey
		wolf_confidence = 1.0

func emerge(actor: Node3D, amount: float) -> void:
	actor.visible = amount > 0.0
	for mat in materials[actor]:
		mat.set_shader_parameter("emergence", amount)
	if actor is Patrol:
		actor.ground_shadow.mesh.material.set_shader_parameter("emergence", amount)


func owl_flight(t: float, dt: float) -> void:
	if owl.position == Vector3.ZERO:
		owl.position = hollow + Vector3(0.0,-0.28,0.18)
	if dt > 0.0:
		if seeking_roost and owl_state!="perched":
			owl_state = "return"
			owl_prey_node = null
		opening = move_toward(opening,0.0 if seeking_roost and owl_state=="perched" else 1.0,dt*0.79)
		if owl_state == "perched":
			owl_energy = move_toward(owl_energy,1.0,dt*0.31)
			owl_scan_left -= dt
			if owl_scan_left<=0.0:
				owl_scan_left = 0.21
				var seen: Node3D = find_owl_prey() if not seeking_roost else null
				if seen != owl_prey_node:
					owl_focus = 0.0
				owl_prey_node = seen
			owl_focus = move_toward(owl_focus,1.0 if owl_prey_node else 0.0,dt*0.69)
			if owl_prey_node and opening>=1.0 and owl_energy>=0.92 and owl_focus>=1.0:
				owl_state = "approach"
				owl_target = owl_prey_node.global_position + Vector3.UP*1.24
				owl_velocity = (owl_target-owl.position).normalized()*2.25 + Vector3.UP*1.6
		else:
			fly_owl(dt)
	var airborne := owl_state != "perched"
	diving = owl_state == "dive"
	var exit_arc := sin(PI*opening)*(1.0 if not airborne else 0.0)
	var yaw := owl.rotation.y
	var pitch := owl.rotation.x
	var bank := owl.rotation.z
	var flare := 0.0
	if not airborne:
		owl.position = (hollow+Vector3(0.0,-0.28,0.18)).lerp(perch,smoothstep(0.0,1.0,opening))+Vector3(0.0,0.48,0.86)*exit_arc
		yaw = lerp_angle(yaw,-0.79,dt*4.5)
		pitch = 0.0
		bank = 0.21*exit_arc
	else:
		var bearing := atan2(owl_velocity.x,owl_velocity.z)
		bank = clampf(-angle_difference(yaw,bearing)*1.9,-0.72,0.72)
		yaw = lerp_angle(yaw,bearing,1.0-exp(-dt*8.0))
		pitch = -atan2(owl_velocity.y,Vector2(owl_velocity.x,owl_velocity.z).length())*0.72
		flare = 1.0-smoothstep(0.0,2.1,owl.position.distance_to(perch)) if owl_state=="return" else 0.0
	owl.rotation = Vector3(pitch-0.32*flare,yaw,bank)
	var gaze := 0.15*sin(t*1.6)
	var head_pitch := 0.0
	if owl_prey_node and not airborne:
		var vector := owl_prey_node.global_position-owl.global_position
		gaze = clampf(angle_difference(yaw,atan2(vector.x,vector.z)),-1.48,1.48)
		head_pitch = clampf(atan2(-vector.y,Vector2(vector.x,vector.z).length())-0.11,-0.33,0.54)
	var plumage: ShaderMaterial = owl.get_meta("plumage")
	plumage.set_shader_parameter("spread",1.0 if airborne else 0.86*exit_arc)
	plumage.set_shader_parameter("stroke",sin(t*18.2)*(0.22 if diving else 0.88)+0.45*flare)
	plumage.set_shader_parameter("head_turn",gaze*opening)
	plumage.set_shader_parameter("head_pitch",head_pitch*opening)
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
		var distance := perch.distance_to(prey.global_position)
		if distance < best and ground.sight(perch,prey.global_position+Vector3.UP*0.38):
			best = distance
			target = prey
	if target:
		return target
	for bat in bats:
		if not bat.is_visible_in_tree():
			continue
		var distance := perch.distance_to(bat.global_position)
		if distance<minf(best,13.0) and ground.sight(perch,bat.global_position):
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
		owl_state = "return"
	if owl_state == "return":
		aim = perch
		pace = clampf(owl.position.distance_to(perch)*1.85,1.0,4.35)
		if owl.position.distance_to(perch)<0.22:
			owl_state = "perched"
			owl_velocity = Vector3.ZERO
			return
	var floor_height: float = world.terrain.height_at(owl.position.x,owl.position.z)
	aim.y = maxf(aim.y,floor_height+0.54)
	var desired := (aim-owl.position).normalized()*pace
	owl_velocity = owl_velocity.move_toward(desired,dt*10.4)
	owl.position += owl_velocity*dt
	owl.position.y = maxf(owl.position.y,world.terrain.height_at(owl.position.x,owl.position.z)+0.48)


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
	var roost := hollow + Vector3(-0.23+0.21*i,-0.55,0.25)
	if seeking_roost and bat.position.distance_squared_to(roost)<0.16:
		state.velocity = Vector3.ZERO
		emerge(bat,0.0)
		return
	if dt > 0.0:
		if seeking_roost:
			state.id = -1
			state.source = null
			state.aim = roost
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
		var pace := minf(4.65,maxf(1.12,bat.position.distance_to(roost)*2.1)) if seeking_roost else 5.1
		velocity = velocity.move_toward((aim-bat.position).normalized()*pace,dt*9.5)
		bat.position += velocity*dt
		bat.position.y = maxf(bat.position.y,maxf(0.0,world.terrain.height_at(bat.position.x,bat.position.z))+0.31)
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
