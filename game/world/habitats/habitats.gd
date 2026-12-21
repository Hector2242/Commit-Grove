extends Node3D
## Showcase a few clusters at the near bank even when the ordinary flower simulation
## is full. A patch occupies the same spot for its lifetime. Visitors use screen
## pixels so their silhouettes remain legible with the wallpaper controls hidden.
const Patch := preload("res://world/habitats/patch.gd")
const BANKS := [Vector2(-8.0, 4.9), Vector2(9.75, 1.5), Vector2(2.9, 4.37)]
const VARIANT_COUNT := 4

var patches: Array[Patch] = []
var reduced_motion := false:
	set(value):
		reduced_motion = value
		for patch in patches:
			patch.still = value
			patch.queue_redraw()


func setup(terrain: Node) -> void:
	add_to_group("pausable")
	for zone in BANKS.size():
		var spot: Vector2 = BANKS[zone]
		var patch := Patch.new()
		patch.name = ["ButterflyBank", "BumblebeeSlope", "DragonflyBed"][zone]
		patch.zone = zone
		patch.anchor = Vector3(spot.x, terrain.height_at(spot.x, spot.y), spot.y)
		patch.still = reduced_motion
		add_child(patch)
		patches.append(patch)
	get_viewport().size_changed.connect(place_patches)
	place_patches()


func place_patches() -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	for patch in patches:
		patch.place(camera)


func set_paused(value: bool) -> void:
	for patch in patches:
		patch.set_process(not value)


func present(day: int, habitat: int, step: int, completions: Array, variants: Array, reaction: String) -> void:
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
		# A scout previews the upcoming discovery. Preserve the user's selection on
		# the completed bed; an explicit discovery replay can show another variant.
		if active and step < 5:
			variant = count % VARIANT_COUNT
		patch.show_stage(stage, variant, effect if target == zone else "silent")
