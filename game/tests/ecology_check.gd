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
	var desktop := Preview.new()
	root.add_child(desktop)
	var store := Store.new("user://habitats-%d" % Time.get_ticks_usec())
	desktop.add_screen(Rect2i(0,0,960,540),store)
	var main = desktop.primary
	var world = main.world
	var w = main.visitors
	w.session_seed = 534
	var before: int = store.revision
	desktop.apply_lighting("day")
	main.preview_day(60)
	var eco = w.ecology
	check(eco.ridge.birds[1].body.visible and not eco.ridge.herd[0].body.visible,"early songbirds before the ridge herd")
	main.preview_day(90)
	check(eco.understory.visible and not eco.salmon.visible,"foraging before the pond fills")
	main.preview_day(110)
	check(eco.salmon.visible and eco.shore.ducks.is_empty(),"school before the ducks")
	main.preview_day(130)
	check(eco.shore.ducks.size()==(2 if ResourceLoader.exists(eco.shore.ROOT+"ducks.glb") else 0),"ducks honor the local pack")
	check(is_instance_valid(eco.shore.squirrel)==ResourceLoader.exists(eco.shore.ROOT+"squirrel.glb"),"squirrel honors the local pack")
	check(is_instance_valid(eco.shore.turtle)==ResourceLoader.exists(eco.shore.ROOT+"turtle.glb"),"turtle honors the local pack")
	main.preview_day(180)
	check(eco.ridge.herd.size()==3 and eco.ridge.herd[1].body.visible,"three mountain goats")
	main.preview_day(299)
	check(not eco.encounter.elk,"elk waits for day 300")
	main.preview_day(365)
	var encounter = eco.encounter
	var migration = eco.salmon
	check(encounter.elk.visible and encounter.elk.size>w.buck.size and w.buck.size>w.doe.size,"size order across the three deer rigs")
	var size: float = w.near_frog.frog.scale.x
	check(size<0.45 and w.far_frog.frog.scale.x<size and main.nest.scale.x<0.6 and Swimmer.LENGTH<1.2,"small pond residents and nesting pair stay in proportion")
	var dew := false
	var frosted := false
	var school := false
	var relay := false
	var den := false
	var fled := false
	var first_herd_position := Vector3.INF
	var followed := false
	var dry := true
	var continuous := true
	var returned := false
	var previous := Vector3.INF
	var seen_fry := false
	var on_time := true
	var first_spawn := INF
	var warmup_ok := true
	var flyaway := false
	var start: float = world.time
	for i in 1340:
		var t := i*0.1
		world.time = start+t
		world.lighting.sample(13.+10.*smoothstep(32.,45.,t)-10.*smoothstep(95.,98.,t))
		world.sync_sky()
		world.weather.mode = "clear" if t<100 else ("snow" if t<110 else ("storm" if t<123 else "clear"))
		world.weather.update(world.time)
		w.sample(world.time)
		if i==60:
			var before_probe: float = encounter.started
			world.lighting.sample(0.)
			w.sample(world.time,true)
			warmup_ok = encounter.started == before_probe
			world.lighting.sample(13.)
			w.sample(world.time,true)
		school = school or migration.density>=3
		if migration.adults>0:
			first_spawn = minf(first_spawn,t)
		if migration.juveniles>0:
			seen_fry = true
			on_time = on_time and t-first_spawn>=migration.FRY_DELAY-0.15
		if w.night.wolf and w.night.wolf.visible:
			var p: Vector3 = w.night.wolf.position
			dry = dry and world.terrain.height_at(p.x,p.z)>0.12
			if previous!=Vector3.INF:
				continuous = continuous and previous.distance_to(p)<0.42
			previous = p
			followed = followed or w.night.wolf.following
			relay = relay or (encounter.fleeing.size()==2 and encounter.fleeing[1].delay>encounter.fleeing[0].delay)
			if relay and first_herd_position==Vector3.INF:
				first_herd_position = w.doe.position
		if first_herd_position!=Vector3.INF:
			fled = fled or encounter.hidden or (
				not encounter.fleeing.is_empty() and w.doe.position.distance_to(first_herd_position)>1.6)
		if t>98. and t<109.:
			var wolf: Node3D = w.night.wolf
			var cleared := not wolf or not wolf.visible or minf(
				w.doe.position.distance_to(wolf.position),w.buck.position.distance_to(wolf.position))>3.0
			returned = returned or (cleared and encounter.fleeing.is_empty() and w.buck.visible and w.doe.visible)
			frosted = frosted or world.weather.tracks.size()>3
		if t>116. and t<123.:
			den = den or (not eco.understory.residents[0].body.visible and not eco.understory.residents[1].body.visible)
			flyaway = flyaway or (main.nest.shelter>=1. and not eco.ridge.birds[1].body.visible)
			dew = dew or (world.get_node("Lake").material_override.get_shader_parameter("rainfall")>0.9)
	check(warmup_ok,"shader warmup never starts a chase")
	check(school and migration.misses>0 and migration.adults>0,"migrants gather, miss jumps and reach spawning pools")
	check(seen_fry and on_time,"juveniles follow successful spawns with a delay")
	check(migration.spawned.size()<=12,"cohort history stays bounded")
	if w.night.wolf:
		check(relay and fled and returned,"deer alert in sequence, retreat and return after dawn")
		check(dry and continuous and followed,"wolf follows a detected animal over dry ground without teleporting")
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
