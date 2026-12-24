extends Node3D
## A pair of mallards, a swimmer and an acorn collector. The source scenes of the last two are
## optional and each rigid animal is combined into one draw.
const ROOT := "res://art/night_local/"
const PAINT := preload("res://world/ecology/shore.gdshader")
const Squirrel := preload("res://world/ecology/squirrel.gd")
const Forms := preload("res://world/nest/forms.gd")
const PlantKit := preload("res://world/plants/plant_kit.gd")
const Fur := preload("res://world/wildlife/fur.gd")
const Lake := preload("res://world/ecology/lake_swim.gd")
const Bedtime := preload("res://world/wildlife/bedtime.gd")
const Brood := preload("res://world/ecology/brood.gd")
const Mallard := preload("res://world/ecology/mallard.gd")
const DUCK_WATER := Rect2(-11.0, -8.2, 17.5, 12.6)
const DUCKLINGS := 320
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
	## 0 awake, 1 asleep with the bill tucked under a wing.
	var nap := 0.0
	## Tail up and head down among the weeds, and how long it can stay there.
	var tip := 0.0
	var breath := 0.0
	var shake := 0.0
	var held := 0.0
	## How hard the wings work: a stretch on the water, or a dash across it.
	var beat := 0.0
	var stretch := 0.0
	var next_stretch := 0.0
	var dash := 0.0
	var patter := 0

	func _init(start: Vector2) -> void:
		point = start
		goal = start

var ducks: Array[Mallard] = []
var brood: Brood
var mallards: Array[Paddler] = []
var turtle_mind: Paddler
var rng := RandomNumberGenerator.new()
var session_seed := 0
var last_time := -1.0
var disturbance := Vector2.INF
var turtle: Node3D
var squirrel: MeshInstance3D
var hollow: MeshInstance3D
var home_tree := ""
var flippers: AnimationPlayer
var swim_length := 1.0
var swim_time := 0.0
var climber: Squirrel
var near_water := []
## Where a running duck has just slapped the water with a foot.
var kicks: Array[Vector3] = []
var terrain: Node
var day := 0
var shelter := 0.0
var frightened := 0.0
var built := {}
var hours: Array[Bedtime] = []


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
			# Short fur on the body, long hair on the brush. Feet, face and eyes stay bare.
			var coat := Fur.coat(squirrel.mesh,34.0,0.34,0.062,Vector3(0.0,-0.35,-1.0),7,
				func(p: Vector3, paint: Color) -> bool: return p.y<0.30 or paint.r<0.05 or p.z>0.95 and p.y>0.9 or (p.z<-0.35 and p.y>0.8),true)
			var brush := Fur.coat(squirrel.mesh,85.0,0.62,0.070,Vector3(0.0,0.65,-0.75),8,
				func(p: Vector3, _paint: Color) -> bool: return not (p.z<-0.30 and p.y>0.55),true)
			squirrel.mesh = Fur.join(coat,brush,squirrel.mesh)
			squirrel.scale = Vector3.ONE * 0.163
			climber = Squirrel.new(squirrel,terrain,session)
			small.free()
	if day >= 110 and not built.has("turtle"):
		turtle = open_model("turtle")
		if turtle:
			add_child(turtle)
			turtle.scale = Vector3.ONE*0.64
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
		built["ducks"] = true
		for i in 2:
			var duck := Mallard.new()
			duck.name = ["Drake","Hen"][i]
			add_child(duck)
			duck.build(i==0,session_seed+31*i)
			ducks.append(duck)


## Its knothole on the side facing the pond, with the bark grown thick around the opening. The
## main tree can be an oak, a cherry or a pine, so the hole moves to wherever that trunk is.
func carve(species: String) -> void:
	home_tree = species
	climber.feel_bark(PlantKit.mesh(species.to_lower()+"_wood"))
	if hollow:
		hollow.queue_free()
	var knot := Forms.new()
	knot.oval(Vector3(0,0,0.028),Vector3(0.205,0.292,0.118),Color("1a100f"),12)
	var lip := []
	for k in 14:
		var angle := TAU*k/14.
		lip.append(Vector3(0.226*sin(angle),0.318*cos(angle),0.112+0.03*sin(k*2.3)))
	for k in 14:
		var thick := 0.062+0.016*sin(k*1.9)
		knot.rod(lip[k],lip[(k+1)%14],thick,thick,Color("6b442f").lerp(Color("8a5c3c"),0.5+0.5*cos(TAU*k/14.)),6)
	hollow = knot.finish(self,"Hollow",climber.hole)
	hollow.rotation.y = Squirrel.HOLE_ANGLE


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


func sample(t: float, dt: float, light: float, rain: float, strike: float, owl: Node3D, hour: float, still: bool) -> void:
	near_water.clear()
	if t < last_time:
		rng.seed = session_seed
		mallards.clear()
		turtle_mind = null
		swim_time = 0.0
		frightened = 0.0
	last_time = t
	var step := minf(dt, 0.18)
	var cover := maxf(rain, 1.0 - smoothstep(0.02, 0.30, light))
	shelter = move_toward(shelter, cover, step * 0.42)
	frightened = maxf(strike, frightened - step * 0.52)
	if strike > 0.06:
		var bear = get_parent().visitors.bear
		if bear and bear.visible:
			var splash: Vector3 = bear.school.pass_by.target
			disturbance = Vector2(splash.x, splash.z)
	if turtle:
		turtle.visible = day >= 110
		if turtle.visible:
			swim_turtle(t, step, owl)
	if not ducks.is_empty():
		if mallards.is_empty():
			mallards.append(Paddler.new(Vector2(-4.45, -3.36)))
			mallards.append(Paddler.new(Vector2(-2.87, -2.14)))
			hours = [Bedtime.new("Duck",session_seed),Bedtime.new("Duck",session_seed+1)]
			for i in 2:
				mallards[i].nap = float(hours[i].asleep(hour))
		for i in ducks.size():
			var sleepy := hours[i].asleep(hour)
			if still:
				mallards[i].nap = float(sleepy)
			swim_duck(i, t, step, sleepy, owl)
		lead_brood(t, step)
	if squirrel:
		climb_oak(t, step, light, owl, hour, still)


## Away from whoever big stands at the bank, the stronger the closer it is.
func wary_of(point: Vector2) -> Vector2:
	var valley = get_parent().visitors.valley
	var push := Vector2.ZERO
	if valley:
		for mind in valley.minds:
			if mind.kind in ["Bear", "Wolf"] and valley.about(mind.life):
				var gap: Vector2 = point - mind.life.at
				push += gap.normalized() * (1.0 - smoothstep(2.6, 4.8, gap.length()))
	return push


func threat(point: Vector2, owl: Node3D) -> Vector2:
	var p := Vector3(point.x, 0.10, point.y)
	var residents = get_parent().visitors
	if residents.valley and residents.valley.raptor.is_finite() and p.distance_to(residents.valley.raptor) < 15.0:
		return Vector2(residents.valley.raptor.x, residents.valley.raptor.z)
	if owl and owl.visible and p.distance_to(owl.global_position) < 3.5:
		return Vector2(owl.global_position.x, owl.global_position.z)
	if frightened > 0.08 and point.distance_to(disturbance) < 4.0:
		return disturbance
	return Vector2.INF


func paddle(mind: Paddler, desired: Vector2, dt: float, speed: float, depth: float) -> void:
	var heading := Lake.heading(terrain, mind.point, desired.normalized(), depth, 0.62)
	# They steer like boats: the bow comes round first and the way they carry follows it.
	if heading != Vector2.ZERO and mind.velocity.length() > 0.12:
		var bow := mind.velocity.normalized()
		var most := dt * (1.25 + 3.4 * smoothstep(0.8, 1.6, speed))
		heading = bow.rotated(clampf(bow.angle_to(heading), -most * 9.0, most * 9.0))
		var turn := bow.angle_to(heading)
		mind.velocity = mind.velocity.rotated(clampf(turn, -most, most))
		speed *= 1.0 - 0.35 * smoothstep(0.4, 1.4, absf(turn))
	mind.velocity = mind.velocity.move_toward(mind.velocity.normalized() * speed if mind.velocity.length() > 0.12 else heading * speed, dt * lerpf(0.9, 4.2, smoothstep(0.9, 1.7, speed)))
	var next := mind.point + mind.velocity * dt
	# In winter they keep off the ice, and one that it caught out finds its way back to open water.
	var frozen: float = get_parent().world.weather.cover
	if frozen > 0.3 and mind != turtle_mind:
		depth = lerpf(depth, 1.05, frozen)
	if Lake.water(terrain, next, depth) or frozen > 0.3 and terrain.height_at(next.x, next.y) < terrain.height_at(mind.point.x, mind.point.y):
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
		near_water.append({who="turtle", at=turtle.position, push=0.26 * smoothstep(0.23, 0.08, mind.depth)})


## The ducklings come after their mother, wherever she leads them.
func lead_brood(t: float, dt: float) -> void:
	if day < DUCKLINGS:
		if brood:
			brood.hide()
		return
	if not brood:
		brood = Brood.new()
		brood.name = "Ducklings"
		add_child(brood)
		brood.setup(session_seed)
	brood.show()
	var mother := mallards[1]
	var huddle := 1.0 if mother.mode == "shelter" and mother.velocity.length() < 0.25 else 0.0
	brood.follow(mother.point, mother.heading, dt, t, maxf(huddle, mother.nap), mother.nap,
		func(p: Vector2) -> bool: return Lake.water(terrain, p, 0.05))
	for chick in brood.chicks:
		near_water.append({who=chick, at=chick.body.position, push=0.05 + 0.13 * minf(1.0, chick.velocity.length())})


func swim_duck(i: int, t: float, dt: float, sleepy: bool, owl: Node3D) -> void:
	var duck := ducks[i]
	duck.visible = day >= 130
	if not duck.visible:
		return
	var mind := mallards[i]
	var mate := mallards[1 - i]
	var danger := threat(mind.point, owl)
	var alarm := danger != Vector2.INF
	var separation := mate.point - mind.point
	var gap := separation.length()
	var sheltering := shelter > 0.52 or alarm or sleepy
	# Asleep in a quiet corner, close enough to touch. One eye opens now and then.
	var drowsy := sleepy and not alarm and mind.mode == "shelter" and (mind.nap > 0.0 or mind.point.distance_to(mind.goal) < 0.5)
	var peek := sin(t * 0.17 + i * 2.6) > 0.93
	mind.nap = move_toward(mind.nap, float(drowsy and not peek), dt * (0.44 if drowsy else 1.7))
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
	elif mind.point.distance_to(mind.goal) < 0.55 and mind.mode not in ["preen", "dabble"]:
		if mind.preen_need > mind.hunger and mind.preen_need > 0.39 and gap < 3.0:
			mind.mode = "preen"
		elif mind.hunger > 0.30 and rng.randf() < 0.62:
			mind.mode = "dabble"
			mind.breath = rng.randf_range(2.4, 5.0)
			mind.hunger = maxf(0.0, mind.hunger - 0.40)
		else:
			mind.hunger = maxf(0.0, mind.hunger - 0.12)
			mind.goal = Lake.forage(terrain, mind.point, 6.5, 0.22, rng, DUCK_WATER)
			if i == 0 and gap > 2.6:
				# The drake drifts wherever she takes the brood.
				mind.goal = Lake.forage(terrain, mate.point, 2.2, 0.22, rng, DUCK_WATER)
	# Held up by a pad or a mate: think of somewhere else.
	mind.held = mind.held + dt if mind.mode == "forage" and mind.velocity.length() < 0.09 else 0.0
	if mind.held > 1.3:
		mind.held = 0.0
		mind.goal = Lake.forage(terrain, mind.point, 6.0, 0.22, rng, DUCK_WATER)
	if mind.mode == "dabble":
		mind.breath -= dt
		if mind.breath <= 0.0:
			mind.mode = "forage"
			mind.shake = 1.0
			mind.goal = Lake.forage(terrain, mind.point, 5.0, 0.22, rng, DUCK_WATER)
	mind.tip = move_toward(mind.tip, float(mind.mode == "dabble"), dt * 1.9)
	mind.shake = maxf(0.0, mind.shake - dt * 1.3)
	if mind.mode == "preen":
		mind.preen_need = maxf(0.0, mind.preen_need - dt * 0.37)
	var preen := 1.0 if mind.mode == "preen" else 0.0
	mind.preen = move_toward(mind.preen, preen, dt * 2.3)
	# Startled, they run over the water with their wings going. Content, one rises up now and then
	# and beats them for the pleasure of it.
	mind.dash = move_toward(mind.dash, float(alarm and mind.nap < 0.5), dt * (3.0 if alarm else 0.9))
	if mind.next_stretch <= 0.0:
		mind.next_stretch = t + rng.randf_range(12.0, 60.0)
	if t > mind.next_stretch and not sheltering and mind.tip < 0.05 and mind.preen < 0.1:
		mind.stretch = 1.7
		mind.next_stretch = t + rng.randf_range(35.0, 110.0)
	mind.stretch = maxf(0.0, mind.stretch - dt)
	var risen := smoothstep(0.0, 0.35, mind.stretch) * smoothstep(1.7, 1.35, mind.stretch)
	mind.beat = maxf(mind.dash, risen)
	var desired := (mind.goal - mind.point).limit_length(1.0) * (1.0 - mind.preen) * (1.0 - 0.86 * mind.nap) * (1.0 - mind.tip) * (1.0 - risen)
	# Steer round the lily pads, most of all one with a frog on it.
	for pad in pads():
		var gap_to_pad: Vector2 = mind.point - Vector2(pad.x, pad.y)
		desired += gap_to_pad.normalized() * 1.5 * (1.0 - smoothstep(pad.z * 0.55, pad.z, gap_to_pad.length()))
	desired += separation.normalized() * (0.8 * smoothstep(4.5, 7.5, gap) - 1.4 * (1.0 - smoothstep(0.90, 1.60, gap)))
	if alarm:
		desired += (mind.point - danger).normalized() * 1.55
	var unease := wary_of(mind.point)
	if unease != Vector2.ZERO:
		# A bear at the water's edge gets its room long before it does anything.
		desired = desired * (1.0 - 0.8 * minf(1.0, unease.length())) + unease * 1.7 * (1.0 - mind.nap)
		if mind.mode == "dabble" or mind.point.distance_to(mind.goal) < 1.0:
			mind.mode = "forage"
			mind.goal = Lake.forage(terrain, mind.point + unease.normalized() * 3.0, 3.0, 0.22, rng, DUCK_WATER)
	var speed := (0.79 + 1.5 * mind.dash) * clampf(desired.length(), 0.0, 1.0)
	paddle(mind, desired, dt, speed, 0.19)
	var nap := smoothstep(0.0, 1.0, mind.nap)
	var bob := lerpf(0.015 * sin(t * 5.1 + i), 0.007 * sin(t * 1.7 + i), nap) - mind.preen * 0.020
	duck.position = Vector3(mind.point.x, bob + 0.10 * mind.dash + 0.05 * risen, mind.point.y)
	var rock := 1.0 - 0.7 * nap
	var tip := smoothstep(0.0, 1.0, mind.tip)
	duck.position.y -= 0.045 * tip
	duck.rotation = Vector3(0.036 * rock * sin(t * 4.9 + i) + 0.10 * mind.preen + (1.16 + 0.07 * sin(t * 4.1)) * tip - 0.62 * risen - 0.20 * mind.dash, mind.heading,
		0.037 * rock * sin(t * 3.8 + i) + 0.10 * mind.dash * sin(t * 9.7) + 0.22 * mind.shake * sin(t * 31.0))
	duck.scale = Vector3.ONE * (1.10 - 0.07 * i)
	var glance := 0.098 * sin(t * 2.55 + i)
	if gap < 5.2:
		glance += clampf(angle_difference(mind.heading, atan2(separation.x, separation.y)), -0.46, 0.46) * smoothstep(0.0, 0.58, sin(t * 1.34))
	var tucked := -2.55 if i == 0 else 2.55
	var way := -1.0 if i == 0 else 1.0
	duck.pose(t, lerpf(glance * (1.0 - tip) + way * 2.1 * mind.preen, tucked, nap),
		lerpf(mind.preen * (0.62 + 0.10 * sin(t * 15.0)) - 0.25 * risen + 0.35 * mind.dash, 0.62 + 0.012 * sin(t * 1.7 + i), nap), tip, mind.beat, mind.shake)
	near_water.append({who=duck, at=duck.position, push=0.30 * (1.0 - 0.6 * nap) + 0.16 * tip * (0.5 + 0.5 * sin(t * 6.3)) + 0.45 * mind.dash + 0.20 * risen})
	if mind.dash > 0.6 and speed > 1.2 and int(t * 7.5) != mind.patter:
		mind.patter = int(t * 7.5)
		var foot := 0.09 if mind.patter % 2 else -0.09
		kicks.append(duck.to_global(Vector3(foot, 0.0, -0.20)) * Vector3(1.0, 0.0, 1.0))


## Occupied and drifting pads, as x, z and the room a duck leaves around them.
func pads() -> Array[Vector3]:
	var list: Array[Vector3] = []
	var hub = get_parent()
	for pond in [hub.visitors.near_frog, hub.visitors.far_frog]:
		if pond:
			var at: Vector3 = pond.position + pond.frog.position
			list.append(Vector3(at.x, at.z, 1.25))
	if hub.year.lilies.visible:
		for pad in hub.year.lilies.get_children():
			list.append(Vector3(pad.position.x, pad.position.z, 0.95))
	return list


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


func climb_oak(t: float, dt: float, light: float, owl: Node3D, hour: float, still: bool) -> void:
	var species: String = get_parent().world.tree_species
	if species!=home_tree:
		carve(species)
	hollow.visible = day>=90
	if day<90:
		squirrel.hide()
		return
	var alarm := owl and owl.visible and squirrel.global_position.distance_to(owl.global_position)<4.5
	var residents = get_parent().visitors
	if residents.night and residents.night.wolf and residents.night.wolf.visible:
		alarm = alarm or squirrel.global_position.distance_to(residents.night.wolf.global_position)<4.6
	if residents.valley:
		climber.valley = residents.valley
		if residents.valley.raptor.is_finite():
			alarm = alarm or squirrel.global_position.distance_to(residents.valley.raptor)<9.0
		if climber.height<=0.0:
			for mind in residents.valley.minds:
				alarm = alarm or residents.valley.about(mind.life) and mind.life.speed>0.2 and mind.life.at.distance_to(climber.at)<1.5
	climber.sample(t,dt,light,shelter,alarm,hour,still)
