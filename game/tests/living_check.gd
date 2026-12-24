extends SceneTree
## Run with an isolated store. Drive the same actors and journal as a wallpaper.
const Main := preload("res://main.tscn")
const Store := preload("res://save_store.gd")
const Needs := preload("res://world/wildlife/needs.gd")
const Grove := preload("res://grove.gd")
const Practice := preload("res://practice.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, title: String) -> void:
	print("PASS  " if ok else "FAIL  ",title)
	if not ok:
		failures += 1


func run() -> void:
	var name := "user://life-%d" % Time.get_ticks_usec()
	var main = Main.instantiate()
	main.store = Store.new(name)
	var v = main.visitors
	v.session_seed = 0
	root.add_child(main)
	var world = main.world
	world.lighting.select("day",0.)
	world.sync_sky()
	world.weather.mode = "clear"
	main.advance(1)
	var revision: int = main.store.revision
	main.preview_day(365)
	main.save_sightings(Grove.Wildlife.ENTRIES.keys())
	check(main.store.revision==revision and main.grove.sightings.is_empty(),"preview does not credit wildlife")
	main.preview_day(-1)
	main.save_sightings(["catch","family","stag"])
	check(main.grove.sightings.is_empty(),"locked habitats cannot award sightings")
	main.advance(4)
	check(main.grove.step()==5 and main.grove.discoveries().size()==1,"five different days finish the first habitat")
	var border = main.habitats.borders[main.grove.habitat()]
	check(border.stage==1 and border.visible,"first completed project leaves a bloom on the bank")
	main.extra_commit()
	check(main.grove.step()==5 and main.grove.discoveries().size()==1,"another commit today cannot advance the habitat")
	main.advance(1)
	check(border.stage==1 and main.grove.step()==1,"the flower stays while the new planting starts")
	main.advance(359)
	check(border.stage==border.flowers.roots.size(),"permanent flowers stay within the bank after a year")
	check(main.grove.sightings.is_empty(),"unlocking every species does not invent discoveries")
	var old = main.grove.journal().duplicate(true)
	old.erase("sightings")
	var legacy := Grove.new()
	Practice.advance(legacy,365)
	check(legacy.read_journal(JSON.parse_string(JSON.stringify(old))) and legacy.sightings.is_empty(),"earlier journal snapshots still load")
	var grown = main.habitats.borders.map(func(b):return b.stage)
	main.preview_day(0)
	check(main.habitats.borders.all(func(b):return not b.visible),"day zero has no earned flowers")
	main.preview_day(-1)
	check(grown==main.habitats.borders.map(func(b):return b.stage),"returning from preview restores the earned borders")
	var store = main.store
	main.world.paused = true
	main.save_sightings(["star"])
	main.world.paused = false
	check(main.grove.sightings.is_empty(),"a paused grove cannot earn a sighting")
	store.writable = false
	main.save_sightings(["snow"])
	store.writable = true
	check(main.grove.sightings.is_empty(),"read-only profiles do not accept observations")
	var max_visits := 0
	var sleeping := false
	var returned := false
	var rested := false
	var start: float = world.time
	var first_catch := -1.
	var last := Vector3.INF
	var jump := 0.
	var high := 0.
	var fawn_step := 0.
	var previous := Vector3.INF
	var seen := {}
	var others := 0.
	var catches := 0
	var last_catch := -INF
	for i in 14001:
		if i>7600 and returned and seen.has("drink"):
			break
		world.time = start+i*0.05
		world.weather.update(world.time)
		v.sample(world.time)
		main._process(0.05)
		var mind = v.minds["Bear"]
		if mind.action == "drink" or mind.action == "travel" or mind.action == "sit":
			others += 0.05
		if catches<2 and others>6. and mind.action in ["", "idle", "drink", "travel", "sit", "stand"]:
			# Straight back to the bank, so that the test need not wait for its appetite.
			mind.start("fish")
		if v.bear.school.pass_by.hooked and v.bear.school.pass_by.strike != last_catch:
			last_catch = v.bear.school.pass_by.strike
			catches += 1
			if first_catch<0.:
				first_catch = world.time
		sleeping = sleeping or (catches>=2 and mind.action=="rest")
		rested = rested or (sleeping and v.bear.fur.get_shader_parameter("sleeping")>0.96)
		returned = returned or (rested and v.bear.life.bed<0.05)
		seen[mind.action] = true
		var fawn = v.fawn
		if fawn and fawn.visible:
			if previous!=Vector3.INF:
				fawn_step = maxf(fawn_step,previous.distance_to(fawn.position))
			previous = fawn.position
		else:
			previous = Vector3.INF
		var climber = v.ecology.shore.climber
		if climber:
			max_visits = maxi(max_visits,climber.visits)
			high = maxf(high,climber.height)
			var at: Vector3 = climber.model.position
			if last!=Vector3.INF:
				jump = maxf(jump,at.distance_to(last))
			last = at
	check(first_catch>7. and main.grove.sightings.has("catch"),"actual salmon capture recorded")
	check(main.grove.sightings.has("family"),"visible doe and fawn observed together")
	check(fawn_step>0. and fawn_step<0.4,"fawn keeps its footing when the herd turns (max step %.3f)" % fawn_step)
	check(seen.has("fish") and seen.has("rest") and seen.has("drink"),"the bear fishes, rests and drinks (%s)" % ", ".join(seen.keys()))
	check(sleeping and rested and returned,"two catches lead to a shaded nap and recovery in fixed daylight")
	if v.ecology.shore.squirrel:
		check(max_visits>1 and high>v.ecology.shore.climber.PERCH-0.01,"squirrel makes repeated trips up to its hollow (%d)" % max_visits)
		check(jump<0.30,"squirrel stays in contact through transitions (max step %.3f)" % jump)
	world.lighting.select("night",world.time)
	world.sync_sky()
	for i in 4801:
		world.time += 0.05
		world.sync_sky()
		world.weather.update(world.time)
		v.sample(world.time)
		main._process(0.05)
	check(main.grove.sightings.has("star"),"night sky records a visible meteor")
	check(main.grove.sightings.has("stag"),"clear night records the rare stag")
	if v.night.owl:
		check(main.grove.sightings.has("owl"),"owl hunt credited on the swoop")
	if v.night.wolf:
		check(main.grove.sightings.has("wolf"),"moving wolf observed")
	world.weather.mode = "snow"
	for i in 25:
		world.time += 0.1
		world.weather.update(world.time)
		main._process(0.1)
	check(main.grove.sightings.has("snow"),"snow must settle before the first snow entry")
	revision = store.revision
	main.save_sightings(main.grove.sightings.keys())
	check(store.revision==revision,"repeat events never rewrite a first date")
	var saved = Store.new(name).restore()
	check(saved.sightings==main.grove.sightings and saved.active_days()==365,"sightings survive restart without changing days")
	main.panel.open_journal()
	main.panel.open_wildlife()
	check(main.panel.sheet_name=="wildlife" and main.panel.sheet.visible,"journal opens from the controls")
	main.panel.close_sheet()
	test_needs()
	quit(1 if failures else 0)


func test_needs() -> void:
	var a := Needs.new("Bear",0)
	a.review(0.,Vector2.ZERO,true,false,0.,1.,0.,0.,Vector2.INF,1.)
	check(a.action=="feed","a hungry animal responds to concentrated fish")
	a.catch_fish(8.)
	a.catch_fish(8.)
	check(a.catches==1,"a held salmon is one meal across multiple frames")
	a.catch_fish(45.)
	check(a.action=="rest" and a.catches==2,"two different fish satisfy the bear")
	var b := Needs.new("Doe",2)
	b.review(0.,Vector2.ZERO,true,false,1.,1.,0.,0.)
	check(b.action=="shelter","danger overrides feeding")
	b.thirst = 1.
	b.water = Vector2(11.,0.)
	for i in 12:
		b.review(i*0.5,Vector2.ZERO,true,false,0.,1.,0.,0.)
	check(b.action=="drink" and b.destination()==b.water,"a thirsty animal chooses the pond")
	for i in range(12,24):
		b.review(i*0.5,b.water,false,true,0.,1.,0.,0.,Vector2(24.,1.))
	check(b.action=="follow" and b.thirst<0.25,"after drinking the companion becomes the priority")
	for i in range(24,38):
		b.review(i*0.5,b.water,false,false,0.,0.3,0.,1.)
	check(b.action=="sun","cold changes the choice of habitat")
