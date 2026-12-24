extends RefCounted
## Everyone who walks in the valley, in one place. It lets each mind think and each body move once
## per frame, tells them about the weather, the hour and the noises, and answers their questions
## about the ground: a free bank to drink from, a tree to rub on, a dry place for the night.
const Land := preload("res://world/wildlife/land.gd")
const Creature := preload("res://world/wildlife/creature.gd")
const Mind := preload("res://world/wildlife/mind.gd")
const Bedtime := preload("res://world/wildlife/bedtime.gd")
const Beds := preload("res://world/habitats/habitats.gd")
const Burrows := preload("res://world/ecology/understory.gd")
## No step of the simulation is longer than this, so a slow frame bends nobody's path.
const STEP := 0.05
## From the middle of the body to the lips when the head is down.
const MUZZLE := {"Bear": 1.72, "Elk": 1.24, "Buck": 1.02, "Doe": 0.90, "Calf": 0.68, "Fawn": 0.56, "Wolf": 0.86, "Raccoon": 0.17}
## Daytime dens, hidden from the fixed camera by the main tree or a boulder at every screen shape.
const WOLF_DENS := {"Oak": Vector2(12.2, -17.4), "Cherry": Vector2(14.4, -21.4), "Pine": Vector2(12.4, -18.9)}
const RACCOON_DEN := Vector2(11.4, 5.6)
const BEAR_BED := Vector2(16.2, -5.4)
## The end of the beach under the cliff. There is only one way in and out, and the bear fishes there.
const DEAD_END := Rect2(-8.0, -14.5, 7.4, 4.6)
## Well in front of the bear's, or its antlers would stand in the bear's face all night.
const ELK_BED := Vector2(11.0, 3.4)

var world: Node3D
var land: Land
var minds: Array[Mind] = []
## Who is in its den, by body.
var indoors := {}
## The eagle, while it is close enough to the ground to matter. INF otherwise.
var raptor := Vector3.INF
var survey_task := -1
var survey_due := 0.0
var chart: Land
var trunks: Array[Vector3] = []
## How many of them, from the front of the list, are firs.
var firs := 0
var seed_value := 0
var time := 0.0
var hour := 12.0
var light := 1.0
var phase := Vector4(1, 0, 0, 0)
var rain := 0.0
var storm := 0.0
var thunder := 0.0
var noises: Array[Dictionary] = []
var alarms: Array[Dictionary] = []
var bedtimes := {}
## The school of fish, once the pond has one.
var run: Node3D
var flights := 0


func _init(home: Node3D, session: int) -> void:
	world = home
	seed_value = session
	trunks = find_trunks()
	land = Land.new(world.terrain, trunks, find_crowns(), find_trees())


## Trunks of the firs and of the garden's trees, as x, z and radius.
func find_trunks() -> Array[Vector3]:
	var found: Array[Vector3] = []
	var forest = world.get_node("Forest")
	for outline: String in forest.spots:
		if outline.begins_with("far"):
			continue
		for tree: Transform3D in forest.spots[outline]:
			if Land.AREA.has_point(Vector2(tree.origin.x, tree.origin.z)):
				found.append(Vector3(tree.origin.x, tree.origin.z, 0.34 * tree.basis.get_scale().y))
	firs = found.size()
	found.append(Vector3(forest.snag.position.x, forest.snag.position.z, forest.snag.GIRTH))
	for tree in world.garden_view.trees.values():
		found.append(Vector3(tree.position.x, tree.position.z, maxf(0.16, 0.62 * tree.scale.x)))
	return found


## What stands between the viewer and the ground: the skirts of the firs, stones, reeds and flowers.
## See Land.veils.
func find_crowns() -> Array[Array]:
	var found: Array[Array] = []
	var forest = world.get_node("Forest")
	var wide := {"narrow": Vector3(0.9, 6.9, 1.7), "spreading": Vector3(2.9, 10.9, 4.2), "leaning": Vector3(1.3, 8.4, 2.5), "standard": Vector3(1.6, 8.9, 3.1)}
	for outline: String in wide:
		for tree: Transform3D in forest.spots.get(outline, []):
			var at := tree.origin
			if not Land.AREA.grow(3.0).has_point(Vector2(at.x, at.z)):
				continue
			var size := tree.basis.get_scale().y
			found.append([at.x, at.z, at.y + wide[outline].x * size, at.y + wide[outline].y * size, wide[outline].z * size, Land.Veil.SKIRT])
	# A boulder hides whoever is smaller than it is.
	for rock: Array in Land.Rocks.PLACED:
		var foot: float = world.terrain.height_at(rock[1], rock[2])
		if float(rock[3]) > 1.2:
			found.append([rock[1], rock[2], foot - 0.4 * rock[3], foot + 0.42 * rock[3], 0.52 * rock[3], Land.Veil.BOULDER])
	# So do the reeds.
	for i in world.reeds.multimesh.instance_count:
		var clump: Transform3D = world.reeds.multimesh.get_instance_transform(i)
		found.append([clump.origin.x, clump.origin.z, clump.origin.y - 0.6, clump.origin.y + 1.25 * clump.basis.get_scale().y, 0.36, Land.Veil.BOULDER])
	# And a raccoon that washes behind the daylilies is one that nobody sees.
	if world.garden_view.garden:
		for plant in world.garden_view.garden.plants:
			if plant.kind == "flower" and world.garden_view.flower_stages.get(plant.id) == "bloom":
				var foot: float = world.terrain.height_at(plant.spot.x, plant.spot.y)
				var tall: float = world.garden_view.flower_size(plant)
				if tall > 0.6:
					found.append([plant.spot.x, plant.spot.y, foot - 0.5, foot + tall, 0.44 * tall, Land.Veil.BOULDER])
	# The wildflower beds stand as thick as a bush.
	for bed: Vector2 in Beds.BANKS + Beds.BORDERS + Beds.GLADES.map(func(glade: Array) -> Vector2: return glade[2]):
		var foot: float = world.terrain.height_at(bed.x, bed.y)
		found.append([bed.x, bed.y, foot - 0.7, foot + 0.95, 0.95, Land.Veil.BOULDER])
	return found


## Every spray of leaves and every piece of wood of each garden tree, as a middle and a radius.
func find_trees() -> Array[PackedVector4Array]:
	var found: Array[PackedVector4Array] = []
	for tree in world.garden_view.trees.values():
		var parts := PackedVector4Array()
		for part in tree.parts:
			if part is MeshInstance3D and tree.scale.y > 0.3:
				var wide: float = (tree.scale.x + tree.scale.y) * 0.5
				for piece: Vector4 in pieces_of(part.mesh):
					var at: Vector3 = tree.transform * Vector3(piece.x, piece.y, piece.z)
					parts.append(Vector4(at.x, at.y, at.z, piece.w * wide))
		if not parts.is_empty():
			found.append(parts)
	return found


## Leaves know their sprays. Wood is cut into short lengths.
func pieces_of(mesh: Mesh) -> PackedVector4Array:
	if not mesh.has_meta("sprays"):
		var pieces := PackedVector4Array()
		var points: PackedVector3Array = mesh.get_faces()
		for i in range(0, points.size() - 2, 3):
			var middle := (points[i] + points[i + 1] + points[i + 2]) / 3.0
			var wide := sqrt((points[i + 1] - points[i]).cross(points[i + 2] - points[i]).length() * 0.5)
			# A long thin triangle is a row of small ones.
			var ends: Array[Vector3] = [points[i], points[i + 1], points[i + 2]]
			for end in ends:
				for share: float in [0.3, 0.75]:
					var at := middle.lerp(end, share)
					pieces.append(Vector4(at.x, at.y, at.z, clampf(wide * 0.6, 0.06, 0.30)))
		mesh.set_meta("sprays", pieces)
	return mesh.get_meta("sprays")


## New trees grow in the garden now and then. The map only changes when one has. Drawing it takes a
## tenth of a second, so another thread does it and everybody changes over a little later.
func survey() -> void:
	take_survey()
	var now := find_trunks()
	if now == trunks:
		return
	trunks = now
	var crowns := find_crowns()
	var trees := find_trees()
	survey_due = time + 1.5
	survey_task = WorkerThreadPool.add_task(func() -> void: chart = Land.new(world.terrain, now, crowns, trees))


func take_survey() -> void:
	if survey_task < 0:
		return
	WorkerThreadPool.wait_for_task_completion(survey_task)
	survey_task = -1
	land.adopt(chart)
	chart = null


func add(kind: String, size: float, leader: Mind = null, tether := Vector2(3.0, 7.5)) -> Mind:
	var life := Creature.new(kind, size, land, seed_value + minds.size() * 7919)
	var mind := Mind.new(life, self, seed_value + minds.size() * 104729)
	mind.leader = leader
	mind.tether = tether
	minds.append(mind)
	meet()
	return mind


func remove(mind: Mind) -> void:
	minds.erase(mind)
	indoors.erase(mind.life)
	for other in minds:
		if other.leader == mind:
			other.leader = null
		if other.partner == mind:
			other.partner = null
		if other.threat == mind.life:
			other.threat = null
	meet()


## Tells every body who else is out.
func meet() -> void:
	for mind in minds:
		var others := []
		for other in minds:
			if other != mind and not indoors.has(other.life):
				others.append(other.life)
		mind.life.others = others


func about(life: Creature) -> bool:
	return not indoors.has(life)


## Only a couple of them are ever up at once in the small hours, and none while the wolf is close.
func may_stir(mind: Mind) -> bool:
	if mind.kind == "Bear" and mind_of("Wolf") and about(mind_of("Wolf").life) and mind_of("Wolf").life.at.distance_to(mind.life.at) < 9.0:
		return false
	var up := 0
	for other in minds:
		# The young get up with their mothers. They take nobody else's turn.
		up += int(other.awake_until > time and other.kind not in ["Fawn", "Calf"])
		if other.kind == "Wolf" and about(other.life) and other.life.at.distance_to(mind.life.at) < 9.0:
			return false
	return up < 3 and rain < 0.3 and storm < 0.2


func observe(seconds: float) -> void:
	time = seconds
	hour = world.lighting.hour
	phase = world.lighting.phase
	light = phase.x
	rain = world.weather.rain
	storm = world.weather.storm
	thunder = world.weather.thunder


func advance(seconds: float) -> void:
	if survey_task >= 0 and seconds > survey_due:
		take_survey()
	var dt := seconds - time
	if dt < 0.0 or dt > 5.0:
		# The clock jumped, for instance after sleep. Nobody has to catch up.
		observe(seconds)
		return
	var began := time
	observe(seconds)
	var steps := maxi(1, ceili(dt / STEP - 0.001))
	for i in steps:
		time = began + dt * (i + 1) / steps
		for mind in minds:
			if about(mind.life):
				mind.think(dt / steps)
				mind.life.advance(dt / steps)
		ring()
	while not noises.is_empty() and noises[0].time < time - 1.0:
		noises.pop_front()


## Animals turn in and get up at their own hours.
func asleep(kind: String) -> bool:
	if not bedtimes.has(kind):
		bedtimes[kind] = Bedtime.new({"Fawn": "Doe", "Calf": "Elk"}.get(kind, kind), seed_value)
	return bedtimes[kind].asleep(hour)


func mind_of(kind: String) -> Mind:
	for mind in minds:
		if mind.kind == kind:
			return mind
	return null


## Somebody bigger wants to get past. Whoever lies or stands there makes room.
func rouse(sleeper: Creature, by: Creature) -> void:
	for mind in minds:
		if mind.life == sleeper and mind.action not in ["yield", "flee"]:
			mind.scares.append(Vector3(by.at.x, by.at.y, time))
			mind.bed = Vector2.INF
			mind.start("yield")


## What this body is up to, for those who can read it from the way it moves.
func mood_of(life: Creature) -> String:
	for mind in minds:
		if mind.life == life:
			return mind.action
	return ""


func child_of(mind: Mind) -> Mind:
	for other in minds:
		if other.leader == mind and other.kind in ["Fawn", "Calf"]:
			return other
	return null


func playmate(mind: Mind) -> Mind:
	for other in minds:
		if other != mind and other.kind in ["Fawn", "Calf"] and other.life.at.distance_to(mind.life.at) < 8.5 and other.life.bed < 0.1:
			return other
	return null


## --- Noise and alarm ---

func make_noise(at: Vector2, reach: float, startles := false, by: Creature = null) -> void:
	noises.append({at=at, reach=reach, time=time, startles=startles, by=by})


## One of the herd has seen the wolf. The others bolt a heartbeat later, nearest first.
func alarm(caller: Mind, wolf: Creature) -> void:
	flights += 1
	for mind in minds:
		if mind.life == wolf and mind.action not in ["stalk", "chase"]:
			mind.give_room(caller.dice.randf_range(150.0, 240.0))
		if mind == caller or mind.kind not in ["Doe", "Buck", "Fawn", "Calf", "Elk"] or not about(mind.life) or mind.action == "flee" or time < mind.calm_until:
			continue
		var gap := mind.life.at.distance_to(caller.life.at)
		var danger := mind.life.at.distance_to(wolf.at)
		if gap > 13.0 or danger > 15.0 or mind.kind == "Elk" and danger > 7.0:
			continue
		# From a hunting wolf everybody runs. From one that is only passing, those further off look up.
		var run := mood_of(wolf) in ["stalk", "chase"] or danger < 6.5
		alarms.append({mind=mind, wolf=wolf, time=time + 0.12 + gap * 0.045, run=run})


## No wolf at all, only the thought of one. Whoever stands near runs with the first one that does.
func fright(caller: Mind, from: Vector2, after: float) -> void:
	flights += 1
	for mind in minds:
		if mind.kind not in ["Doe", "Buck", "Fawn"] or not about(mind.life) or mind.action == "flee" or mind.life.bed > 0.3 or time < mind.calm_until:
			continue
		var gap := mind.life.at.distance_to(caller.life.at)
		if gap < 9.0:
			alarms.append({mind=mind, wolf=null, from=from, time=time + after + 0.05 + gap * 0.05, run=true})


func ring() -> void:
	for i in range(alarms.size() - 1, -1, -1):
		var call := alarms[i]
		if time < call.time:
			continue
		alarms.remove_at(i)
		var mind: Mind = call.mind
		if mind in minds and not call.run:
			mind.fear = maxf(mind.fear, 0.6)
			mind.look_at(call.wolf.at, 1.0, 2.5)
			mind.listening_until = time + 2.5 + mind.dice.randf() * 2.0
		elif mind in minds and mind.action != "flee":
			var from: Vector2 = call.wolf.at if call.wolf else call.from
			mind.threat = call.wolf
			mind.fear = 1.0
			mind.scares.append(Vector3(from.x, from.y, time))
			mind.start("flee")


## --- Questions about the ground ---

func free_for(life: Creature, p: Vector2, gap: float) -> bool:
	for other: Creature in life.others:
		if p.distance_to(other.at) < gap + other.girth or p.distance_to(other.at + other.forward() * float(MUZZLE[other.kind])) < gap * 0.8 + other.girth:
			return false
	return true


## How strongly others hold this pasture already.
func claimed(index: int, asking: Mind) -> float:
	var hold := 0.0
	var place := Vector2(Mind.PASTURES[index].x, Mind.PASTURES[index].y)
	for mind in minds:
		if mind == asking or mind.leader == asking or not about(mind.life):
			continue
		if mind.pasture == index:
			hold += 0.8
		hold += 0.42 * (1.0 - smoothstep(2.0, 8.5, mind.life.at.distance_to(place)))
	return hold


## Somewhere to drink, as x, z and the way to face. Near `beside` if that is a place.
func bank_for(life: Creature, dice: RandomNumberGenerator, beside: Vector2, known := {}, lazy := 0.055) -> Vector3:
	var best := -INF
	var chosen := Vector3(INF, INF, 0.0)
	if land.banks.is_empty():
		return chosen
	for i in 26:
		var bank: Vector3 = land.banks[dice.randi() % land.banks.size()]
		var way := Vector2(sin(bank.z), cos(bank.z))
		var edge := INF
		for step in range(2, 18):
			var p := Vector2(bank.x, bank.y) + way * step * 0.1
			if world.terrain.height_at(p.x, p.y) < -0.02:
				edge = step * 0.1
				break
		if not is_finite(edge):
			continue
		var stand: Vector2 = Vector2(bank.x, bank.y) + way * (edge - float(MUZZLE[life.kind]))
		var room := 0.30 if life.kind == "Raccoon" else minf(0.34, 0.45 * float(MUZZLE[life.kind]))
		if not land.fits(stand, room, life.kind == "Raccoon") or not free_for(life, stand, 3.0 if life.kind == "Bear" else 0.9):
			continue
		# Nor with its hind feet halfway up the cliff.
		var behind := stand - way * float(life.aft) * 1.1
		if world.terrain.height_at(behind.x, behind.y) - world.terrain.height_at(stand.x, stand.y) > 0.42:
			continue
		var value := 1.8 * land.on_stage(stand) - lazy * life.at.distance_to(stand) + 0.6 * dice.randf()
		# Someone who drinks facing the viewer shows a face. Someone on the near bank shows a rump.
		value += (1.9 if life.kind == "Raccoon" else 0.25) * cos(bank.z)
		# And one that drinks behind the cattails shows nothing at all.
		value += 1.8 * land.showing(stand, bank.z, life.fore, life.aft)
		if life.kind in ["Raccoon", "Fawn"]:
			# Little ones vanish behind things that hardly cover a deer's knees.
			value -= 2.6 * land.veiled(Vector3(stand.x, world.terrain.height_at(stand.x, stand.y) + 0.25, stand.y)) + 2.5 * float(land.sunken(stand, 0.22))
		# Not the same bank every time.
		value -= 1.1 * maxf(0.0, 1.0 - (time - float(known.get(Vector2i((stand / 3.0).round()), -400.0))) / 300.0)
		for other: Creature in life.others:
			if Mind.FEARS.get(life.kind, {}).has(other.kind) or life.kind == "Wolf" and other.rank > 0:
				# Asleep they are no more than a boulder that breathes.
				value -= (0.7 if other.bed > 0.6 else 2.2) * (1.0 - smoothstep(4.0, 10.0, stand.distance_to(other.at)))
		if beside.is_finite():
			value -= 0.35 * absf(stand.distance_to(beside) - 1.8)
		if value > best:
			best = value
			chosen = Vector3(stand.x, stand.y, bank.z)
			if life.kind == "Bear" and cos(bank.z) > 0.6:
				# Head on it would be a barrel without a face.
				chosen.z += 0.42 if sin(life.yaw - bank.z) > 0.0 else -0.42
				chosen.x += way.x * 0.12
				chosen.y += way.y * 0.12
	if life.kind == "Raccoon" and best < 0.6:
		# Only places left where nobody would see its hands. It finds something else to do.
		return Vector3(INF, INF, 0.0)
	return chosen


## A tree to rub against, as x, z and radius.
func trunk_for(life: Creature, dice: RandomNumberGenerator) -> Vector3:
	var best := -INF
	var chosen := Vector3(INF, INF, 0.0)
	for trunk in trunks:
		var spot := Vector2(trunk.x, trunk.y)
		var gap := life.at.distance_to(spot)
		if gap > 17.0 or land.on_stage(spot + Vector2(0.0, 1.2)) < 0.25 or not free_for(life, spot, 1.6):
			continue
		var value := land.on_stage(spot + Vector2(0.0, 1.2)) - 0.05 * gap + 0.6 * dice.randf()
		if value > best:
			best = value
			chosen = trunk
	return chosen


## A tree to scratch the back on: where to stand, which way to face, and whether to do it sitting
## because the branches would hide the head of an upright bear from the viewer.
func post_for(life: Creature, dice: RandomNumberGenerator) -> Dictionary:
	var best := 0.18
	var chosen := {}
	# Not the firs. Their needles hide the trunk, and it would seem to scratch itself on thin air.
	for trunk: Vector3 in trunks.slice(firs):
		var spot := Vector2(trunk.x, trunk.y)
		var gap := life.at.distance_to(spot)
		if trunk.z < 0.2 or gap > 24.0 or not free_for(life, spot, 1.6):
			continue
		for side: float in [1.0, -1.0]:
			var out := Vector2(side, dice.randf_range(0.10, 0.45)).normalized()
			var p := spot + out * (trunk.z + life.aft + life.girth - 0.10)
			if not land.fits(p, 0.55):
				continue
			var upright := land.towering(p, 3.2, atan2(out.x, out.y))
			var seated := 0.8 * land.towering(p, 2.4, atan2(out.x, out.y))
			if maxf(upright, seated) < 0.62:
				# A headless bear that shakes a tree is no sight for anybody.
				continue
			var value := land.on_stage(p) * maxf(upright, seated) * (1.0 - 0.018 * gap) * dice.randf_range(0.75, 1.0)
			if value > best:
				best = value
				chosen = {"at": p, "out": out, "sits": seated > upright}
	return chosen


## Under the branches, where the rain is thinner.
func cover_for(mind: Mind) -> Vector3:
	var best := -INF
	var chosen := mind.life.at
	for trunk in trunks:
		if trunk.z < 0.2:
			continue
		for i in 9:
			var p := Vector2(trunk.x, trunk.y) + Vector2.from_angle(mind.dice.randf() * TAU) * mind.dice.randf_range(1.5, 3.1)
			if not land.fits(p, 0.6) or not free_for(mind.life, p, 1.7):
				continue
			# Beside the trunk or before it, and looking out. Behind it there would be half an animal.
			var value := 1.4 * land.on_stage(p) - 0.075 * mind.life.at.distance_to(p)
			# Far up the slope the rain would leave only a ghost of it.
			value -= 1.6 * smoothstep(-8.0, -14.0, p.y)
			value += 2.4 * land.showing(p, mind.overlook(p), mind.life.fore, mind.life.aft)
			if mind.kind == "Bear":
				# It sits up while it waits, and then its head is where the leaves are.
				value += 3.0 * land.towering(p, 2.4, mind.overlook(p))
			for other in minds:
				if other != mind and other.action == "shelter" and other.target.is_finite():
					value -= 2.5 * (1.0 - smoothstep(1.8, 3.2, p.distance_to(other.target)))
					if other.kind == "Bear" or mind.kind == "Bear":
						value -= 1.5 * (1.0 - smoothstep(4.0, 8.0, p.distance_to(other.target)))
			if value > best:
				best = value
				chosen = p
	return Vector3(chosen.x, chosen.y, 0.0)


## Where to lie down for the night, as x, z and heading. The young lie against their mothers.
func bed_for(mind: Mind) -> Vector3:
	var middle := mind.life.at
	var radius := 4.0
	var gap := 3.0
	match mind.kind:
		"Bear":
			middle = BEAR_BED
			radius = 1.4
		"Elk":
			middle = ELK_BED
			radius = 2.4
		"Doe":
			middle = Vector2(clampf(mind.life.at.x, -7.0, 8.0), 6.9) if mind.life.at.y > 0.0 else Vector2(-3.8, 6.9)
			radius = 3.0
		_:
			if mind.leader:
				middle = mind.leader.bed if mind.leader.bed.is_finite() else mind.leader.life.at
				radius = 5.2 if mind.kind == "Buck" else 2.0
				gap = 3.2 if mind.kind == "Buck" else 1.35
	if mind.kind in ["Doe", "Elk"] and mind.life.at.distance_to(middle) > 13.0:
		# Whoever feeds at the other end of the valley when it gets tired lies down there. Nobody crosses
		# the whole meadow in the dark, past the bear and the wolf, only for the sake of an old bed.
		middle = Vector2(mind.life.at.x, maxf(mind.life.at.y, -12.0))
		radius = 4.5
	var best := -INF
	var chosen := middle
	for i in 40:
		var p := land.somewhere(middle, radius, 0.55, mind.dice, 3)
		if not p.is_finite():
			continue
		var value := 1.2 * land.on_stage(p) - 0.10 * p.distance_to(middle)
		# Not where the others have to come through.
		value -= 1.4 * (1.0 - smoothstep(1.2, 2.2, land.room_at(p)))
		for den: Vector2 in Burrows.DENS:
			# Nor with its chin on the doorstep of a rabbit.
			var ends := Vector2(1.0 + float(MUZZLE[mind.kind]) * 0.55, 0.0)
			value -= 2.0 * (1.0 - smoothstep(1.1, 1.8, Geometry2D.get_closest_point_to_segment(den, p - ends, p + ends).distance_to(den)))
		for other in minds:
			if other == mind or not about(other.life):
				continue
			var spot := other.bed if other.bed.is_finite() else other.life.at
			value -= 3.0 * (1.0 - smoothstep(gap * 0.72, gap, p.distance_to(spot)))
			# Two that lie one behind the other become a heap of legs and antlers.
			var spread := absf(p.x / (Creature.Land.EYE.z - p.y) - spot.x / (Creature.Land.EYE.z - spot.y)) * (Creature.Land.EYE.z - p.y)
			value -= (0.5 if mind.kind in ["Fawn", "Calf"] else 1.3) * (1.0 - smoothstep(1.2, 2.8, spread)) * (1.0 - smoothstep(1.8, 3.2, absf(p.y - spot.y)))
		value += 1.6 * maxf(land.showing(p, -1.5, mind.life.fore, mind.life.aft), land.showing(p, 1.5, mind.life.fore, mind.life.aft))
		if value > best:
			best = value
			chosen = p
	# Lying across the view shows the whole animal, and the head belongs where nothing covers it.
	var side := 1.0 if mind.dice.randf() < 0.5 else -1.0
	if mind.kind == "Bear":
		# From the side a sleeping bear is a loaf. It turns its face and its paws to the clearing.
		return Vector3(chosen.x, chosen.y, side * mind.dice.randf_range(0.50, 0.85))
	if land.showing(chosen, side * 1.5, mind.life.fore, mind.life.aft) < land.showing(chosen, -side * 1.5, mind.life.fore, mind.life.aft) - 0.05:
		side = -side
	return Vector3(chosen.x, chosen.y, side * mind.dice.randf_range(1.05, 1.95))


## --- The bear's larder ---

func fishing_open() -> bool:
	return run != null and run.visible and run.available


func fish_about() -> float:
	return run.interest if fishing_open() else 0.0


func fishing_place() -> Vector2:
	var x: float = clampf(run.center.x, -0.4, 3.4) if run else 1.3
	return Vector2(x, -11.15)


## Bushes, roots and rotten logs all round the valley. The one it has not looked at for longest
## draws it most, so a forager makes the round of the whole place in time.
const LARDERS := [Vector2(4.7, -11.6), Vector2(11.0, -2.8), Vector2(13.6, -4.2), Vector2(3.4, -13.8), Vector2(11.4, 2.6),
	Vector2(8.6, 6.2), Vector2(3.0, 7.6), Vector2(-5.6, 7.8), Vector2(-10.4, 5.4), Vector2(-12.6, 1.8), Vector2(16.0, -9.6), Vector2(1.0, 9.4)]


func berries(mind: Mind) -> Vector2:
	var best := -INF
	var chosen := LARDERS[0]
	for i in LARDERS.size():
		var spot: Vector2 = LARDERS[i]
		var value := 1.5 * minf(1.0, (time - float(mind.visited.get("larder %d" % i, -500.0))) / 420.0)
		value += 0.55 * mind.dice.randf() - 0.028 * mind.life.at.distance_to(spot)
		# Berries under the skirts of the oak are for those who do not mind being seen without a head.
		value -= 1.4 * (1.0 - land.openness(spot))
		for other in minds:
			if other != mind and about(other.life) and (other.life.rank >= mind.life.rank or mind.kind == "Bear"):
				value -= 0.9 * (1.0 - smoothstep(2.5, 6.0, spot.distance_to(other.life.at)))
		if value > best:
			best = value
			chosen = spot
			mind.larder = i
	mind.visited["larder %d" % mind.larder] = time
	return chosen


## --- Dens ---

func den_of(kind: String) -> Vector2:
	return WOLF_DENS.get(world.tree_species, WOLF_DENS.Oak) if kind == "Wolf" else RACCOON_DEN


func enter_den(life: Creature) -> void:
	indoors[life] = time
	life.halt()
	meet()


## Out again, unless someone it fears is standing at the door.
func leave_den(mind: Mind) -> void:
	var den := den_of(mind.kind)
	for other in minds:
		var limits = Mind.FEARS.get(mind.kind, {}).get(other.kind)
		if other != mind and about(other.life) and limits != null and other.life.at.distance_to(den) < 1.6 * float(limits[1]):
			return
	if time < float(indoors.get(mind.life, -INF)) + mind.hides_for:
		return
	mind.hides_for = 0.0
	var open := Vector2(2.0, -6.0) if mind.kind == "Wolf" else Vector2(6.0, 6.5)
	indoors.erase(mind.life)
	mind.life.place(den, atan2(open.x - den.x, open.y - den.y))
	mind.finish()
	mind.tired = 0.05
	mind.hunger = maxf(mind.hunger, 0.6)
	meet()


## --- First sight of the day ---

## Puts everyone where this hour would find them, without playing the walk there.
func settle(mind: Mind) -> void:
	var life := mind.life
	mind.finish()
	if mind.kind in ["Wolf", "Raccoon"]:
		if asleep(mind.kind):
			enter_den(life)
			life.place(den_of(mind.kind), 0.0)
			meet()
			return
		indoors.erase(life)
	if asleep(mind.kind) and mind.kind not in ["Wolf", "Raccoon"]:
		var place := bed_for(mind)
		mind.bed = Vector2(place.x, place.y)
		mind.bed_yaw = place.z
		life.place(mind.bed, place.z)
		life.wants_bed = true
		life.wants_sleep = true
		life.bed = 1.0
		life.doze = 1.0
		mind.start("sleep")
		mind.stage = 2
		life.wants_bed = true
		life.wants_sleep = true
	else:
		var middle := Vector2(1.0, -4.0)
		var radius := 9.0
		if mind.leader:
			middle = mind.leader.life.at
			radius = mind.tether.x
		elif mind.kind == "Bear":
			middle = Vector2(5.0, -11.4)
			radius = 3.0
		elif mind.kind in ["Doe", "Elk"]:
			mind.pasture = [0, 1, 2, 3, 10][mind.dice.randi() % 5] if mind.kind == "Doe" else [5, 6, 7, 8][mind.dice.randi() % 4]
			middle = Vector2(Mind.PASTURES[mind.pasture].x, Mind.PASTURES[mind.pasture].y)
			radius = Mind.PASTURES[mind.pasture].z
		elif mind.kind == "Wolf":
			# On the far bank, where it wakes nobody.
			middle = Vector2(3.0, -11.8)
			radius = 2.5
			mind.berth_until = time + 90.0
		elif mind.kind == "Raccoon":
			middle = Vector2(-1.2, 5.1)
			radius = 2.0
		var spot := mind.good_spot(middle, radius, 1.6 if mind.kind in ["Fawn", "Calf"] else 3.0)
		if not spot.is_finite():
			spot = land.center(land.nearest(middle, land.maps[life.build.width]).x, land.nearest(middle, land.maps[life.build.width]).y)
		life.place(spot, mind.dice.randf_range(0.6, 2.4) * (1.0 if mind.dice.randf() < 0.5 else -1.0))
		life.bed = 0.0
		life.doze = 0.0
	meet()


func close() -> void:
	if survey_task >= 0:
		WorkerThreadPool.wait_for_task_completion(survey_task)
		survey_task = -1
	noises.clear()
	alarms.clear()
	indoors.clear()
	for mind in minds:
		mind.forget()
	minds.clear()
