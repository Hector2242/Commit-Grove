extends Node3D
## The lakeside world. Connects its parts and shows how far the grove has grown.
## main.gd calls show_growth() whenever days are earned or the species changes.

## Where the main tree stands, as world x and z. Its height comes from the terrain.
const TREE_SPOT := Vector2(8.6, -1.6)
## The waterfall drops from the cliff at this x position. tools/make_heightmap.gd cuts its notch here.
const FALLS_X := -8.6
## Historical sightline for seed placement. Keep this point fixed across changes to the splash.
const FALLS_SPOT := Vector2(-8.6, -13.4)
## The camera's position on the ground plane, as x and z. Must match the Camera node; scene_check tests it.
const CAMERA_SPOT := Vector2(0.0, 30.65)
## The direction the wind blows toward, as x and z: toward the lake and a little toward the viewer.
## Seeds and petals drift this way, and plants bend this way.
const WIND_DIRECTION := Vector2(-0.93, 0.36)
## 0 is still air. 1 is a fresh breeze.
const WIND_STRENGTH := 1.0
## Days until grass covers all the flat dry ground.
const DAYS_TO_FULL_MEADOW := 21

## The shared animation clock. Every animated shader reads it as the global "world_time".
var time := 0.0
var lighting := preload("res://world/sky/daylight.gd").new()
var follows_primary := false
var sky_revision := -1
## The species of the main tree. Its shape decides what the crown can hide.
var tree_species := "Oak"
var weather := preload("res://world/ecology/weather.gd").new()
var lanterns := preload("res://world/sky/lanterns.gd").new()
var swarm := preload("res://world/sky/swarm.gd").new()
var ripples := preload("res://world/water/ripples.gd").new()
var mirror := preload("res://world/water/mirror.gd").new()
var spray := preload("res://world/water/spray.gd").new()
var air := preload("res://world/ecology/air.gd").new()
## How much of the meadow is green on screen. It creeps toward the earned share.
var cover := 0.0
var cover_goal := 0.0
signal light_changed(daylight: float)
## Comes just before waves and grass jump to a new pattern in plain view.
signal starting_over
## Stops the clock and the petals, for repeatable captures or while the wallpaper is hidden.
var paused := false:
	set(value):
		if paused and not value and shader_time() > 900.0:
			rewind_clock()
		paused = value
		if is_inside_tree():
			get_tree().call_group("pausable", "set_paused", value)

@onready var terrain := $Terrain
@onready var garden_view := $Garden
var turf := preload("res://world/plants/turf.gd").new()
var reeds: MultiMeshInstance3D
var dragonflies := preload("res://world/ecology/dragonflies.gd").new()
var crag := preload("res://world/ecology/crag.gd").new()
## How far the clouds and their shadows have drifted, in shader units.
var cloud_travel := Vector2.ZERO
var clock_start := 0.0


func _ready() -> void:
	add_to_group("world")
	if not follows_primary:
		lighting.update(time)
	add_child(air)
	air.setup(terrain)
	add_child(weather)
	add_child(lanterns)
	lanterns.setup(terrain)
	add_child(swarm)
	swarm.setup(terrain)
	sync_sky()
	RenderingServer.global_shader_parameter_set("wind_direction", WIND_DIRECTION.normalized())
	RenderingServer.global_shader_parameter_set("wind_strength", WIND_STRENGTH)
	var lake: ShaderMaterial = $Lake.material_override
	lake.set_shader_parameter("ground_height", terrain.height_texture)
	lake.set_shader_parameter("ground_area", terrain.area_vector())
	add_child(ripples)
	lake.set_shader_parameter("ripples", ripples.picture.get_texture())
	lake.set_shader_parameter("ripple_area", ripples.area_vector())
	add_child(spray)
	add_child(preload("res://world/water/boil.gd").new())
	add_child(mirror)
	mirror.setup($Camera, $Sun)
	lake.set_shader_parameter("mirror", mirror.get_texture())
	lake.set_shader_parameter("reflecting", 1.0)
	for hidden in [$Lake, $Foam]:
		hidden.layers = mirror.HIDDEN
	$Forest.plant(terrain)
	$Rocks.place(terrain)
	add_child(preload("res://world/ecology/brook.gd").new())
	var outlet := preload("res://world/water/outlet.gd").new()
	add_child(outlet)
	outlet.build($Rocks)
	$Meadow.plant(terrain)
	add_child(turf)
	turf.plant(terrain)
	turf.layers = mirror.HIDDEN
	$Rocks.overgrow(terrain, turf)
	add_child(crag)
	crag.setup(terrain, $Rocks, turf)
	$Forest.cling(crag.ledges())
	add_child(dragonflies)
	dragonflies.setup(terrain, 3)
	reeds = preload("res://world/plants/reeds.gd").new()
	add_child(reeds)
	reeds.plant(terrain)
	for layer in $Meadow.get_children():
		layer.layers = mirror.HIDDEN
	garden_view.terrain = terrain


## Shows the grove after `days` earned days. `landed` lists the seeds that landed since the last call,
## and `animate` plays growth and seed flights instead of jumping straight to the result.
func show_growth(days: int, species: String, garden: RefCounted, landed: Array, animate: bool, same_grove := false) -> void:
	lanterns.earned = days
	tree_species = species
	cover_goal = meadow_cover(days)
	if not animate or cover_goal < cover:
		cover = cover_goal
	spread_cover()
	garden_view.show_garden(garden, species, landed, animate, same_grove)
	shed_leaves(species)


## Grown crowns let go of a leaf now and then, and of many in a gale.
func shed_leaves(species: String) -> void:
	var crowns: Array[Vector4] = []
	for tree in garden_view.trees.values():
		if tree.stage in ["young", "mature"] and tree.species != "Pine":
			var size: float = tree.scale.y
			crowns.append(Vector4(tree.position.x, tree.position.y + 5.0 * size, tree.position.z, 3.3 * size))
	var pink := species == "Cherry"
	air.show_crowns(crowns, Vector3(1.0, 0.80, 0.86) if pink else Vector3(0.66, 0.70, 0.27), Vector3(0.88, 0.50, 0.62) if pink else Vector3(0.33, 0.46, 0.17))


func spread_cover() -> void:
	terrain.material_override.set_shader_parameter("grass_cover", cover)
	$Meadow.show_cover(cover, cover < cover_goal)
	turf.show_cover(cover)
	reeds.visible = cover > 0.55
	crag.shelf_grass.visible = cover > 0.35
	$Rocks.green(cover)
	$Rocks.material.set_shader_parameter("grass_cover", cover)
	crag.stone_paint.set_shader_parameter("grass_cover", cover)


## 0 on day 0, rising to 1 when the meadow is full.
static func meadow_cover(days: int) -> float:
	return clampf(float(days) / DAYS_TO_FULL_MEADOW, 0.0, 1.0)


func sync_sky() -> void:
	if sky_revision != lighting.revision:
		lighting.apply($Sun, $Environment.environment)
		sky_revision = lighting.revision
		light_changed.emit(lighting.phase.x)
	# Fireflies sleep through the winter.
	lanterns.illuminate(time, (1.0 - lighting.phase.x) * (1.0 - smoothstep(0.15, 0.6, weather.cover)))
	swarm.show_swarm(1.0 - lighting.phase.x, lanterns.earned, 1.0 if weather.quiet else maxf(maxf(weather.rain, weather.cover), maxf(weather.snow, 0.8 * weather.storm)))


## The clock the shaders read. Graphics cards count in 32-bit floats, which after half a day can no
## longer tell one frame from the next, so it has to start over now and then. Waves and grass jump
## when it does. It waits for a moment when nobody is looking, or for four hours, and then the old
## picture melts into the new one.
func shader_time() -> float:
	return time - clock_start


func rewind_clock() -> void:
	clock_start = time
	cloud_travel = Vector2(fposmod(cloud_travel.x, 512.0), fposmod(cloud_travel.y, 512.0))
	RenderingServer.global_shader_parameter_set("bank_gust", Vector3(0.0, 0.0, -10.0))


func _process(delta: float) -> void:
	if not paused:
		time += delta
		if shader_time() > 14400.0:
			starting_over.emit()
			rewind_clock()
		cloud_travel += WIND_DIRECTION * delta * (0.052 + 0.09 * weather.wind)
		RenderingServer.global_shader_parameter_set("cloud_travel", cloud_travel)
		if not follows_primary:
			lighting.update(time)
		if cover < cover_goal:
			cover = move_toward(cover, cover_goal, delta * maxf(0.016, (cover_goal - cover) * 0.6))
			spread_cover()
	ripples.advance(time)
	spray.advance(time)
	dragonflies.sample(time, delta if not paused and not weather.quiet else 0.0, lanterns.earned, lighting.phase.x, weather.rain + weather.snow)
	sync_sky()
	weather.update(time)
	RenderingServer.global_shader_parameter_set("world_time", shader_time())
