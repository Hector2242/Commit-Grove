extends Node3D
## A pair of mallards, a swimmer and an acorn collector. The source
## scenes are optional and each rigid animal is combined into one draw.
const ROOT := "res://art/night_local/"
const PAINT := preload("res://world/ecology/shore.gdshader")
const Squirrel := preload("res://world/ecology/squirrel.gd")
const Lake := preload("res://world/ecology/lake_swim.gd")
const DUCK_WATER := Rect2(-8.4, -7.45, 10.7, 5.73)
const TURTLE_WATER := Rect2(-5.0, -3.7, 10.3, 5.9)

class Paddler:
	var point: Vector2
	var goal: Vector2
	var velocity := Vector2.ZERO
	var heading := 0.0
	var depth := 0.19
	var oxygen := 0.7
	var air := false
	var hunger := 0.24
	var preen_need := 0.21
	var preen := 0.0
	var mode := "forage"
	var threat := Vector2.INF

	func _init(start: Vector2) -> void:
		point = start
		goal = start

var ducks: Array[MeshInstance3D] = []
var mallards: Array[Paddler] = []
var turtle_mind: Paddler
var rng := RandomNumberGenerator.new()
var session_seed := 0
var last_time := -1.0
var disturbance := Vector2.INF
var turtle: Node3D
var squirrel: MeshInstance3D
var flippers: AnimationPlayer
var swim_length := 1.0
var swim_time := 0.0
var climber: Squirrel
var near_water := []
var terrain: Node
var day := 0
var shelter := 0.0
var frightened := 0.0
var built := {}


func present(land: Node, days: int, session: int) -> void:
	day = days
	terrain = land
	if not built.has("turtle") or session_seed != session:
		session_seed = session
		rng.seed = session_seed
	if day >= 90 and not built.has("squirrel"):
		var small := open_model("squirrel")
		if small:
			squirrel = combine(small,1)
			squirrel.scale = Vector3.ONE * 0.163
			climber = Squirrel.new(squirrel,terrain,session)
			small.free()
	if day >= 110 and not built.has("turtle"):
		turtle = open_model("turtle")
		if turtle:
			add_child(turtle)
			turtle.scale = Vector3.ONE*0.86
			flippers = turtle.find_children("*","AnimationPlayer",true,false)[0]
			flippers.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			for clip in flippers.get_animation_list():
				if clip.ends_with("_swim"):
					flippers.play(clip)
					swim_length = flippers.current_animation_length
					break
			var mesh: MeshInstance3D = turtle.find_children("*","MeshInstance3D",true,false)[0]
			mesh.material_override = paint(3)
			mesh.extra_cull_margin = 1.0
	if day >= 130 and not built.has("ducks"):
		var source := open_model("ducks")
		if source:
			var male := combine(source,0)
			ducks.append(male)
			var female := MeshInstance3D.new()
			female.mesh = male.mesh
			female.material_override = paint(2)
			add_child(female)
			ducks.append(female)
			source.free()


func open_model(kind: String) -> Node3D:
	built[kind] = true
	var path := ROOT+kind+".glb"
	if not ResourceLoader.exists(path):
		return null
	return load(path).instantiate()


func paint(kind: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = PAINT
	mat.set_shader_parameter("animal",kind)
	return mat


func combine(source: Node3D, kind: int) -> MeshInstance3D:
	var joined := SurfaceTool.new()
	joined.begin(Mesh.PRIMITIVE_TRIANGLES)
	var local := Transform3D.IDENTITY
	if kind == 1:
		local.basis = Basis(Vector3.UP,0.712)
		local.origin = local.basis * -Vector3(23.196,1.68,-30.119)
	for part in source.find_children("*","MeshInstance3D",true,false):
		if kind == 0 and part.get_parent().name != &"Duck_0":
			continue
		var transform_to_root := Transform3D.IDENTITY
		var parent: Node3D = part
		while parent:
			transform_to_root = parent.transform * transform_to_root
			parent = parent.get_parent()
		var coords := local*transform_to_root
		var data: Array = part.mesh.surface_get_arrays(0)
		var color: Color = part.mesh.surface_get_material(0).albedo_color
		for index in data[Mesh.ARRAY_INDEX]:
			joined.set_color(color)
			joined.set_normal((coords.basis*data[Mesh.ARRAY_NORMAL][index]).normalized())
			joined.add_vertex(coords*data[Mesh.ARRAY_VERTEX][index])
	joined.index()
	var animal := MeshInstance3D.new()
	animal.mesh = joined.commit()
	animal.material_override = paint(kind)
	animal.extra_cull_margin = 0.42
	add_child(animal)
	return animal


func sample(t: float, dt: float, light: float, rain: float, strike: float, owl: Node3D) -> void:
	near_water.clear()
	if t < last_time:
		rng.seed = session_seed
		mallards.clear()
		turtle_mind = null
		swim_time = 0.0
		frightened = 0.0
	last_time = t
	var step := minf(dt, 0.18)
	var cover := maxf(rain, 1.0 - smoothstep(0.21, 0.77, light))
	shelter = move_toward(shelter, cover, step * 0.42)
	frightened = maxf(strike, frightened - step * 0.52)
	if strike > 0.06:
		var bear = get_parent().visitors.bear
		if bear and bear.visible:
			var splash: Vector3 = bear.school.pass_by.target
			disturbance = Vector2(splash.x, splash.z)
	if turtle:
		turtle.visible = day >= 110 and light > 0.13
		if turtle.visible:
			swim_turtle(t, step, owl)
	if not ducks.is_empty():
		if mallards.is_empty():
			mallards.append(Paddler.new(Vector2(-4.45, -4.76)))
			mallards.append(Paddler.new(Vector2(-5.87, -5.14)))
		for i in ducks.size():
			swim_duck(i, t, step, light, owl)
	if squirrel:
		climb_oak(t, step, light, owl)


func threat(point: Vector2, owl: Node3D) -> Vector2:
	var p := Vector3(point.x, 0.10, point.y)
	if owl and owl.visible and p.distance_to(owl.global_position) < 3.5:
		return Vector2(owl.global_position.x, owl.global_position.z)
	if frightened > 0.08 and point.distance_to(disturbance) < 4.0:
		return disturbance
	return Vector2.INF


func paddle(mind: Paddler, desired: Vector2, dt: float, speed: float, depth: float) -> void:
	var heading := Lake.heading(terrain, mind.point, desired.normalized(), depth, 0.62)
	mind.velocity = mind.velocity.move_toward(heading * speed, dt * 1.65)
	var next := mind.point + mind.velocity * dt
	if Lake.water(terrain, next, depth):
		mind.point = next
	else:
		mind.velocity *= 0.49
	if mind.velocity.length_squared() > 0.016:
		mind.heading = lerp_angle(mind.heading, atan2(mind.velocity.x, mind.velocity.y), 1.0 - exp(-dt * 3.7))


func swim_turtle(t: float, dt: float, owl: Node3D) -> void:
	if turtle_mind == null:
		turtle_mind = Paddler.new(Vector2(-1.58, -0.65))
	var mind := turtle_mind
	var danger := threat(mind.point, owl)
	var alarm := danger != Vector2.INF
	var submerged := mind.depth > 0.17
	mind.oxygen = clampf(mind.oxygen + dt * (-0.12 if submerged else 0.41), 0.0, 1.0)
	mind.air = mind.oxygen < (0.17 if not mind.air else 0.89)
	var hiding := alarm or shelter > 0.62
	if mind.point.distance_to(mind.goal) < 0.36 or (mind.air and mind.mode != "surface") or (not mind.air and mind.mode == "surface"):
		mind.mode = "surface" if mind.air else "forage"
		mind.goal = Lake.forage(terrain, mind.point, 2.9, 0.49 if not mind.air else 0.24, rng, TURTLE_WATER)
	var desired := (mind.goal - mind.point).limit_length(1.2)
	if alarm:
		desired += (mind.point - danger).normalized() * 2.2
	var depth := 0.066 if mind.air else (0.56 if hiding else 0.23)
	mind.depth = move_toward(mind.depth, depth, dt * (0.4 if hiding else 0.21))
	paddle(mind, desired, dt, 0.94 if alarm else (0.27 if mind.air else 0.54), maxf(0.26, mind.depth + 0.12))
	var wet := 0.033 * sin(swim_time * 3.4)
	turtle.position = Vector3(mind.point.x, -mind.depth + wet, mind.point.y)
	turtle.rotation = Vector3(clampf((depth - mind.depth) * 0.6, -0.15, 0.18), mind.heading, 0.085 * sin(swim_time * 3.4))
	swim_time += dt * (0.58 + 0.85 * mind.velocity.length())
	flippers.seek(fposmod(swim_time, swim_length), true)
	if mind.depth < 0.23:
		near_water.append(turtle.position)


func swim_duck(i: int, t: float, dt: float, light: float, owl: Node3D) -> void:
	var duck := ducks[i]
	duck.visible = day >= 130 and light > 0.22
	if not duck.visible:
		return
	var mind := mallards[i]
	var mate := mallards[1 - i]
	var danger := threat(mind.point, owl)
	var alarm := danger != Vector2.INF
	var separation := mate.point - mind.point
	var gap := separation.length()
	var sheltering := shelter > 0.52 or alarm
	mind.hunger = minf(1.0, mind.hunger + dt * 0.085)
	mind.preen_need = minf(1.0, mind.preen_need + dt * (0.038 + 0.12 * shelter))
	if sheltering:
		if mind.mode != "shelter" or (alarm and (mind.threat == Vector2.INF or danger.distance_squared_to(mind.threat) > 1.0)):
			mind.goal = find_cover(mind.point, danger, mate.point)
			mind.threat = danger
		mind.mode = "shelter"
	elif mind.mode == "shelter" or (mind.mode == "preen" and mind.preen_need < 0.16):
		mind.mode = "forage"
		mind.goal = Lake.forage(terrain, mind.point, 3.8, 0.22, rng, DUCK_WATER)
	elif mind.point.distance_to(mind.goal) < 0.38 and mind.mode != "preen":
		if mind.preen_need > mind.hunger and mind.preen_need > 0.39 and gap < 3.0:
			mind.mode = "preen"
		else:
			mind.hunger = maxf(0.0, mind.hunger - 0.52)
			mind.goal = Lake.forage(terrain, mind.point, 3.8, 0.22, rng, DUCK_WATER)
	if mind.mode == "preen":
		mind.preen_need = maxf(0.0, mind.preen_need - dt * 0.37)
	var preen := 1.0 if mind.mode == "preen" else 0.0
	mind.preen = move_toward(mind.preen, preen, dt * 2.3)
	var desired := (mind.goal - mind.point).limit_length(1.0) * (1.0 - mind.preen)
	desired += separation.normalized() * (smoothstep(2.15, 3.15, gap) - 1.4 * (1.0 - smoothstep(0.74, 1.36, gap)))
	if alarm:
		desired += (mind.point - danger).normalized() * 1.55
	var speed := (0.79 + 0.5 * float(alarm)) * clampf(desired.length(), 0.0, 1.0)
	paddle(mind, desired, dt, speed, 0.19)
	var bob := 0.017 * sin(t * 5.1 + i) - mind.preen * 0.043
	duck.position = Vector3(mind.point.x, 0.105 + bob, mind.point.y)
	duck.rotation = Vector3(0.036 * sin(t * 4.9 + i) + 0.16 * mind.preen, mind.heading, 0.037 * sin(t * 3.8 + i) + 0.12 * float(alarm) * sin(t * 9.7))
	duck.scale = Vector3.ONE * (1.91 - 0.18 * i)
	var glance := 0.098 * sin(t * 2.55 + i)
	if gap < 5.2:
		glance += clampf(angle_difference(mind.heading, atan2(separation.x, separation.y)), -0.46, 0.46) * smoothstep(0.0, 0.58, sin(t * 1.34))
	duck.material_override.set_shader_parameter("turn", glance - 1.7 * mind.preen)
	duck.material_override.set_shader_parameter("dip", 0.18 * float(alarm) + mind.preen * (0.75 + 0.10 * sin(t * 15.0)))
	near_water.append(duck.position)


func find_cover(point: Vector2, danger: Vector2, mate: Vector2) -> Vector2:
	var goal := point
	var best := -INF
	for i in 6:
		var candidate := Lake.forage(terrain, point, 3.6, 0.24, rng, DUCK_WATER)
		if candidate == point:
			continue
		var depth: float = -terrain.height_at(candidate.x, candidate.y)
		var score := maxf(0.0, 2.0 - depth) - 0.16 * point.distance_to(candidate)
		score -= 0.18 * candidate.distance_to(mate)
		if danger != Vector2.INF:
			score += 0.95 * candidate.distance_to(danger)
			score += 1.1 * point.direction_to(candidate).dot(danger.direction_to(point))
		if score > best:
			best = score
			goal = candidate
	return goal


func climb_oak(t: float, dt: float, light: float, owl: Node3D) -> void:
	if day<90:
		squirrel.hide()
		return
	var alarm := owl and owl.visible and squirrel.global_position.distance_to(owl.global_position)<4.5
	var residents = get_parent().visitors
	if residents.night and residents.night.wolf and residents.night.wolf.visible:
		alarm = alarm or squirrel.global_position.distance_to(residents.night.wolf.global_position)<4.6
	climber.sample(t,dt,light,shelter,alarm)
