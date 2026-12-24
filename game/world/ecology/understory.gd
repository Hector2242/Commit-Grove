extends Node3D
## The rabbits and the chipmunk. They have the run of the whole meadow: they pick a patch, bound
## there round trees and stones and big hooves, nibble, sit up to look about, wash, and the two
## rabbits chase each other for no reason at all. Anything with talons or teeth sends them down
## the nearest of their own holes.
const Forms := preload("res://world/nest/forms.gd")
const Fur := preload("res://world/wildlife/fur.gd")
const Bedtime := preload("res://world/wildlife/bedtime.gd")
const Mirror := preload("res://world/water/mirror.gd")
const DENS := [Vector2(-3.28, 8.42), Vector2(7.73, 6.06)]
## How near each hunter may come before they run, on the ground.
const HUNTERS := {"Wolf": 9.0, "Bear": 3.6, "Raccoon": 3.0}
const REACH := 10.5

class Small:
	var kind := "Rabbit"
	var size := 1.0
	var body: Node3D
	var head: Node3D
	var tail: Node3D
	var ears: Array[Node3D] = []
	var feet: Array[Node3D] = []
	var hours: Bedtime
	var den := Vector2.ZERO
	var at := Vector2.ZERO
	var yaw := 0.0
	var way := PackedVector2Array()
	## go, feed, sit, wash, chase, flee, den.
	var mode := "feed"
	var until := 0.0
	var hunger := 0.6
	var fear := 0.0
	## How long it has been trying to get home.
	var late := 0.0
	## One bound, from launch to landing. duration is 0 while the feet are down.
	var launch := Vector2.ZERO
	var landing := Vector2.ZERO
	var from_yaw := 0.0
	var to_yaw := 0.0
	var age := 0.0
	var duration := 0.0
	var hop := 0.1
	var rest := 0.0
	var bounds := 0
	var spring := 0.0
	var landed := 0.0
	var feeding := 0.0
	var tall := 0.0
	var washing := 0.0
	var listen := 0.0
	var watch := 0.0
	var ear_lag := 0.0
	## 1 with head and paws over the rim of the hole.
	var peek := 0.0
	var mate: Small
	var leads := false
	var placed := false

	func busy() -> bool:
		return duration > 0.0

var residents: Array[Small] = []
var terrain: Node
## Shares the walking map and the other animals. Without it they stay close to home.
var valley
var rng := RandomNumberGenerator.new()
var clock := 0.0


func setup(land: Node, seed_value: int) -> void:
	terrain = land
	rng.seed = seed_value ^ 27191
	residents = [build("Rabbit", 1.22), build("Chipmunk", 0.90), build("Rabbit", 0.86)]
	residents[0].den = DENS[0]
	residents[1].den = DENS[1]
	residents[2].den = DENS[0]
	residents[0].mate = residents[2]
	residents[2].mate = residents[0]
	for i in residents.size():
		var animal := residents[i]
		animal.hours = Bedtime.new(animal.kind, seed_value + i * 13)
		animal.at = animal.den + Vector2.from_angle(rng.randf() * TAU) * 0.9
		animal.yaw = rng.randf_range(-PI, PI)
		animal.until = rng.randf_range(0.5, 3.0)
	add_burrows()


func surface(p: Vector2) -> Vector3:
	return Vector3(p.x, terrain.height_at(p.x, p.y), p.y)


## Where the five toadstools of a burrow stand.
static func toadstools(den: Vector2) -> PackedVector2Array:
	var i := DENS.find(den)
	var wide := 0.45 if i == 0 else 0.31
	var ring := PackedVector2Array()
	for k in 5:
		var angle := k * 1.31 + i
		ring.append(den + Vector2(cos(angle) * (wide + 0.24 + 0.13 * (k % 3)), sin(angle) * (wide + 0.14) + 0.04))
	return ring


## A ring of dug earth, high and turfed behind and worn down to a ramp in front, so that one looks
## over the ramp down the far wall into the dark. Red toadstools stand round about.
func add_burrows() -> void:
	const AROUND := 26
	var earth := Forms.new()
	var dark := Forms.new()
	for i in DENS.size():
		var den: Vector2 = DENS[i]
		var wide := 0.45 if i == 0 else 0.31
		var skirt: Array[Vector3] = []
		var slope: Array[Vector3] = []
		var rim: Array[Vector3] = []
		var shade: Array[Vector3] = []
		var throat: Array[Vector3] = []
		var backs: Array[float] = []
		for k in AROUND + 1:
			var angle := TAU * (k % AROUND) / AROUND
			var way := Vector2(cos(angle), sin(angle))
			var behind := pow(0.5 - 0.5 * way.y, 1.3)
			var lump := 1.0 + 0.09 * sin(angle * 5.0 + i * 2.0) + 0.06 * sin(angle * 9.0 + 1.0)
			var high := wide * lerpf(0.05, 0.66, behind) * lump
			var edge := den + way * Vector2(0.80, 0.52) * wide * lump
			backs.append(behind)
			skirt.append(surface(den + way * Vector2(1.34, lerpf(0.80, 1.10, behind)) * wide * lump) - Vector3.UP * 0.03)
			slope.append(surface(den + way * Vector2(1.10, 0.76) * wide * lump) + Vector3.UP * high * 0.80)
			rim.append(surface(edge) + Vector3.UP * high)
			shade.append(surface(den + way * Vector2(0.72, 0.43) * wide * lump) + Vector3.UP * high * 0.52)
			throat.append(surface(den + way * Vector2(0.58, 0.32) * wide * lump) + Vector3.UP * 0.012)
		var pit := surface(den) + Vector3.UP * 0.012
		for k in AROUND:
			var tone := absf(sin(k * 1.7 + i))
			var soil := Color("9a7044").lerp(Color("c79c64"), tone)
			var turf := Color("4c8a2c").lerp(Color("79b83e"), tone)
			# The meadow has grown back over all of it but the doorstep.
			var top := soil.lerp(turf, smoothstep(0.16, 0.40, backs[k] + 0.16 * (tone - 0.5)))
			earth.quad(skirt[k], skirt[k + 1], slope[k + 1], slope[k], soil.darkened(0.06).lerp(turf, smoothstep(0.06, 0.28, backs[k])))
			earth.quad(slope[k], slope[k + 1], rim[k + 1], rim[k], top)
			# The far wall catches the light, and only the throat is dark.
			var lit := lerpf(0.72, 1.18, backs[k])
			# Turf hangs in over the edge, with a band of bare soil under it.
			var near := rim[k].lerp(shade[k], lerpf(0.10, 0.58, backs[k]) + 0.10 * (tone - 0.5))
			var far := rim[k + 1].lerp(shade[k + 1], lerpf(0.10, 0.58, backs[k + 1]) + 0.10 * (tone - 0.5))
			dark.quad(rim[k], rim[k + 1], far, near, turf.darkened(0.12) if backs[k] > 0.12 else soil)
			dark.quad(near, far, shade[k + 1], shade[k], Color("a87c4e").lerp(Color("c89c66"), tone) * Color(lit, lit, lit))
			if backs[k] > 0.10:
				# Long blades that nobody grazes this close to the door.
				for blade in 3:
					var share := (blade + 0.5) / 3.0
					var root := rim[k].lerp(rim[k + 1], share)
					var tall := wide * (0.30 + 0.30 * absf(sin(k * 2.3 + blade * 1.9 + i)))
					var lean := Vector3(0.10 * sin(k * 1.3 + blade), tall, wide * (0.05 + 0.16 * absf(cos(k * 1.9 + blade * 2.7))))
					# Lit like the ground they grow from, and white with it in winter.
					earth.tool.set_normal(Vector3(0.0, 0.96, 0.28))
					earth.tool.set_color(Color("5f9e33").lerp(Color("9ccb52"), absf(sin(k * 0.9 + blade * 1.7))))
					for corner: Vector3 in [root - Vector3(0.020, 0.03, 0.0), root + Vector3(0.020, -0.03, 0.0), root + lean]:
						earth.tool.add_vertex(corner)
			dark.quad(shade[k], shade[k + 1], throat[k + 1], throat[k], Color("4a3324").lerp(Color("5b3f2a"), tone) * Color(lit, lit, lit))
			dark.triangle(throat[k], throat[k + 1], pit, Color("2b2024"))
		# What they threw out lies in front of it, and a few clods hang in the turf behind.
		for k in 9:
			var angle := lerpf(-1.1, 1.1, k / 8.0)
			var out := wide * (1.05 + 0.55 * absf(sin(k * 2.7)))
			var clod := surface(den + Vector2(sin(angle) * out * 1.15, cos(angle) * out * 0.80))
			earth.oval(clod, Vector3(wide * 0.13, wide * (0.05 + 0.04 * absf(sin(k * 1.9))), wide * 0.10), Color("5d4129").lerp(Color("86643f"), absf(sin(k * 1.7))), 6)
		for k in 5:
			var foot := surface(toadstools(den)[k])
			var tall := 0.10 + 0.075 * ((k * 3) % 5) / 4.0
			var cap := tall * 0.62
			earth.rod(foot - Vector3.UP * 0.03, foot + Vector3.UP * tall, 0.026, 0.018, Color("f4e6c8"))
			var red := Color("c8392b") if k % 3 else Color("e07b2e")
			earth.loft([Vector4(foot.x - cap, foot.y + tall, 0.004, 0.004), Vector4(foot.x - cap * 0.72, foot.y + tall + cap * 0.22, cap * 0.30, cap * 0.70),
				Vector4(foot.x, foot.y + tall + cap * 0.34, cap * 0.48, cap), Vector4(foot.x + cap * 0.72, foot.y + tall + cap * 0.22, cap * 0.30, cap * 0.70),
				Vector4(foot.x + cap, foot.y + tall, 0.004, 0.004)], [[red]], 9, foot.z)
			for dot in 3:
				var spot := Vector3(cos(dot * 2.1 + k) * cap * 0.5, tall + cap * 0.70, 0.28 * cap + sin(dot * 2.1 + k) * cap * 0.4)
				earth.oval(foot + spot, Vector3.ONE * cap * 0.15, Color("fff6e4"), 5)
	var mounds := earth.finish(self, "Burrows")
	mounds.mesh.surface_get_material(0).set_shader_parameter("moonlit", 0.30)
	mounds.mesh.surface_get_material(0).set_shader_parameter("catches_snow", 1.0)
	mounds.layers = Mirror.HIDDEN
	var pits := dark.finish(self, "Pits")
	pits.mesh.surface_get_material(0).set_shader_parameter("moonlit", 0.10)
	pits.layers = Mirror.HIDDEN
	pits.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func build(kind: String, size: float) -> Small:
	var animal := Small.new()
	animal.kind = kind
	animal.size = size
	var rabbit := kind == "Rabbit"
	var body := Node3D.new()
	add_child(body)
	body.scale = Vector3.ONE * size
	animal.body = body
	var back := Color("8f6a4c") if rabbit else Color("a4562a")
	var side := Color("b48d68") if rabbit else Color("cf8644")
	var cream := Color("fff1d6")
	var dark := Color("2a1a17")
	if rabbit and size < 0.9:
		back = back.lightened(0.10)
		side = side.lightened(0.12)
	var torso := Forms.new()
	if rabbit:
		torso.loft([Vector4(-0.34, 0.17, 0.015, 0.015), Vector4(-0.29, 0.19, 0.115, 0.10), Vector4(-0.15, 0.215, 0.180, 0.152),
			Vector4(0.02, 0.205, 0.155, 0.132), Vector4(0.15, 0.215, 0.115, 0.100), Vector4(0.24, 0.25, 0.05, 0.05)],
			[[back, side, side, cream]], 12)
	else:
		torso.loft([Vector4(-0.29, 0.17, 0.015, 0.015), Vector4(-0.24, 0.19, 0.10, 0.09), Vector4(-0.10, 0.205, 0.145, 0.118),
			Vector4(0.06, 0.205, 0.128, 0.108), Vector4(0.17, 0.22, 0.09, 0.080), Vector4(0.23, 0.25, 0.04, 0.04)],
			[[back, back, side, side, cream]], 12)
	for z: float in [-1.0, 1.0]:
		torso.oval(Vector3(-0.17, 0.145, 0.088 * z), Vector3(0.130, 0.128, 0.070), side, 9)
	var coat := torso.finish(body, "Coat")
	coat.mesh = Fur.coat(coat.mesh, 1500.0, 0.060, 0.0085, Vector3(-1.0, -0.35, 0.0), 11 + int(size * 100.0))
	if not rabbit:
		# Five dark stripes with two pale ones between them, laid over the fur.
		var stripes := Forms.new()
		for z: float in [-0.086, -0.052, 0.0, 0.052, 0.086]:
			var paint := cream if absf(z) > 0.04 and absf(z) < 0.06 else dark
			var points := [Vector3(-0.25, 0.292 - 1.6 * absf(z) * absf(z) * 6.0, z * 0.6), Vector3(-0.10, 0.367 - absf(z) * absf(z) * 7.0, z), Vector3(0.06, 0.347 - absf(z) * absf(z) * 7.0, z), Vector3(0.18, 0.318 - absf(z) * absf(z) * 5.0, z * 0.7)]
			for k in 3:
				stripes.rod(points[k], points[k + 1], 0.012 if k else 0.007, 0.012 if k < 2 else 0.006, paint)
		stripes.finish(body, "Stripes")
	var tail := Forms.new()
	if rabbit:
		tail.oval(Vector3(-0.035, 0.03, 0.0), Vector3(0.062, 0.068, 0.058), cream, 8)
	else:
		tail.rod(Vector3.ZERO, Vector3(-0.15, 0.10, 0.0), 0.030, 0.052, back, 7)
		tail.rod(Vector3(-0.15, 0.10, 0.0), Vector3(-0.235, 0.27, 0.0), 0.052, 0.044, side, 7)
		tail.rod(Vector3(-0.235, 0.27, 0.0), Vector3(-0.245, 0.40, 0.0), 0.044, 0.010, back, 7)
	var brush := tail.finish(body, "Tail", Vector3(-0.32, 0.215, 0.0) if rabbit else Vector3(-0.27, 0.20, 0.0))
	brush.mesh = Fur.coat(brush.mesh, 5200.0 if rabbit else 2600.0, 0.055 if rabbit else 0.105, 0.010, Vector3(-0.6, 0.5, 0.0) if rabbit else Vector3(-0.5, 0.9, 0.0), 23)
	animal.tail = brush
	var face := Forms.new()
	face.oval(Vector3(0.035, 0.035, 0.0), Vector3(0.128, 0.112, 0.100), side.lerp(back, 0.4), 11)
	for z: float in [-1.0, 1.0]:
		face.oval(Vector3(0.075, 0.000, 0.052 * z), Vector3(0.072, 0.058, 0.050 if rabbit else 0.064), side, 8)
	var head := face.finish(body, "Head", Vector3(0.205, 0.315, 0.0))
	head.mesh = Fur.coat(head.mesh, 1900.0, 0.034, 0.007, Vector3(-1.0, -0.2, 0.0), 37)
	animal.head = head
	var features := Forms.new()
	features.oval(Vector3(0.140, -0.012, 0.0), Vector3(0.050, 0.044, 0.052), cream, 8)
	features.oval(Vector3(0.186, 0.012, 0.0), Vector3(0.014, 0.013, 0.018), Color("b4606a") if rabbit else dark, 6)
	for z: float in [-1.0, 1.0]:
		features.oval(Vector3(0.082, 0.058, 0.088 * z), Vector3(0.032, 0.036, 0.020), dark, 8)
		features.oval(Vector3(0.094, 0.073, 0.104 * z), Vector3(0.0105, 0.0105, 0.007), Color("ffffff"), 5)
		if not rabbit:
			features.rod(Vector3(0.160, 0.040, 0.050 * z), Vector3(-0.040, 0.105, 0.088 * z), 0.010, 0.010, cream)
			features.rod(Vector3(0.150, 0.018, 0.060 * z), Vector3(-0.050, 0.050, 0.098 * z), 0.009, 0.009, dark)
	features.finish(head, "Face")
	for z: float in [-1.0, 1.0]:
		var ear := Forms.new()
		if rabbit:
			ear.oval(Vector3(-0.012, 0.125, 0.0), Vector3(0.033, 0.135, 0.028), back, 7)
			ear.oval(Vector3(0.012, 0.120, 0.006 * z), Vector3(0.017, 0.105, 0.017), Color("e8a08c"), 6)
		else:
			ear.oval(Vector3(0.0, 0.036, 0.0), Vector3(0.030, 0.045, 0.026), back, 7)
			ear.oval(Vector3(0.014, 0.034, 0.0), Vector3(0.017, 0.030, 0.017), Color("e8a08c"), 6)
		animal.ears.append(ear.finish(head, "Ear", Vector3(-0.030, 0.112, 0.045 * z)))
	for k in 4:
		var hind := k % 2 == 0
		var z := 1.0 if k >= 2 else -1.0
		var leg := Forms.new()
		if hind:
			leg.rod(Vector3.ZERO, Vector3(-0.02, -0.105, 0.0), 0.040, 0.026, side, 6)
			leg.oval(Vector3(0.050, -0.124, 0.0), Vector3(0.098, 0.022, 0.031), cream.lerp(side, 0.35), 7)
		else:
			leg.rod(Vector3.ZERO, Vector3(0.010, -0.120, 0.0), 0.030, 0.021, side, 6)
			leg.oval(Vector3(0.028, -0.126, 0.0), Vector3(0.044, 0.020, 0.026), cream.lerp(side, 0.35), 7)
		animal.feet.append(leg.finish(body, "Paw", Vector3(-0.17 if hind else 0.145, 0.145, (0.092 if hind else 0.060) * z)))
	for piece in body.find_children("*", "MeshInstance3D", true, false):
		piece.mesh.surface_get_material(0).set_shader_parameter("dusk_rim", 0.55)
		# Too small and too far from the pond to show in it.
		piece.layers = Mirror.HIDDEN
		if piece.name in [&"Face", &"Ear", &"Stripes", &"Tail"] or piece in animal.feet:
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return animal


func sample(t: float, dt: float, light: float, wet: float, owl, wolf, _deer, hour: float, still: bool) -> void:
	clock = t
	for i in residents.size():
		var animal := residents[i]
		var sleepy := animal.hours.asleep(hour)
		if not animal.placed or still:
			# Launched at night, it is already underground.
			animal.placed = true
			animal.duration = 0.0
			if sleepy:
				animal.at = animal.den
				animal.mode = "den"
			elif animal.mode == "den":
				animal.at = animal.den + Vector2(0.6, 0.5)
				animal.mode = "feed"
				animal.until = t + 3.0
		if still:
			pose(animal, i, t, 0.0)
			continue
		var steps := maxi(1, ceili(minf(dt, 0.25) / 0.05 - 0.001))
		for step in steps:
			live(animal, minf(dt, 0.25) / steps, sleepy or wet > 0.45, owl, wolf)
		pose(animal, i, t, minf(dt, 0.25))


## Where a hunter is that has come too close for comfort, or INF.
func hunter(animal: Small, owl, wolf) -> Vector2:
	var here := surface(animal.at)
	for enemy: Array in [[owl, 4.6, 6.0], [wolf, HUNTERS.Wolf, 3.0]]:
		if near(enemy[0], here, enemy[1], enemy[2]):
			return Vector2(enemy[0].global_position.x, enemy[0].global_position.z)
	if valley and valley.raptor.is_finite():
		var over := Vector2(valley.raptor.x, valley.raptor.z)
		if over.distance_to(animal.at) < 17.0:
			return over
	if valley:
		for mind in valley.minds:
			if not HUNTERS.has(mind.kind) or not valley.about(mind.life):
				continue
			# A bear that stands still is only scenery.
			var room := float(HUNTERS[mind.kind]) * (1.0 if mind.kind == "Wolf" else 0.45 + 0.7 * clampf(mind.life.speed, 0.0, 1.0))
			if mind.life.at.distance_to(animal.at) < room:
				return mind.life.at
	return Vector2.INF


func near(visitor, p: Vector3, radius: float, ceiling: float) -> bool:
	if visitor == null or not is_instance_valid(visitor) or not visitor.is_visible_in_tree():
		return false
	var delta: Vector3 = visitor.global_position - to_global(p)
	return absf(delta.y) < ceiling and Vector2(delta.x, delta.z).length_squared() < radius * radius


func live(animal: Small, dt: float, wants_home: bool, owl, wolf) -> void:
	animal.hunger = clampf(animal.hunger + dt * (0.02 - 0.09 * animal.feeding), 0.0, 1.0)
	animal.landed = maxf(0.0, animal.landed - dt * 5.0)
	var enemy := hunter(animal, owl, wolf)
	# Out too late, with something always between it and its bed. In the end it just runs for it.
	animal.late = animal.late + dt if wants_home and animal.at.distance_to(animal.den) > 0.06 else 0.0
	if animal.late > 40.0 and enemy.is_finite():
		if animal.mode != "den":
			animal.den = DENS[0] if animal.at.distance_to(DENS[0]) < animal.at.distance_to(DENS[1]) else DENS[1]
			animal.mode = "den"
			route(animal, animal.den)
		animal.fear = 3.0
	elif enemy.is_finite():
		animal.watch = atan2(animal.at.y - enemy.y, enemy.x - animal.at.x)
		if animal.mode not in ["flee", "den"]:
			animal.mode = "flee"
			animal.rest = 0.10
			escape(animal, enemy)
		animal.fear = 3.0
	else:
		step_aside(animal)
	animal.fear = maxf(0.0, animal.fear - dt)
	animal.listen = move_toward(animal.listen, 1.0 if animal.fear > 0.0 else 0.0, dt * (9.0 if animal.fear > 0.0 else 1.6))
	if animal.busy():
		fly(animal, dt)
		return
	animal.rest -= dt
	var home := animal.at.distance_to(animal.den) < 0.06
	if animal.mode == "den":
		if not home and animal.way.is_empty():
			route(animal, animal.den)
		if home and not wants_home and animal.fear <= 0.0 and clock > animal.until and not in_the_doorway(animal):
			# Ears first, then a good look round, then the rest.
			animal.mode = "sit"
			animal.until = clock + rng.randf_range(3.0, 5.0)
			animal.rest = rng.randf_range(1.2, 2.8)
			animal.watch = rng.randf_range(-PI, PI)
			route(animal, animal.den + Vector2.from_angle(rng.randf() * TAU) * 1.35)
	elif wants_home and animal.mode != "flee":
		animal.mode = "den"
		route(animal, animal.den)
	elif animal.mode == "flee":
		if home:
			animal.mode = "den"
			animal.until = clock + rng.randf_range(4.0, 11.0)
		elif animal.fear <= 0.0:
			animal.mode = "sit"
			animal.way.clear()
			animal.until = clock + rng.randf_range(1.5, 3.5)
		elif animal.way.is_empty():
			escape(animal, enemy if enemy.is_finite() else animal.at - Vector2.from_angle(-animal.yaw))
	elif animal.mode == "chase":
		chase(animal)
	elif animal.way.is_empty() and clock > animal.until:
		decide(animal)
	# Out of the hole only once the head has had its look around.
	if animal.rest <= 0.0 and not animal.way.is_empty() and (not home or animal.peek > 0.97):
		leap(animal)
	animal.feeding = move_toward(animal.feeding, float(animal.mode == "feed" and animal.way.is_empty()), dt * 3.6)
	animal.tall = move_toward(animal.tall, float(animal.mode == "sit" and animal.way.is_empty()), dt * 3.2)
	animal.washing = move_toward(animal.washing, float(animal.mode == "wash" and animal.way.is_empty()), dt * 3.0)
	animal.peek = move_toward(animal.peek, float(home and animal.mode != "den" and animal.fear <= 0.0), dt * 2.2)


## Home, if home is not behind the teeth. Otherwise the other burrow, or straight away from it and
## round in a loop once there is some room.
func escape(animal: Small, enemy: Vector2) -> void:
	var gap := animal.at.distance_to(enemy)
	var best := -INF
	var goal := animal.den
	for den: Vector2 in DENS:
		var value := 5.0 - 0.45 * animal.at.distance_to(den) + (0.8 if den == animal.den else 0.0)
		var passes := Geometry2D.get_closest_point_to_segment(enemy, animal.at, den).distance_to(enemy)
		if passes < minf(gap * 0.82, 3.0):
			value -= 7.0
		if value > best:
			best = value
			goal = den
	var away := (animal.at - enemy).normalized()
	for i in 10:
		var p := animal.at + away.rotated(rng.randf_range(-1.2, 1.2)) * rng.randf_range(3.0, 6.0)
		if not open(p):
			continue
		var value := -1.2 + 0.22 * p.distance_to(enemy) + 1.4 * animal.at.direction_to(p).dot(away)
		value -= 0.05 * p.distance_to(DENS[0]) + 0.35 * maxf(0.0, minf(p.distance_to(DENS[0]), p.distance_to(DENS[1])) - 6.5)
		if value > best:
			best = value
			goal = p
	if goal in DENS:
		animal.den = goal
	route(animal, goal)


## A big body bearing down. They hop out from under hooves without waiting to be stepped on.
func step_aside(animal: Small) -> void:
	if not valley:
		return
	for mind in valley.minds:
		if not valley.about(mind.life):
			continue
		if animal.at.distance_to(mind.life.at) > 4.0:
			continue
		# From the tail to a muzzle that may be down in the grass.
		var ahead := Vector2(sin(mind.life.yaw), cos(mind.life.yaw))
		var body := Geometry2D.get_closest_point_to_segment(animal.at, mind.life.at - ahead * mind.life.aft, mind.life.at + ahead * float(valley.MUZZLE[mind.kind]))
		var gap: Vector2 = animal.at - body
		var far: float = gap.length() - mind.life.girth
		if far > 1.7:
			continue
		if mind.life.speed > 0.15 and gap.normalized().dot(ahead) > 0.4 or far < 0.60:
			if animal.mode not in ["flee", "den"] and not animal.busy() and (animal.way.is_empty() or animal.fear <= 0.0):
				# Two quick bounds to one side.
				var aside := ahead.orthogonal() * (1.0 if ahead.orthogonal().dot(gap) > 0.0 else -1.0)
				var spot: Vector2 = animal.at + (aside * 1.1 + gap.normalized() * 0.5) * 1.3
				if not open(spot):
					spot = animal.at + (gap.normalized() - aside * 0.8) * 1.3
				if open(spot):
					animal.way = PackedVector2Array([spot])
					animal.mode = "sit"
					animal.until = clock + rng.randf_range(1.2, 2.6)
					animal.rest = 0.0
			animal.watch = atan2(gap.y, -gap.x)
			animal.listen = maxf(animal.listen, 0.7)
			return


func open(p: Vector2) -> bool:
	if valley:
		return valley.land.fits(p, 0.26) and terrain.height_at(p.x, p.y) > 0.30
	return terrain.height_at(p.x, p.y) > 0.48 and terrain.steepness_at(p.x, p.y) < 0.14 and p.distance_to(DENS[0]) < 6.0


func route(animal: Small, goal: Vector2) -> void:
	animal.way.clear()
	if valley:
		var points: PackedVector2Array = valley.land.way(animal.at, goal, 0)
		for i in range(1, points.size()):
			animal.way.append(points[i])
	if animal.way.is_empty() or animal.way[-1].distance_to(goal) > 0.05:
		animal.way.append(goal)


func decide(animal: Small) -> void:
	var roll := rng.randf()
	var mate := animal.mate
	if mate and roll < 0.17 and mate.mode in ["feed", "sit", "wash"] and mate.at.distance_to(animal.at) < 6.0 and not mate.busy():
		# Tag. One tears off and the other cannot help itself.
		for one: Small in [animal, mate]:
			one.mode = "chase"
			one.leads = one == animal
			one.until = clock + rng.randf_range(5.0, 9.0)
			one.way.clear()
			one.rest = 0.0 if one == animal else 0.25
		return
	if roll < 0.34:
		animal.mode = "sit"
		animal.watch = animal.yaw + rng.randf_range(-1.2, 1.2)
		animal.until = clock + rng.randf_range(1.4, 3.8)
	elif roll < 0.47:
		animal.mode = "wash"
		animal.until = clock + rng.randf_range(2.4, 4.6)
	elif animal.mode != "feed" and roll < 0.47 + 0.45 * animal.hunger or animal.mode == "feed" and roll < 0.62:
		var nudge := animal.at + Vector2.from_angle(-animal.yaw + rng.randf_range(-0.8, 0.8)) * rng.randf_range(0.22, 0.45)
		if animal.mode == "feed" and open(nudge) and not on_a_doorstep(nudge):
			animal.way = PackedVector2Array([nudge])
		animal.mode = "feed"
		animal.until = clock + rng.randf_range(2.6, 6.5)
	else:
		var goal := elsewhere(animal)
		if goal.is_finite():
			route(animal, goal)
			animal.mode = "go"
		animal.until = clock + 0.3


## A fresh patch anywhere within reach: open, away from big bodies, and near enough to run home.
func elsewhere(animal: Small) -> Vector2:
	if animal.at.distance_to(animal.den) > REACH:
		# A fright has carried it too far out. Back to where it knows its way, and to the nearer hole.
		animal.den = DENS[0] if animal.at.distance_to(DENS[0]) < animal.at.distance_to(DENS[1]) else DENS[1]
		return animal.den + Vector2.from_angle(rng.randf() * TAU) * 1.35
	var best := -INF
	var goal := Vector2.INF
	for i in 14:
		var p := animal.at + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(1.2, 6.5)
		if p.distance_to(animal.den) > REACH or not open(p) or on_a_doorstep(p):
			continue
		var value := rng.randf() * 0.8 - 0.035 * p.distance_to(animal.den)
		if animal.mate and animal.size < 0.95:
			value -= 0.16 * maxf(0.0, p.distance_to(animal.mate.at) - 1.6)
		if valley:
			for mind in valley.minds:
				if not valley.about(mind.life):
					continue
				value -= 0.9 * (1.0 - smoothstep(1.2, 3.4, p.distance_to(mind.life.at)))
				# A rabbit straight behind a deer would seem to sit on its back.
				var behind: float = mind.life.at.y - p.y
				if behind > 0.4 and behind < 9.0:
					var line: float = p.x * (Mirror.VIEWER.z - mind.life.at.y) / (Mirror.VIEWER.z - p.y)
					value -= 1.1 * (1.0 - smoothstep(0.8, 1.9, absf(line - mind.life.at.x)))
			value += 0.35 * valley.land.on_stage(p)
		if value > best:
			best = value
			goal = p
	return goal


## Nobody sits down where somebody else is about to come out of the ground.
func on_a_doorstep(p: Vector2) -> bool:
	return p.distance_to(DENS[0]) < 1.1 or p.distance_to(DENS[1]) < 1.1


func chase(animal: Small) -> void:
	var mate := animal.mate
	if clock > animal.until or mate.mode != "chase":
		animal.mode = "sit"
		animal.way.clear()
		animal.until = clock + rng.randf_range(1.0, 2.4)
		return
	if animal.leads:
		if animal.way.is_empty():
			# Doubling back and forth in loops, never in a straight line for long.
			var turn := rng.randf_range(0.7, 1.7) * (1.0 if rng.randf() < 0.5 else -1.0)
			for attempt in 5:
				var p := animal.at + Vector2.from_angle(-animal.yaw + turn * (1.0 + 0.5 * attempt)) * rng.randf_range(1.0, 2.1)
				if open(p) and p.distance_to(animal.den) < REACH:
					animal.way = PackedVector2Array([p])
					break
	elif mate.at.distance_to(animal.at) > 1.25:
		# Hard on its heels and a little to one side. A rabbit that ran up its back would look like one
		# rabbit with four ears.
		var after := mate.landing if mate.busy() else mate.at
		var toward := animal.at.direction_to(after)
		var beside := toward.orthogonal() * (0.45 if animal.bounds % 8 < 4 else -0.45)
		animal.way = PackedVector2Array([after - toward * 0.95 + beside])
	else:
		# Caught. Now the other way round.
		animal.leads = true
		mate.leads = false
		mate.way.clear()
		mate.rest = 0.35
		animal.spring = 1.0


func leap(animal: Small) -> void:
	# Straight for the last corner it can see. A path found on a grid is full of small bends.
	while valley and animal.way.size() > 1 and valley.land.clear_line(animal.at, animal.way[1], 0.24):
		animal.way.remove_at(0)
	var goal := animal.way[0]
	var delta := goal - animal.at
	if delta.length() < 0.05:
		animal.at = goal
		animal.way.remove_at(0)
		return
	var hurried := animal.mode in ["flee", "chase"] or animal.mode == "den" and animal.fear > 0.0
	var rabbit := animal.kind == "Rabbit"
	var stride := (0.62 if rabbit else 0.44) * lerpf(1.0, animal.size, 0.6 if rabbit else 0.0)
	if hurried:
		stride *= 1.55
	var dives := goal.distance_to(animal.den) < 0.03
	stride = minf(stride * rng.randf_range(0.86, 1.08), delta.length())
	if dives and delta.length() < 0.95 * animal.size:
		# From here it goes in with one leap.
		stride = delta.length()
	elif dives:
		stride = minf(stride, delta.length() - 0.55 * animal.size)
	var bearing := delta.normalized()
	if animal.mode == "flee" and delta.length() > 2.0:
		# Jinking is what keeps a rabbit alive.
		bearing = bearing.rotated((0.55 if animal.bounds % 4 < 2 else -0.55) * rng.randf_range(0.5, 1.1))
	var swing := angle_difference(animal.yaw, atan2(-bearing.y, bearing.x))
	if not hurried and not dives and delta.length() > 0.9 and absf(swing) > 0.95:
		# It comes about in two or three short hops, not on one heel.
		bearing = Vector2.from_angle(-(animal.yaw + clampf(swing, -0.95, 0.95)))
		stride *= 0.62
	var spot := animal.at + bearing * stride
	if animal.at.distance_to(animal.den) < 0.06:
		# Up and out on whichever side is free. If somebody sits all round the hole, it waits.
		spot = way_out(animal, bearing)
		if not spot.is_finite():
			animal.rest = rng.randf_range(0.5, 1.2)
			return
		stride = spot.distance_to(animal.at)
	elif not open(spot) and spot.distance_to(animal.den) > 0.5:
		spot = animal.at + delta.normalized() * stride
	if valley and not dives and animal.at.distance_to(animal.den) > 0.06:
		spot = clear_of_hooves(animal, spot - animal.at)
		if not spot.is_finite():
			# Hemmed in. It sits tight until the big feet have gone by.
			animal.rest = 0.22
			return
	# Never down on top of another one.
	for other in residents:
		var room := 0.60 * (animal.size + other.size)
		if other == animal or underground(other) or spot.distance_to(animal.den) < 0.03:
			continue
		var taken: Vector2 = other.landing if other.busy() else other.at
		if spot.distance_to(taken) < room:
			var clear := taken + (spot - taken + bearing.orthogonal() * 0.05).normalized() * room
			if open(clear):
				spot = clear
			else:
				animal.rest = 0.3
				animal.way.remove_at(0)
				return
	animal.launch = animal.at
	animal.landing = spot
	animal.from_yaw = animal.yaw
	animal.to_yaw = animal.yaw + angle_difference(animal.yaw, atan2(-(spot.y - animal.at.y), spot.x - animal.at.x))
	animal.age = 0.0
	animal.bounds += 1
	animal.duration = (0.40 if rabbit else 0.25) * (0.72 if hurried else 1.0) * lerpf(0.75, 1.0, stride / 0.7)
	animal.hop = (0.09 + 0.16 * stride) * (1.0 if rabbit else 0.55)
	if spot.distance_to(animal.den) < 0.03 or animal.at.distance_to(animal.den) < 0.03:
		animal.duration = (0.56 if rabbit else 0.46) * (0.80 if hurried else 1.0)
		return
	if rabbit and animal.mode == "chase" and rng.randf() < 0.22 or animal.spring > 0.0:
		# A binky: straight up with a twist, for joy.
		animal.hop += 0.24
		animal.duration *= 1.3
		animal.spring = 1.0 if rng.randf() < 0.5 else -1.0
	else:
		animal.spring = 0.0


## Never between the legs of something a hundred times its own weight. It bounds round the outside,
## or it waits, and then this is INF.
func clear_of_hooves(animal: Small, bound: Vector2) -> Vector2:
	var rooms: Array[float] = []
	var spines: Array[Vector4] = []
	for mind in valley.minds:
		if not valley.about(mind.life) or mind.life.at.distance_to(animal.at) > 5.0:
			continue
		# Where it will be when the feet touch down again, from the tail to a muzzle in the grass.
		var life = mind.life
		var soon: Vector2 = life.at + life.velocity * 0.4
		var way: Vector2 = life.forward()
		var tail: Vector2 = soon - way * float(life.aft) * 1.15
		var muzzle: Vector2 = soon + way * (float(valley.MUZZLE[mind.kind]) + 0.4 * life.speed)
		spines.append(Vector4(tail.x, tail.y, muzzle.x, muzzle.y))
		rooms.append(life.girth + 0.40 + 0.12 * minf(life.speed, 1.5))
	if spines.is_empty():
		return animal.at + bound
	for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5, 2.1, -2.1, 2.8]:
		var spot := animal.at + bound.rotated(turn)
		if turn != 0.0 and not open(spot):
			continue
		var free := true
		for i in spines.size():
			var from := Vector2(spines[i].x, spines[i].y)
			var to := Vector2(spines[i].z, spines[i].w)
			var gap := Geometry2D.get_closest_point_to_segment(spot, from, to).distance_to(spot)
			var now_at := Geometry2D.get_closest_point_to_segment(animal.at, from, to).distance_to(animal.at)
			if gap < rooms[i] and gap < now_at + 0.12:
				free = false
				break
		if free:
			return spot
	return Vector2.INF


## Down the hole, whatever it is about to do.
func underground(other: Small) -> bool:
	return other.mode == "den" or not other.busy() and other.at.distance_to(other.den) < 0.06


## One hole, one head at a time. The next one waits until the first is out and away.
func in_the_doorway(animal: Small) -> bool:
	for other in residents:
		if other != animal and other.mode != "den" and other.at.distance_to(animal.den) < 0.8:
			return true
	return false


func way_out(animal: Small, bearing: Vector2) -> Vector2:
	for turn: float in [0.0, 0.6, -0.6, 1.2, -1.2, 1.9, -1.9, 2.6, -2.6]:
		var spot := animal.den + bearing.rotated(turn) * 0.66 * lerpf(1.0, animal.size, 0.5)
		if open(spot) and not residents.any(func(other: Small) -> bool:
				return other != animal and not underground(other) and spot.distance_to(other.landing if other.busy() else other.at) < 0.50 * (animal.size + other.size)):
			return spot
	return Vector2.INF


func fly(animal: Small, dt: float) -> void:
	animal.age += dt
	var u := clampf(animal.age / animal.duration, 0.0, 1.0)
	animal.at = animal.launch.lerp(animal.landing, smoothstep(0.0, 1.0, u) * 0.35 + u * 0.65)
	animal.yaw = lerpf(animal.from_yaw, animal.to_yaw, smoothstep(0.0, 0.7, u))
	if u < 1.0:
		return
	animal.duration = 0.0
	# The head only shows again after a while in the dark.
	animal.peek = 0.0
	animal.landed = 1.0
	animal.spring = 0.0
	animal.yaw = wrapf(animal.yaw, -PI, PI)
	if not animal.way.is_empty() and animal.at.distance_to(animal.way[0]) < 0.12:
		animal.way.remove_at(0)
	var hurried := animal.mode in ["flee", "chase"] or animal.mode == "den" and animal.fear > 0.0
	animal.rest = 0.0 if hurried else rng.randf_range(0.03, 0.16)
	if not hurried and rng.randf() < 0.20:
		# Stop, look, go on.
		animal.rest = rng.randf_range(0.5, 1.7)
		animal.watch = animal.yaw + rng.randf_range(-1.0, 1.0)


func pose(animal: Small, index: int, t: float, dt: float) -> void:
	var body := animal.body
	var rabbit := animal.kind == "Rabbit"
	var flying := animal.busy()
	var u := clampf(animal.age / animal.duration, 0.0, 1.0) if flying else 0.0
	var air := 4.0 * u * (1.0 - u) if flying else 0.0
	# In and out of the hole: it dives through the middle of it, and comes up through it again.
	var diving := flying and animal.landing.distance_to(animal.den) < 0.03
	var rising := flying and animal.launch.distance_to(animal.den) < 0.03
	var below := not flying and animal.at.distance_to(animal.den) < 0.06
	var tunnel := float(diving or rising or below)
	body.visible = not below or animal.peek > 0.02
	if not body.visible:
		return
	var tall := smoothstep(0.0, 1.0, animal.tall) * (1.0 - tunnel)
	var wash := smoothstep(0.0, 1.0, animal.washing)
	var upright := maxf(tall, 0.62 * wash)
	var squash := sin(PI * minf(1.0, animal.landed)) * (1.0 - air)
	var here := surface(animal.at)
	var ahead := Vector2(cos(animal.yaw), -sin(animal.yaw)) * 0.16 * animal.size
	var slope := atan2(terrain.height_at(animal.at.x + ahead.x, animal.at.y + ahead.y) - terrain.height_at(animal.at.x - ahead.x, animal.at.y - ahead.y), 0.32 * animal.size)
	var pitch := slope + air * 0.0
	if flying:
		pitch += lerpf(0.42, -0.36, smoothstep(0.08, 0.92, u))
	pitch += 0.95 * upright - 0.08 * squash
	if tunnel > 0.0:
		var flat := animal.den
		var lift := 0.0
		var over := 1.0
		if diving:
			var reach := smoothstep(0.0, 0.50, u)
			flat = animal.launch.lerp(animal.den, reach)
			lift = 0.26 * sin(PI * minf(1.0, u * 1.5)) - 0.66 * pow(smoothstep(0.42, 1.0, u), 2.0)
			pitch = slope + lerpf(0.30, -1.38, smoothstep(0.10, 0.52, u))
			over = reach
		elif rising:
			flat = animal.den.lerp(animal.landing, smoothstep(0.30, 1.0, u))
			lift = lerpf(-0.20, 0.0, smoothstep(0.0, 0.4, u)) + 0.24 * sin(PI * smoothstep(0.2, 1.0, u))
			pitch = slope + lerpf(1.05, -0.30, smoothstep(0.25, 0.95, u))
			over = 1.0 - smoothstep(0.10, 0.55, u)
		else:
			lift = lerpf(-0.64, -0.20 + 0.012 * sin(t * 2.3), smoothstep(0.0, 1.0, animal.peek))
			pitch = 1.05
		# Turned on end, it has to stand over the hole with its middle and not with its feet.
		var shift := 0.20 * sin(pitch) * over * animal.size
		body.position = surface(flat) + Vector3(cos(animal.yaw) * shift, lift * animal.size, -sin(animal.yaw) * shift)
	else:
		body.position = here + Vector3.UP * (animal.hop * air - 0.030 * squash * animal.size)
		body.position += Vector3(-ahead.x, 0.0, -ahead.y) * 0.55 * upright
	body.rotation = Vector3(animal.spring * 0.9 * sin(PI * u) if flying else 0.0, animal.yaw + (animal.spring * 0.7 * sin(PI * u) if flying else 0.0), pitch)
	body.scale = Vector3(1.0 + 0.10 * air - 0.05 * squash, 1.0 - 0.05 * air - 0.07 * squash + 0.012 * sin(t * 5.6 + index), 1.0 + 0.04 * squash) * animal.size
	var feed := smoothstep(0.0, 1.0, animal.feeding)
	var chew := sin(t * 25.0 + 2.9 * index)
	var glance := clampf(angle_difference(animal.yaw, animal.watch), -1.15, 1.15) if animal.listen > 0.05 or tall > 0.3 or animal.rest > 0.4 else 0.0
	if below:
		glance = 0.9 * sin(t * 1.7 + index)
	var look := lerpf(animal.head.rotation.y, glance + 0.30 * sin(t * 1.35 + index) * tall, 1.0 - exp(-maxf(dt, 0.001) * 9.0))
	animal.head.rotation = Vector3(0.0, look * (1.0 - feed), -0.86 * feed - (0.72 if not diving else 0.0) * pitch + 0.045 * chew * feed + 0.05 * tall * sin(t * 2.2))
	if wash > 0.0:
		animal.head.rotation.z += wash * (-0.35 + 0.22 * sin(t * 9.0))
		animal.head.rotation.x = wash * 0.28 * sin(t * 4.5)
	animal.head.position = Vector3(0.205 + 0.02 * feed, 0.315 - 0.105 * feed - 0.02 * squash, 0.0)
	# Ears trail the body through the air and prick up to listen.
	animal.ear_lag = lerpf(animal.ear_lag, 1.0 if flying and u < 0.75 else 0.0, 1.0 - exp(-maxf(dt, 0.001) * 16.0))
	for j in 2:
		var side := 2.0 * j - 1.0
		var twitch := pow(maxf(0.0, sin(t * 2.1 + 4.1 * j + index)), 18.0)
		var flat := (1.05 if rabbit else 0.5) * animal.ear_lag + 0.55 * feed * float(rabbit)
		animal.ears[j].rotation = Vector3(side * (0.13 + 0.15 * twitch), 0.35 * look, (0.24 if rabbit else 0.05) + flat - 0.24 * maxf(animal.listen, tall))
	var brush := 0.25 * air - 0.25 * upright
	if not rabbit:
		# A chipmunk runs with its tail straight up like a flag, and flicks it at every bound.
		brush = (0.20 * sin(TAU * u) if flying else 0.10 * sin(t * 7.0)) - 0.12 * upright - (0.80 * pitch + 0.22 * air) * (1.0 - tunnel)
	animal.tail.rotation = Vector3(0.0, 0.25 * sin(t * 3.5) * feed, brush)
	for k in 4:
		var paw := animal.feet[k]
		var hind := k % 2 == 0
		var side := 1.0 if k >= 2 else -1.0
		var root := Vector3(-0.17 if hind else 0.145, 0.145, (0.092 if hind else 0.060) * side)
		var swing := 0.0
		var lift := 0.0
		if flying:
			# Hind feet push off long behind and land in front of the forepaws.
			swing = lerpf(-1.05, 0.85, smoothstep(0.18, 0.95, u)) if hind else lerpf(0.9, -0.35, smoothstep(0.10, 0.90, u))
			lift = 0.045 * air
		if not hind and upright > 0.0:
			swing = lerpf(swing, 0.55 - 0.95 * pitch + wash * (0.9 + 0.35 * sin(t * 18.0 + side)), upright)
			root += Vector3(0.02, 0.055, -0.012 * side) * upright
		elif hind and upright > 0.0:
			swing = -pitch * 0.98
			root += Vector3(-0.015, -0.045, 0.0) * upright
		elif not flying:
			swing = -pitch * 0.9 * (1.0 - tunnel)
		paw.rotation.z = swing
		paw.position = root + Vector3(0.0, lift, 0.0)
