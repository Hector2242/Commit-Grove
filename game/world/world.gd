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
const CAMERA_SPOT := Vector2(0.0, 27.0)
## The direction the wind blows toward, as x and z: toward the lake and a little toward the viewer.
## Seeds and petals drift this way, and plants bend this way.
const WIND_DIRECTION := Vector2(-0.93, 0.36)
## 0 is still air. 1 is a fresh breeze.
const WIND_STRENGTH := 1.0
## Days until grass covers all the flat dry ground.
const DAYS_TO_FULL_MEADOW := 21

## The shared animation clock. Every animated shader reads it as the global "world_time".
var time := 0.0
## Stops the clock and the petals, for repeatable captures or while the wallpaper is hidden.
var paused := false:
	set(value):
		paused = value
		if is_inside_tree():
			get_tree().call_group("pausable", "set_paused", value)

@onready var terrain := $Terrain
@onready var garden_view := $Garden


func _ready() -> void:
	add_to_group("world")
	RenderingServer.global_shader_parameter_set("wind_direction", WIND_DIRECTION.normalized())
	RenderingServer.global_shader_parameter_set("wind_strength", WIND_STRENGTH)
	var lake: ShaderMaterial = $Lake.material_override
	lake.set_shader_parameter("ground_height", terrain.height_texture)
	lake.set_shader_parameter("ground_area", terrain.area_vector())
	$Forest.plant(terrain)
	$Rocks.place(terrain)
	$Meadow.plant(terrain)
	garden_view.terrain = terrain


## Shows the grove after `days` earned days. `landed` lists the seeds that landed since the last call,
## and `animate` plays growth and seed flights instead of jumping straight to the result.
func show_growth(days: int, species: String, garden: RefCounted, landed: Array, animate: bool) -> void:
	terrain.material_override.set_shader_parameter("grass_cover", meadow_cover(days))
	$Meadow.show_cover(meadow_cover(days))
	garden_view.show_garden(garden, species, landed, animate)


## 0 on day 0, rising to 1 when the meadow is full.
static func meadow_cover(days: int) -> float:
	return clampf(float(days) / DAYS_TO_FULL_MEADOW, 0.0, 1.0)


func _process(delta: float) -> void:
	if not paused:
		time += delta
	RenderingServer.global_shader_parameter_set("world_time", time)
