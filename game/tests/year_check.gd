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
	var desktop := Preview.new()
	root.add_child(desktop)
	var store := Store.new("user://year-%d" % Time.get_ticks_usec())
	desktop.add_screen(Rect2i(0,0,960,540),store)
	var main = desktop.primary
	var world = main.world
	var w = main.visitors
	w.session_seed = 0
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
	check(not year.calf and year.young.is_empty(),"no family groups before day 320")
	main.preview_day(320)
	check(year.calf.visible and year.calf.size<eco.encounter.elk.size,"elk calf stays smaller than its parent")
	if not eco.shore.ducks.is_empty():
		check(year.young.size()==3 and year.young[0].position.distance_to(eco.shore.ducks[1].position)<1.,"ducklings start beside the hen")
	main.preview_day(339)
	check(year.flock.is_empty(),"seasonal flight gated")
	main.preview_day(340)
	check(year.flock.size()==9 and not year.migrating,"seasonal birds wait for favorable conditions")
	main.preview_day(365)
	var migration = eco.salmon
	var caught := -1
	var airborne := false
	var landing := {}
	var refuge := {}
	var fawn_retreat := false
	var fawn_cue := Vector3.INF
	var fawn_start := Vector3.ZERO
	var clear_ground := true
	var max_motion := 0.0
	var retired := false
	var climbed := false
	var alarm := false
	var approach := false
	var fled := false
	var scared := false
	var muzzle := false
	var clear_exit := true
	var rejoined := false
	var ridge_gap := INF
	var alert_time := -1.0
	var alert_position := Vector3.ZERO
	var moved_after_alert := false
	var start: float = world.time
	for i in 3600:
		var t := i*0.05
		world.time = start+t
		world.weather.update(world.time)
		w.sample(world.time)
		var herd = eco.ridge.herd
		if herd[0].body.visible and herd[1].body.visible:
			ridge_gap = minf(ridge_gap,herd[1].body.position.distance_to(herd[0].body.position))
		airborne = airborne or (year.migrating and year.flock[0].body.visible)
		for child in [year.calf,year.fawn]:
			if child.visible:
				var p: Vector3 = child.position
				clear_ground = clear_ground and world.terrain.height_at(p.x,p.z)>0.0
				if landing.has(child):
					max_motion = maxf(max_motion,p.distance_to(landing[child]))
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
		if w.night.wolf:
			var wolf = w.night.wolf
			if year.fawn.visible and year.fawn.trail.bolt and wolf.visible:
				if fawn_cue==Vector3.INF:
					fawn_cue = wolf.position
					fawn_start = year.fawn.position
				if year.fawn.position.distance_to(fawn_cue)>fawn_start.distance_to(fawn_cue)+1.3:
					fawn_retreat = true
			else:
				fawn_cue = Vector3.INF
			approach = approach or (wolf.visible and not eco.encounter.fleeing.is_empty())
			if approach and alert_time < 0.:
				alert_time = t
				alert_position = wolf.position
			if approach and t-alert_time<2.2 and wolf.visible:
				moved_after_alert = moved_after_alert or wolf.position.distance_to(alert_position)>0.3
			if not eco.encounter.fleeing.is_empty():
				for actor in eco.encounter.cover:
					refuge[actor] = eco.encounter.cover[actor]
			fled = fled or (approach and eco.encounter.fleeing.is_empty() and not refuge.is_empty())
			if wolf.visible:
				var point := Vector2(wolf.position.x,wolf.position.z)
				muzzle = muzzle or (approach and point.distance_to(eco.encounter.scent)<0.78)
				scared = scared or eco.understory.residents[0].fear>0.
			if fled and w.doe.visible and w.buck.visible and not rejoined and refuge.has(w.doe):
				rejoined = true
				for deer in [w.buck,w.doe]:
					var target: Vector3 = refuge[deer]
					clear_exit = clear_exit and Vector2(deer.position.x,deer.position.z).distance_to(Vector2(target.x,target.y))<0.48
					clear_exit = clear_exit and (not wolf.visible or deer.position.distance_to(wolf.position)>3.0)
	check(airborne,"rested migrants depart in fair weather")
	check(clear_ground and max_motion<0.29,"juveniles stay dry with continuous steps (%.3f m)" % max_motion)
	check(alarm and caught>=0 and retired,"paw contact startles the pond and the captured fish never spawns")
	check(climbed,"air and water shading follows the elevation of the current pool")
	check(migration.adults>0 and migration.misses>0 and migration.spawned.size()<=12,"successful and failed leaps remain distinct and bounded")
	var joined := true
	for i in range(1,Brook.STEPS):
		joined = joined and Brook.channel(i-1,1.).is_equal_approx(Brook.channel(i,0.))
	check(joined,"resting pools share endpoints")
	check(ridge_gap>1.24 and ridge_gap<INF,"kid stays clear of the adult through grazing and turns")
	if w.night.wolf:
		check(fawn_retreat,"fawn gains distance from the spot where it noticed the wolf")
		check(approach and fled and muzzle,"daytime wolf reaches an actual vacated grazing stop")
		check(moved_after_alert,"wolf steps forward as the alerted deer turn away")
		check(scared and clear_exit,"rabbit reacts to danger and deer resume clear of the wolf")
		check(rejoined,"deer resume from the refuge they chose")
	main.preview_day(364)
	desktop.apply_lighting("night")
	world.time += 0.1
	w.sample(world.time)
	check(year.aurora==0. and not year.stag,"no legendary encounter before the first year")
	main.preview_day(365)
	for i in 300:
		world.time += 0.05
		w.sample(world.time)
	check(year.stag.visible and year.aurora>0.99 and year.lake.get_shader_parameter("aurora")>0.99,"white stag, sky and pond reflect the same clear night")
	main.preview_day(400)
	check(main.habitats.glades.size()==5 and year.season!=0,"post-year flower beds and changing flight season")
	if w.night.owl:
		var plumage: ShaderMaterial = w.night.owl.get_meta("plumage")
		check(plumage.get_shader_parameter("snowy"),"snowy owl at day 400")
		main.preview_day(401)
		check(not plumage.get_shader_parameter("snowy"),"usual plumage returns after the rare visit")
	main.preview_day(0)
	check(not year.stag.visible and not year.calf.visible and year.aurora==0. and year.sky.get_shader_parameter("aurora")==0.,"earlier days clear the sky and family groups")
	main.preview_day(-1)
	check(store.revision==revision and main.grove.active_days()==0,"all milestone previews leave the save alone")
	quit(1 if failures else 0)
