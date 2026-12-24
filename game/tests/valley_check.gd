extends SceneTree
## Watches the whole valley live for a while and checks what a viewer would notice: nobody walks
## through anybody, nobody is stuck in one corner, feet do not slide, nobody jumps from one place to
## another, and each animal does the things that make it that animal.
const Main := preload("res://main.tscn")
const Store := preload("res://save_store.gd")
const STEP := 1.0 / 30.0
var failures := 0
var lab
var world
var visitors
var valley


func check(ok: bool, label: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failures += 1


func _initialize() -> void:
	call_deferred("run")


func open_grove(seed_value: int, hour: float) -> void:
	lab = Main.instantiate()
	lab.visitors.session_seed = seed_value
	lab.store = Store.new("user://valley-%d-%d" % [Time.get_ticks_usec(), seed_value])
	root.add_child(lab)
	world = lab.world
	visitors = lab.visitors
	world.weather.mode = "clear"
	world.follows_primary = true
	world.lighting.sample(hour)
	lab.preview_day(400)
	valley = visitors.valley
	world.set_process(false)
	visitors.set_process(false)


func close_grove() -> void:
	lab.queue_free()
	await process_frame


func step(hour := -1.0) -> void:
	world.time += STEP
	if hour >= 0.0:
		world.lighting.sample(fposmod(hour, 24.0))
	world.weather.update(world.time)
	visitors.sample(world.time)


func run() -> void:
	for seed_value in [3, 11]:
		open_grove(seed_value, 13.0)
		live_by_day(seed_value, 260.0)
		await close_grove()
	open_grove(3, 23.0)
	live_by_night()
	await close_grove()
	open_grove(5, 13.0)
	small_ones()
	on_the_cliff()
	squirrel_at_home()
	on_the_water()
	big_moments()
	await close_grove()
	open_grove(4, 5.0)
	owl_keeps_hours()
	await close_grove()
	open_grove(4, 13.0)
	know_what_trees_hide()
	await close_grove()
	print("valley checks: ", failures, " failed")
	quit(1 if failures else 0)


func live_by_day(seed_value: int, seconds: float) -> void:
	var cells := {}
	var doing := {}
	var overlap := 0
	var jump := 0.0
	var spin := 0.0
	var slide := 0.0
	var before := {}
	var planted := {}
	var turning := {}
	var touching := {}
	var deepest := 0.0
	for i in int(seconds / STEP):
		step()
		var out := []
		for mind in valley.minds:
			if not valley.about(mind.life):
				continue
			out.append(mind)
			var life = mind.life
			if not cells.has(mind.kind):
				cells[mind.kind] = {}
				doing[mind.kind] = {}
			cells[mind.kind][Vector2i((life.at / 2.0).floor())] = true
			doing[mind.kind][mind.action] = true
			if before.has(mind.kind):
				var last: Dictionary = before[mind.kind]
				jump = maxf(jump, life.at.distance_to(last.at) / STEP)
				spin = maxf(spin, absf(angle_difference(last.yaw, life.yaw)) / STEP)
				# Turning and turning without getting anywhere. Only play may do that.
				var bend: Dictionary = turning.get(mind.kind, {sum=0.0, from=life.at, laps=0})
				bend.sum += angle_difference(last.yaw, life.yaw)
				if life.at.distance_to(bend.from) > 4.0 or mind.action == "play":
					bend.sum = 0.0
					bend.from = life.at
				if absf(bend.sum) > TAU * 1.6:
					bend.sum = 0.0
					bend.laps += 1
				turning[mind.kind] = bend
			before[mind.kind] = {at=life.at, yaw=life.yaw}
			if mind.kind in ["Doe", "Buck"] and life.bed <= 0.0 and life.speed < 1.2:
				# Read the hooves off the finished skeleton, where any slip would show.
				var body = visitors.bodies[mind.kind]
				var hooves := []
				for k in 4:
					var ankle: Vector3 = body.skeleton.to_global(body.skeleton.get_bone_global_pose(body.legs[k].ankle).origin)
					hooves.append([Vector2(ankle.x, ankle.z), life.feet[k].swinging, life.feet[k].planted])
					if planted.has(mind.kind):
						var then: Array = planted[mind.kind][k]
						if not then[1] and not hooves[k][1] and then[2] == hooves[k][2]:
							slide = maxf(slide, then[0].distance_to(hooves[k][0]))
				planted[mind.kind] = hooves
			else:
				planted.erase(mind.kind)
		for a in out.size():
			for b in range(a + 1, out.size()):
				var air := gap(out[a].life, out[b].life)
				deepest = minf(deepest, air)
				if air < -0.06:
					overlap += 1
					touching["%s %s and %s %s" % [out[a].kind, out[a].action, out[b].kind, out[b].action]] = true
	var narrow := []
	var dull := []
	for kind in cells:
		if cells[kind].size() < 12:
			narrow.append("%s %d" % [kind, cells[kind].size()])
		if doing[kind].size() < 3:
			dull.append(kind)
	check(cells.size() == 6, "seed %d: bear, doe, buck, elk, fawn and calf are all out by day (%d)" % [seed_value, cells.size()])
	check(overlap <= 4, "seed %d: nobody walks through anybody (%d frames, %.2f m deep) %s" % [seed_value, overlap, deepest, touching.keys()])
	check(narrow.is_empty(), "seed %d: everybody uses the valley, not one corner of it %s" % [seed_value, narrow])
	check(dull.is_empty(), "seed %d: everybody does at least three different things %s" % [seed_value, dull])
	check(jump < 6.5, "seed %d: nobody jumps from one place to another (%.1f m/s at most)" % [seed_value, jump])
	check(spin < 5.0, "seed %d: nobody spins on the spot (%.1f rad/s at most)" % [seed_value, spin])
	var circling := []
	for kind in turning:
		if turning[kind].laps > 3:
			circling.append("%s %d" % [kind, turning[kind].laps])
	check(circling.is_empty(), "seed %d: nobody walks in circles %s" % [seed_value, circling])
	check(slide < 0.02, "seed %d: a planted foot stays where it is (%.3f m)" % [seed_value, slide])


## The air between two bodies, each taken as three circles from chest to rump.
func gap(a, b) -> float:
	var least := INF
	for x: float in [a.fore * 0.7, 0.0, -a.aft * 0.7]:
		for y: float in [b.fore * 0.7, 0.0, -b.aft * 0.7]:
			least = minf(least, (a.at + a.forward() * x).distance_to(b.at + b.forward() * y) - a.girth - b.girth)
	return least


func live_by_night() -> void:
	var night = visitors.night
	if not night.wolf:
		print("SKIP  the wolf's model is not installed")
		return
	var wolf = valley.mind_of("Wolf")
	var cells := {}
	var trail := PackedVector2Array()
	var doing := {}
	for i in int(300.0 / STEP):
		step(23.0)
		if valley.about(wolf.life):
			cells[Vector2i((wolf.life.at / 2.0).floor())] = true
			doing[wolf.action] = true
			if i % 60 == 0:
				trail.append(wolf.life.at)
	# A loop walks its own line back. Count how often the wolf returns to where it was moments ago.
	var returns := 0
	for i in range(8, trail.size()):
		for k in range(i - 8, i - 2):
			if trail[i].distance_to(trail[k]) < 0.7 and trail[i].distance_to(trail[i - 1]) > 0.8:
				returns += 1
				break
	check(cells.size() >= 20, "the wolf ranges across the valley (%d patches)" % cells.size())
	check(doing.size() >= 4, "the wolf does more than walk %s" % [doing.keys()])
	check(returns <= trail.size() / 8, "the wolf does not pace back and forth (%d of %d)" % [returns, trail.size()])


## The map every animal walks by: what the crowns hide from the viewer, and that it follows the trees.
func know_what_trees_hide() -> void:
	for i in int(6.0 / STEP):
		step(13.0)
	valley.survey()
	valley.take_survey()
	var land = valley.land
	var eye: Vector3 = land.EYE
	var oak: Node3D = world.garden_view.trees[0]
	var heart: Vector3 = oak.position + Vector3(0.0, 4.6 * oak.scale.y, 0.0)
	var behind := eye + (heart - eye) * 1.25
	var beside := behind + Vector3(-9.0, 0.0, 0.0)
	var before := eye + (heart - eye) * 0.75
	var hides := [land.veiled(behind), land.veiled(before), land.shades.map(func(shade) -> float: return shade.covers(land.Shade.sight(beside), beside.z)).max()]
	check(hides[0] > 0.9 and hides[1] < 0.05 and hides[2] < 0.05, "a crown hides what is behind it, not what is beside or before it %s" % [hides])
	# Where a bear on its hind legs would have its head in the leaves, and where it would not.
	var trunk := Vector2(oak.position.x, oak.position.z)
	check(land.towering(trunk + Vector2(1.7, 0.4), 3.2, 1.3) < 0.2 and land.towering(Vector2(1.5, 8.2), 3.2, 0.0) > 0.9,
		"the map knows where a standing bear has its head in the leaves")
	var full: PackedFloat32Array = land.open.duplicate()
	var grown := oak.scale
	oak.scale = grown * 0.4
	valley.survey()
	check(land.open == full, "everybody keeps the old map until the new one is drawn")
	valley.take_survey()
	var small := 0
	for i in full.size():
		small += int(land.open[i] > full[i] + 0.3)
	oak.scale = grown
	valley.survey()
	valley.take_survey()
	check(small > 40 and land.open == full, "a smaller tree hides less, and the map is the same again when it has grown (%d places)" % small)


func small_ones() -> void:
	var under = visitors.ecology.understory
	var reach := [0.0, 0.0, 0.0]
	var modes := {}
	var speed := 0.0
	var last := []
	for animal in under.residents:
		last.append(animal.at)
	for i in int(200.0 / STEP):
		step(13.0)
		for k in under.residents.size():
			var animal = under.residents[k]
			reach[k] = maxf(reach[k], animal.at.distance_to(animal.den))
			modes[animal.mode] = true
			speed = maxf(speed, animal.at.distance_to(last[k]) / STEP)
			last[k] = animal.at
	check(under.residents.size() == 3 and reach.min() > 3.0, "rabbits and chipmunk leave their doorstep %s" % [reach])
	check(modes.size() >= 5, "they feed, sit up, wash and run about %s" % [modes.keys()])
	check(speed < 7.0, "they bound, they do not blink across the grass (%.1f m/s)" % speed)
	var rabbit = under.residents[0]
	# In the open, and not in the boulder beside the second burrow.
	for turn in 12:
		rabbit.at = rabbit.den + Vector2(2.43, 0.0).rotated(turn * TAU / 12.0)
		if valley.land.clear_line(rabbit.at, rabbit.den, 0.3):
			break
	rabbit.way.clear()
	rabbit.mode = "feed"
	var hawk := Node3D.new()
	world.add_child(hawk)
	hawk.global_position = under.surface(rabbit.at) + Vector3(1.0, 2.0, 0.0)
	var hidden := false
	for i in int(6.0 / STEP):
		under.sample(world.time + i * STEP, STEP, 1.0, 0.0, hawk, null, null, 13.0, false)
		hidden = hidden or not rabbit.body.visible
	check(hidden, "a shadow overhead sends the rabbit down its hole (%s, %.2f m from it)" % [rabbit.mode, rabbit.at.distance_to(rabbit.den)])
	hawk.queue_free()
	# A fright can send all three down the same hole. They used to wait for each other in there.
	var out := {}
	for animal in under.residents:
		animal.den = under.DENS[0]
		animal.at = animal.den
		animal.way.clear()
		animal.duration = 0.0
		animal.fear = 0.0
		animal.mode = "den"
		animal.until = 0.0
	var crowd := 0
	for i in int(60.0 / STEP):
		step(13.0)
		var heads := 0
		for animal in under.residents:
			if animal.at.distance_to(under.DENS[0]) > 1.0:
				out[animal] = true
			elif animal.peek > 0.1:
				heads += 1
		crowd = maxi(crowd, heads)
	check(out.size() == 3 and crowd <= 1, "three in one burrow come out again, one after the other (%d out, %d in the doorway at once)" % [out.size(), crowd])


func on_the_cliff() -> void:
	var crag = world.crag
	var shelves := {}
	var leaps := 0
	var was := {}
	var together := INF
	var modes := {}
	var fastest := 0.0
	var last := {}
	for i in int(300.0 / STEP):
		crag.sample(world.time + i * STEP, 400, Vector3.INF, 0.0, 13.0, false)
		for goat in crag.herd:
			modes[goat.mode] = true
			if crag.places[goat.here].shelf:
				shelves[goat.here] = true
			if goat.leap >= 0.0 and float(was.get(goat, -1.0)) < 0.0:
				leaps += 1
			was[goat] = goat.leap
			if last.has(goat):
				fastest = maxf(fastest, goat.at.distance_to(last[goat]) / STEP)
			last[goat] = goat.at
			for other in crag.herd:
				if other != goat:
					together = minf(together, goat.at.distance_to(other.at) / (goat.size + other.size))
	check(crag.herd.size() == 4 and shelves.size() >= 4, "the goats climb the cliff (%d shelves in five minutes)" % shelves.size())
	check(leaps >= 12, "they leap from ledge to ledge (%d times)" % leaps)
	check(modes.has("edge") and modes.has("browse") and modes.size() >= 5, "they stand at the edge, graze and rest %s" % [modes.keys()])
	check(together > 0.40, "no two goats share a ledge (%.2f body lengths)" % together)
	# The drop from the highest ledge to the next alone ends at 10.8.
	check(fastest < 11.8, "a leap is a leap and not a jump cut (%.1f m/s)" % fastest)


func squirrel_at_home() -> void:
	var shore = visitors.ecology.shore
	if not shore.squirrel:
		print("SKIP  the squirrel's model is not installed")
		return
	var climber = shore.climber
	climber.at = climber.ROOT
	climber.height = 0.0
	climber.duration = 0.0
	climber.burrow = 0.0
	climber.carrying = true
	climber.depart(climber.ROOT, climber.PERCH, false)
	var inside := false
	var out_again := false
	var stray := 0.0
	var leap := 0.0
	var last: Vector3 = shore.squirrel.position
	for i in int(24.0 / STEP):
		climber.sample(world.time + i * STEP, STEP, 1.0, 0.0, false, 13.0, false)
		var at: Vector3 = shore.squirrel.position
		if i > 0:
			leap = maxf(leap, at.distance_to(last))
		last = at
		if climber.burrow > 0.0 and climber.burrow < 1.0:
			stray = maxf(stray, Vector2(at.x - climber.hole.x, at.z - climber.hole.z).length())
		if climber.burrow >= 1.0:
			inside = inside or not shore.squirrel.visible
		if inside and climber.burrow <= 0.0 and climber.height < climber.PERCH:
			out_again = true
	check(inside, "with an acorn it climbs into its hole and out of sight")
	check(out_again, "it comes out again and down the trunk")
	check(stray < 0.62 and leap < 0.14, "it goes through the opening, not past it (%.2f m aside, %.2f m a frame)" % [stray, leap])


func on_the_water() -> void:
	var shore = visitors.ecology.shore
	var run = visitors.ecology.salmon
	var shallow := 0
	var ashore := 0
	var cells := [{}, {}]
	var farthest := 0.0
	for i in int(150.0 / STEP):
		step(13.0)
		for fish in run.population:
			var bed: float = world.terrain.height_at(fish.at.x, fish.at.z)
			if fish.mode in ["leap", "leaping", "caught"] or fish.at.y > 0.05:
				continue
			if bed > -0.05:
				ashore += 1
			elif fish.at.y < bed - 0.05:
				shallow += 1
		for k in shore.mallards.size():
			cells[k][Vector2i(shore.mallards[k].point.round())] = true
		if shore.brood:
			for chick in shore.brood.chicks:
				farthest = maxf(farthest, chick.at.distance_to(shore.mallards[1].point))
	check(ashore < 30 and shallow < 60, "every fish stays in the water (%d ashore, %d under the bed)" % [ashore, shallow])
	check(cells[0].size() > 14 and cells[1].size() > 14, "the ducks swim all over the pond (%d and %d spots)" % [cells[0].size(), cells[1].size()])
	check(shore.brood.chicks.size() == 4 and farthest < 4.5, "four ducklings keep up with their mother (%.1f m at most)" % farthest)


func owl_keeps_hours() -> void:
	var night = visitors.night
	if not night.owl:
		print("SKIP  the owl's model is not installed")
		return
	var seen_by_day := 0
	var seen_by_night := 0
	var leap := 0.0
	var last: Vector3 = night.owl.position
	var hour := 4.0
	while hour < 30.0:
		hour += 0.004
		step(hour)
		leap = maxf(leap, night.owl.position.distance_to(last))
		last = night.owl.position
		var clock := fposmod(hour, 24.0)
		if clock > 8.0 and clock < 18.0 and night.owl.visible:
			seen_by_day += 1
		if (clock > 21.0 or clock < 4.0) and night.owl.visible:
			seen_by_night += 1
	check(seen_by_day == 0, "no owl by day (%d frames)" % seen_by_day)
	check(seen_by_night > 1000, "the owl is out at night (%d frames)" % seen_by_night)
	check(leap < 0.45, "it flies home, it does not vanish (%.2f m a frame)" % leap)


## What the whole valley stops for: the eagle fishing, the salmon at the falls, two billies on the
## brow, and a wolf that comes too close to the bear.
func big_moments() -> void:
	var ridge = visitors.ecology.ridge
	var run = visitors.ecology.salmon
	var crag = world.crag
	ridge.next_hunt = ridge.last
	var phases := {}
	var lowest := INF
	var buried := 0
	var fastest := 0.0
	var ducked := false
	var last: Vector3 = ridge.birds[0].body.position
	for i in int(60.0 / STEP):
		step(13.0)
		var at: Vector3 = ridge.birds[0].body.position
		if ridge.hunt != "":
			phases[ridge.hunt] = true
			lowest = minf(lowest, at.y)
			buried += int(at.y < maxf(0.0, world.terrain.height_at(at.x, at.z)) + 0.05)
			fastest = maxf(fastest, at.distance_to(last) / STEP)
			ducked = ducked or visitors.ecology.understory.residents.any(func(small): return small.mode == "flee")
		last = at
	check(phases.has("stoop") and phases.has("lift") and lowest < 0.6, "the eagle drops to the pond and climbs out again %s" % [phases.keys()])
	check(buried == 0 and fastest < 24.0, "it flies over the ground, not through it (%d frames, %.0f m/s)" % [buried, fastest])
	check(ducked, "the rabbits run when it comes over")
	run.next_rush = run.swim_clock
	var before: int = run.high_leaps
	for i in int(45.0 / STEP):
		step(13.0)
	check(run.high_leaps - before >= 4, "the salmon throw themselves at the falls (%d leaps)" % (run.high_leaps - before))
	crag.next_quarrel = 0.0
	var knocks: int = crag.knocks
	var through := INF
	# Within a minute as a rule. Now and then one of them is far over on the other side.
	for i in int(480.0 / STEP):
		step(13.0)
		if crag.herd[0].mode == "butt" and crag.herd[3].mode == "butt":
			through = minf(through, crag.herd[0].at.distance_to(crag.herd[3].at) / (crag.herd[0].size + crag.herd[3].size))
		if crag.knocks - knocks >= 2 and crag.duel <= 0.0:
			break
	check(crag.knocks - knocks >= 2, "two billies settle it with their heads (%d blows)" % (crag.knocks - knocks))
	check(through > 0.85, "and neither goes through the other (%.2f body lengths)" % through)
	stand_off()


## The open place that everybody else is farthest from.
func clearing(bear) -> Vector2:
	var best := Vector2.ZERO
	var widest := -INF
	for place: Vector2 in [Vector2(12.5, 0.5), Vector2(8.5, 7.0), Vector2(1.5, 8.2), Vector2(14.5, -2.5), Vector2(-7.0, 8.0)]:
		var gap := INF
		for other in bear.others:
			gap = minf(gap, other.at.distance_to(place))
		if gap > widest:
			widest = gap
			best = place
	return best


## Where a wolf can stand so that nothing and nobody is between it and the bear.
func open_side(bear, wolf) -> Vector2:
	for k in 16:
		var way := Vector2(6.2, 0.0).rotated(TAU * k / 16.0 + 0.24)
		var there: Vector2 = bear.at + way
		if not visitors.valley.land.fits(there, 0.8) or not visitors.valley.land.clear_line(bear.at, there, 0.8):
			continue
		var free := true
		for other in bear.others:
			free = free and (other == wolf or Geometry2D.get_closest_point_to_segment(other.at, bear.at, there).distance_to(other.at) > 2.8)
		if free:
			return way
	return Vector2(6.0, 1.5)


func stand_off() -> void:
	var night = visitors.night
	if night == null or not night.minds.has("Wolf"):
		print("SKIP  the wolf's model is not installed")
		return
	var bear = visitors.minds["Bear"]
	var wolf = night.minds["Wolf"]
	var hour := 20.35
	var rose := false
	var charged := false
	var closest := INF
	for i in int(90.0 / STEP):
		if i == 20:
			bear.life.place(clearing(bear.life), 0.0)
			bear.start("idle", 30.0)
			bear.next_quarrel = 0.0
		step(hour)
		if visitors.valley.about(wolf.life) and i > 20 and i < int(30.0 / STEP) and bear.action != "face off":
			# Bring them within sight of each other, on open ground with nobody else in between.
			wolf.life.place(bear.life.at + open_side(bear.life, wolf.life), 0.0)
			# One that stands its ground. Most of them think better of it when the bear gets up.
			wolf.start("idle", 12.0)
		if bear.action == "face off":
			rose = rose or bear.life.height > 0.8
			charged = charged or bear.life.speed > 2.0
			closest = minf(closest, gap(bear.life, wolf.life))
	check(rose, "the bear stands up to a wolf that comes too close")
	check(charged and closest > 0.0, "it charges, and pulls up short (%.1f m between them)" % closest)

