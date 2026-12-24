extends SceneTree

const World := preload("res://world/world.tscn")
const Ridge := preload("res://world/ecology/ridge.gd")
const Nest := preload("res://world/nest/nesting.gd")
const Habitats := preload("res://world/habitats/habitats.gd")

var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  ",label)
	else:
		failures += 1
		push_error(label)


func run() -> void:
	var world := World.instantiate()
	root.add_child(world)
	world.paused = true
	world.lighting.sample(13.0)
	var ridge := Ridge.new()
	world.add_child(ridge)
	ridge.setup(world.terrain,41)
	var crag = world.crag
	crag.populate(41)
	var goat_cells := {}
	var ledges := {}
	var flight_cells := {}
	var clearance := true
	for i in 900:
		ridge.sample(i*0.06,272,0.9,0.2,0.0)
		var eagle := ridge.air_threat()
		crag.sample(i*0.06,272,eagle,0.0,13.0,false)
		for goat in crag.herd:
			goat_cells[Vector2i(Vector2(goat.at.x,goat.at.z)*2.0)] = true
			if crag.places[goat.here].shelf:
				ledges[goat.here] = true
		flight_cells[Vector2i(Vector2(eagle.x,eagle.z))] = true
		clearance = clearance and eagle.y >= world.terrain.height_at(eagle.x,eagle.z)+0.37
	check(goat_cells.size()>20 and ledges.size()>2,"goats range over the mountain and its ledges (%d cells, %d ledges)" % [goat_cells.size(),ledges.size()])
	check(flight_cells.size()>20 and clearance,"the eagle explores terrain with clearance")
	for i in range(900,1150):
		ridge.sample(i*0.06,272,0.9,0.9,1.0)
	check(not ridge.air_threat().is_finite(),"the eagle leaves exposed air in a storm")
	for seed in [0,13,137,904]:
		crag.rng.seed = seed
		crag.reset(0.0,13.0)
		var gap := INF
		var grazed := {}
		for i in 3000:
			var t := i*0.06
			crag.sample(t,272,Vector3.INF,0.81 if i>1800 and i<2280 else 0.0,13.0,false)
			var kid = crag.herd[1]
			for goat in crag.herd:
				if goat != kid and goat.leap<0.0 and kid.leap<0.0:
					gap = minf(gap,goat.at.distance_to(kid.at)/(goat.size+kid.size))
			grazed[Vector2i(Vector2(kid.at.x,kid.at.z)*2.0)] = true
		check(gap>0.45 and grazed.size()>7,"the kid keeps moving and nobody stands in it on seed %d (%.2f of their lengths)" % [seed,gap])

	var plots := Habitats.new()
	world.add_child(plots)
	plots.setup(world.terrain)
	var plot := plots.patches[0]
	plot.show_stage(5,0,"silent")
	var flowers := {}
	for i in 500:
		plot._process(0.06)
		if plot.mode == "drink":
			flowers[plot.blossom] = true
	check(flowers.size()>2,"the butterfly drinks from successive available blossoms")
	world.weather.rain = 1.0
	for i in 100:
		plot._process(0.06)
	check(plot.visible_guest and not plot.flying and plot.mode == "hide" and plot.visitor_at.y < plot.bloom_at(plot.roost).y-0.1,
		"the butterfly clings under the petals when rain arrives")
	world.weather.rain = 0.0

	var nest := Nest.new()
	nest.habitat = plots
	world.add_child(nest)
	nest.present(21,false)
	var weave := false
	for i in 290:
		nest.sample(i*0.06)
		weave = weave or (nest.parent_bird.twig.visible and nest.laid<1.0)
	check(weave and nest.limb.tiers[0].visible and nest.laid>=1.0,"parent carries a twig and adds one nest course")
	nest.present(35,false)
	var offering := false
	var fed := false
	var first_need: float = nest.young[0].need
	for i in 500:
		nest.sample(i*0.06)
		offering = offering or nest.parent_bird.meal.visible
		fed = fed or (offering and nest.young[0].need<first_need)
	check(offering and fed,"a hungry chick triggers foraging and receives food")
	nest.present(38,false)
	for i in 140:
		nest.sample(i*0.06,true)
	check(nest.young[0].state == "rest" and nest.young[1].state == "rest","fledglings wait for daylight")
	var solo := false
	var pair := false
	var dusk_at := 0
	for i in range(140,430):
		nest.sample(i*0.06)
		solo = solo or (nest.young[0].state == "follow" and nest.young[1].state == "rest")
		if solo and nest.young[0].at.distance_squared_to(nest.nest_spot(0))>0.5:
			dusk_at = i
			break
	var dusk_position: Vector3 = nest.young[0].at
	for i in range(dusk_at+1,dusk_at+110):
		nest.sample(i*0.06,true)
	check(dusk_at>0 and dusk_position.distance_to(nest.young[0].at)>0.6 and
		nest.young[0].state == "rest" and nest.young[1].state == "rest" and
		nest.parent.at.distance_to(nest.PERCH)<0.04,"an interrupted first flight returns the whole family to roost")
	for i in range(dusk_at+110,dusk_at+740):
		nest.sample(i*0.06)
		pair = pair or (nest.young[0].state == "follow" and nest.young[1].state == "follow")
	check(solo and pair and nest.young[0].state == "away",
		"fledglings gain confidence separately then follow the adult (%s, %s, %s / %s)" %
		[solo,pair,nest.young[0].state,nest.parent.state])
	if failures == 0:
		print("ridge, pollinator and nest behavior checks passed")
	quit(1 if failures else 0)
