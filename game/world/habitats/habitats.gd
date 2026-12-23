extends Node3D
## Showcase a few clusters at the near bank even when the ordinary flower simulation
## is full. A patch occupies the same spot for its lifetime. Visitors use screen
## pixels so their silhouettes remain legible with the wallpaper controls hidden.
const Patch := preload("res://world/habitats/patch.gd")
const BANKS := [Vector2(-8.0, 4.9), Vector2(9.75, 1.5), Vector2(2.9, 4.37)]
const BORDERS := [Vector2(-9.46,5.25),Vector2(10.89,2.24),Vector2(1.52,4.97)]
const VARIANT_COUNT := 4

# Permanent wildflower beds grow alongside the player's five-day projects.
# Coordinates are ground positions. Stages continue past the first year.
const GLADES := [
	[7,0,Vector2(-10.46,2.32)], [30,1,Vector2(10.76,-4.12)],
	[370,2,Vector2(-11.82,-6.64)], [385,0,Vector2(5.85,-7.36)],
	[400,1,Vector2(-5.84,6.28)]]
var glades: Array[Patch] = []
var borders: Array[Patch] = []
var patches: Array[Patch] = []
var land: Node
var leader: Node3D
var reduced_motion := false:
	set(value):
		reduced_motion = value
		for patch in patches+glades+borders:
			patch.still = value
			patch.queue_redraw()


func setup(terrain: Node) -> void:
	land = terrain
	add_to_group("pausable")
	for zone in BANKS.size():
		var spot: Vector2 = BANKS[zone]
		var patch := Patch.new()
		patch.name = ["ButterflyBank", "BumblebeeSlope", "DragonflyBed"][zone]
		patch.zone = zone
		patch.anchor = Vector3(spot.x, terrain.height_at(spot.x, spot.y), spot.y)
		patch.still = reduced_motion
		if leader:
			patch.leader = leader.patches[zone]
		add_child(patch)
		patch.flowers.build(terrain, zone, patch.anchor)
		patches.append(patch)
		# Each completed project leaves a permanent bloom near the bed.
		# Reconstruct it from earned visits so previews need no save data.
		var border := Patch.new()
		spot = BORDERS[zone]
		border.zone = zone
		border.still = reduced_motion
		border.pollinated = false
		border.anchor = Vector3(spot.x,terrain.height_at(spot.x,spot.y),spot.y)
		add_child(border)
		border.flowers.build(terrain,zone,border.anchor,true)
		borders.append(border)
	get_viewport().size_changed.connect(place_patches)
	place_patches()


func place_patches() -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	for patch in patches+glades:
		patch.place(camera)


func set_paused(value: bool) -> void:
	for patch in patches+glades+borders:
		patch.set_process(not value)


func present(day: int, habitat: int, step: int, completions: Array, variants: Array, reaction: String) -> void:
	if reaction != "replay":
		grow_glades(day,reaction)
	place_patches()
	# Use an established resident for same-day pollination while a new site
	# is still sprouting. Before the first discovery, only a gust passes.
	var target := habitat
	var effect := reaction
	if reaction == "extra" and step < 5:
		effect = "wind"
		for offset in range(1, patches.size() + 1):
			var candidate := posmod(habitat - offset, patches.size())
			if completions[candidate] > 0:
				target = candidate
				effect = "extra"
				break
	for patch in patches:
		var zone := patch.zone
		var active := habitat == zone and day > 0
		var count: int = completions[zone]
		var stage := step if active else (5 if count > 0 else 0)
		var variant := maxi(0, count - 1) % VARIANT_COUNT
		if variants[zone] >= 0:
			variant = variants[zone] % VARIANT_COUNT
		if reaction != "replay":
			var border := borders[zone]
			var stems := mini(count,border.flowers.roots.size())
			var grow := reaction=="day" and stems>border.stage
			border.show_stage(stems,variant,"day" if grow else "silent")
		# A scout previews the upcoming discovery. Preserve the user's selection on
		# the completed bed; an explicit discovery replay can show another variant.
		if active and step < 5:
			variant = count % VARIANT_COUNT
		patch.show_stage(stage, variant, effect if target == zone else "silent")


func grow_glades(day: int, reaction: String) -> void:
	for i in GLADES.size():
		var age: int = day-GLADES[i][0]
		if age<0 and glades.size()<=i:
			break
		if glades.size()<=i:
			var bed := Patch.new()
			var p: Vector2 = GLADES[i][2]
			bed.zone = GLADES[i][1]
			bed.anchor = Vector3(p.x,land.height_at(p.x,p.y),p.y)
			bed.still = reduced_motion
			if leader and leader.glades.size() > i:
				bed.leader = leader.glades[i]
			add_child(bed)
			bed.flowers.build(land,bed.zone,bed.anchor)
			glades.append(bed)
		var plot := glades[i]
		plot.self_modulate.a = patches[0].self_modulate.a
		plot.pollinated = day>=45
		var stage := mini(5,1+floori(age*0.5)) if age>=0 else 0
		var color := (i+maxi(0,day-365)/15)%VARIANT_COUNT
		plot.show_stage(stage,color,"day" if reaction=="day" and stage!=plot.stage else "silent")
