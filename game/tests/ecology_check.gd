extends SceneTree
## Run the real habitat coordinator at a controlled clock, including the
## headless case where the local GLBs have not been installed.
const Store := preload("res://save_store.gd")
const Swimmer := preload("res://world/wildlife/swimmer.gd")
var failures := 0


class Preview extends "res://desktop.gd":
	func _ready() -> void:
		set_process(false)


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, label: String) -> void:
	print("PASS  " if ok else "FAIL  ",label)
	if not ok:
		failures += 1


func run() -> void:
	preload("res://world/wildlife/visitors.gd").fixed_seed = 534
	var desktop := Preview.new()
	root.add_child(desktop)
	var store := Store.new("user://habitats-%d" % Time.get_ticks_usec())
	desktop.add_screen(Rect2i(0,0,960,540),store)
	var main = desktop.primary
	var world = main.world
	var w = main.visitors
	var before: int = store.revision
	desktop.apply_lighting("day")
	main.preview_day(60)
	var eco = w.ecology
	var herd = world.crag.herd
	check(eco.ridge.birds[1].body.visible and not herd[0].body.visible,"early songbirds before the mountain goats")
	main.preview_day(90)
	check(eco.understory.visible and not eco.salmon.visible,"foraging before the pond fills")
	main.preview_day(110)
	check(eco.salmon.visible and eco.shore.ducks.is_empty(),"school before the ducks")
	main.preview_day(130)
	check(eco.shore.ducks.size()==2 and eco.shore.ducks.all(func(duck): return duck.visible),"a drake and a hen on the pond")
	check(is_instance_valid(eco.shore.squirrel)==ResourceLoader.exists(eco.shore.ROOT+"squirrel.glb"),"squirrel honors the local pack")
	check(is_instance_valid(eco.shore.turtle)==ResourceLoader.exists(eco.shore.ROOT+"turtle.glb"),"turtle honors the local pack")
	main.preview_day(180)
	check(herd.size()==4 and herd.all(func(goat): return goat.body.visible),"four mountain goats")
	main.preview_day(299)
	check(not w.bodies.has("Elk"),"elk waits for day 300")
	main.preview_day(365)
	var migration = eco.salmon
	var elk = w.bodies["Elk"]
	check(elk.visible and elk.size>w.buck.size and w.buck.size>w.doe.size,"size order across the three deer rigs")
	var size: float = w.near_frog.frog.scale.x
	check(size<0.5 and w.far_frog.frog.scale.x<size and main.nest.scale.x<0.6 and Swimmer.LENGTH<1.2,"small pond residents and nesting pair stay in proportion")
	var dew := false
	var frosted := false
	var school := false
	var den := false
	var seen_fry := false
	var on_time := true
	var first_spawn := INF
	var warmup_ok := true
	var flyaway := false
	var start: float = world.time
	# Forty seconds of plain day first. The salmon take their time.
	for i in 1740:
		var t := i*0.1-40.
		world.time = start+t+40.
		world.lighting.sample(13.+10.*smoothstep(32.,45.,t)-10.*smoothstep(95.,98.,t))
		world.sync_sky()
		world.weather.mode = "clear" if t<100 else ("snow" if t<110 else ("storm" if t<123 else "clear"))
		world.weather.update(world.time)
		w.sample(world.time)
		if i==60:
			var before_probe: Vector2 = w.minds["Doe"].life.at
			var hour_before: float = w.valley.hour
			world.lighting.sample(0.)
			w.sample(world.time,true)
			warmup_ok = w.minds["Doe"].life.at == before_probe and w.valley.hour == hour_before
			world.lighting.sample(13.)
			w.sample(world.time,true)
		# Four of them within a couple of meters, wherever in the pond they feed.
		school = school or migration.population.any(func(one): return migration.population.filter(func(other): return other.at.distance_to(one.at)<2.4).size()>=4)
		if migration.adults>0:
			first_spawn = minf(first_spawn,t)
		if migration.juveniles>0:
			seen_fry = true
			on_time = on_time and t-first_spawn>=migration.FRY_DELAY-0.15
		if t>98. and t<109.:
			frosted = frosted or world.weather.tracks.size()>3
		if t>116. and t<123.:
			den = den or (not eco.understory.residents[0].body.visible and not eco.understory.residents[1].body.visible)
			flyaway = flyaway or (main.nest.shelter>=1. and not eco.ridge.birds[1].body.visible)
			dew = dew or (world.get_node("Lake").material_override.get_shader_parameter("rainfall")>0.9)
	check(warmup_ok,"shader warmup never moves an animal or its clock")
	check(school and migration.misses>0 and migration.adults>0,"migrants gather, miss jumps and reach spawning pools (%s, %d, %d)" % [school,migration.misses,migration.adults])
	check(seen_fry and on_time,"juveniles follow successful spawns with a delay")
	check(migration.spawned.size()<=12,"cohort history stays bounded")
	check(frosted,"snow keeps hoof and paw marks")
	check(den and flyaway and dew,"storm sends animals to cover and increases pond ripples")
	var total: int = eco.get_child_count()
	main.preview_day(0)
	check(not eco.visible and not w.visible and world.weather.tracks.is_empty(),"dry day clears all animals and tracks")
	main.preview_day(365)
	check(eco.get_child_count()==total and migration.spawned.is_empty(),"restoring a preview never duplicates habitats or fry")
	main.preview_day(-1)
	check(store.revision==before and main.grove.active_days()==0,"wildlife and weather previews leave progress intact")
	quit(1 if failures else 0)
