extends SceneTree
## Follow actual actors through a fishing run, an alert and a year boundary.
const Store := preload("res://save_store.gd")
const Brook := preload("res://world/ecology/brook.gd")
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
	preload("res://world/wildlife/visitors.gd").fixed_seed = 0
	var desktop := Preview.new()
	root.add_child(desktop)
	var store := Store.new("user://year-%d" % Time.get_ticks_usec())
	desktop.add_screen(Rect2i(0,0,960,540),store)
	var main = desktop.primary
	var world = main.world
	var w = main.visitors
	var revision: int = store.revision
	desktop.apply_lighting("day")
	main.preview_day(1)
	check(main.habitats.glades.is_empty() and world.meadow_cover(1)>0.,"grass before the permanent wildflowers")
	main.preview_day(7)
	var bed = main.habitats.glades[0]
	check(bed.stage==1 and bed.visible,"new sprouts on the seventh active day")
	main.preview_day(14)
	check(bed.stage==4 and not bed.pollinated,"blossoms precede resident pollinators")
	main.preview_day(30)
	check(main.habitats.glades.size()==2,"second permanent glade")
	main.preview_day(45)
	check(bed.pollinated and main.habitats.glades[1].pollinated,"butterfly and bee habitat")
	main.preview_day(129)
	var eco = w.ecology
	var year = eco.year
	check(not year.lilies.visible,"lily beds gated")
	main.preview_day(130)
	check(year.lilies.visible and year.lilies.get_child_count()==6,"shoreline lilies")
	main.preview_day(319)
	check(not w.bodies.has("Calf") and not eco.shore.brood,"no family groups before day 320")
	main.preview_day(320)
	check(w.bodies["Calf"].visible and w.bodies["Calf"].size<w.bodies["Elk"].size,"elk calf stays smaller than its parent")
	if not eco.shore.ducks.is_empty():
		world.time += 0.05
		w.sample(world.time)
		var brood = eco.shore.brood.chicks
		check(brood.size()==4 and brood[0].at.distance_to(eco.shore.mallards[1].point)<1.6,"ducklings start beside the hen")
	main.preview_day(339)
	check(year.flock.is_empty(),"seasonal flight gated")
	main.preview_day(340)
	check(year.flock.size()==11 and not year.migrating,"seasonal birds wait for favorable conditions")
	main.preview_day(365)
	var migration = eco.salmon
	var caught := -1
	var airborne := false
	var landing := {}
	var clear_ground := true
	var max_motion := 0.0
	var retired := false
	var climbed := false
	var alarm := false
	var start: float = world.time
	for i in 6000:
		var t := i*0.05
		world.time = start+t
		world.weather.update(world.time)
		w.sample(world.time)
		if caught<0 and w.minds["Bear"].action not in ["fish","idle"]:
			# It would come to this by itself in a while. The test cannot wait that long.
			w.minds["Bear"].start("fish")
		airborne = airborne or (year.migrating and year.flock[0].body.visible)
		for child in [w.bodies["Calf"],w.fawn]:
			if child.visible:
				var p: Vector3 = child.position
				clear_ground = clear_ground and world.terrain.height_at(p.x,p.z)>0.0
				if landing.has(child):
					# Over the ground. At play they bounce as well.
					max_motion = maxf(max_motion,Vector2(p.x-landing[child].x,p.z-landing[child].z).length())
				landing[child] = p
			else:
				landing.erase(child)
		if caught<0 and w.bear.school.pass_by.hooked:
			caught = w.bear.school.pass_by.selected
		if caught>=0:
			retired = migration.prey_position(caught)==Vector3.INF
		alarm = alarm or (w.bear.school.splash>0.1 and eco.shore.frightened>0.1)
		for fish in migration.fish:
			if fish.visible and fish.position.y>1.2:
				climbed = climbed or fish.skin.get_shader_parameter("waterline")>0.51
	check(airborne,"rested migrants depart in fair weather")
	check(clear_ground and max_motion<0.29,"juveniles stay dry with continuous steps (%.3f m)" % max_motion)
	check(alarm and caught>=0 and retired,"paw contact startles the pond and the captured fish never spawns")
	check(climbed,"air and water shading follows the elevation of the current pool")
	check(migration.adults>0 and migration.misses>0 and migration.spawned.size()<=12,"successful and failed leaps remain distinct and bounded")
	var joined := true
	for i in range(1,Brook.STEPS):
		joined = joined and Brook.channel(i-1,1.).is_equal_approx(Brook.channel(i,0.))
	check(joined,"resting pools share endpoints")
	main.preview_day(364)
	desktop.apply_lighting("night")
	world.weather.mode = "clear"
	world.time += 0.1
	world.weather.update(world.time)
	w.sample(world.time)
	check(year.aurora==0. and not year.stag,"no legendary encounter before the first year")
	main.preview_day(365)
	var crossed := false
	for i in 500:
		world.time += 0.05
		world.weather.update(world.time)
		w.sample(world.time)
		# A wolf that comes close cuts the visit short.
		crossed = year.stag != null and year.stag.visible and year.aurora>0.99 and year.lake.get_shader_parameter("aurora")>0.99
		if crossed and i>240:
			break
	check(crossed,"white stag, sky and pond reflect the same clear night")
	main.preview_day(400)
	check(main.habitats.glades.size()==5 and year.season!=0,"post-year flower beds and changing flight season")
	if w.night.owl:
		var plumage: ShaderMaterial = w.night.owl.get_meta("plumage")
		check(plumage.get_shader_parameter("snowy"),"snowy owl at day 400")
		main.preview_day(401)
		check(not plumage.get_shader_parameter("snowy"),"usual plumage returns after the rare visit")
	main.preview_day(0)
	check(not year.stag.visible and not (w.bodies.has("Calf") and w.bodies["Calf"].is_visible_in_tree()) and year.aurora==0. and year.sky.get_shader_parameter("aurora")==0.,"earlier days clear the sky and family groups")
	main.preview_day(-1)
	check(store.revision==revision and main.grove.active_days()==0,"all milestone previews leave the save alone")
	quit(1 if failures else 0)
