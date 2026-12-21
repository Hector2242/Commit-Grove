extends SceneTree
## Writes res://world/terrain/heightmap.png from the hand-placed shapes below.
## After the first run the PNG is the source: paint it in Aseprite to reshape the land.
## Running this script again overwrites anything painted by hand.
##   godot --headless --path game --script res://tools/make_heightmap.gd
## World axes: x runs left to right, z runs from the far cliffs (negative) toward the viewer.
const Terrain := preload("res://world/terrain/terrain.gd")
const World := preload("res://world/world.gd")
const METERS_PER_PIXEL := 0.5
var noise := FastNoiseLite.new()


func _initialize() -> void:
	noise.seed = 7
	noise.frequency = 0.07
	noise.fractal_octaves = 4
	var columns := int(Terrain.AREA.size.x / METERS_PER_PIXEL) + 1
	var rows := int(Terrain.AREA.size.y / METERS_PER_PIXEL) + 1
	var image := Image.create(columns, rows, false, Image.FORMAT_L8)
	for row in rows:
		for column in columns:
			var x := Terrain.AREA.position.x + column * METERS_PER_PIXEL
			var z := Terrain.AREA.position.y + row * METERS_PER_PIXEL
			var level := inverse_lerp(Terrain.MIN_HEIGHT, Terrain.MAX_HEIGHT, ground(x, z))
			image.set_pixel(column, row, Color(level, level, level))
	image.save_png(ProjectSettings.globalize_path(Terrain.HEIGHTMAP_PATH))
	print("heightmap %dx%d written" % [columns, rows])
	quit()


func ground(x: float, z: float) -> float:
	return lake(x, z, maxf(meadow(x, z), maxf(cliffs(x, z), hills(x, z))))


## Low rolling land, rising a little toward the viewer, with a knoll for the tree.
func meadow(x: float, z: float) -> float:
	var height := 0.6 + 0.3 * noise.get_noise_2d(x, z)
	height += 0.5 * smoothstep(4.0, 16.0, z)
	height += 1.7 * bump(Vector2(x, z), World.TREE_SPOT, 5.0)
	height += 0.55 * maxf(0.0, -13.0 - x)
	return height


## The waterfall cliff on the left half: a tall wall with a notch where the river leaves it.
func cliffs(x: float, z: float) -> float:
	var top := 11.0 + noise.get_noise_2d(x * 0.6, 40.0)
	top -= 1.6 * bump(Vector2(x, 0.0), Vector2(World.FALLS_X, 0.0), 1.8)
	var wall := smoothstep(cliff_line(x) + 1.0, cliff_line(x) - 1.5, z)
	var left_half := smoothstep(3.0, -5.0, x)
	return (top + 0.8 * noise.get_noise_2d(x * 1.3, z * 1.3)) * wall * left_half


## Wooded hills that rise gently behind the right half of the lake, then far hills for the haze to fade.
func hills(x: float, z: float) -> float:
	var near := smoothstep(-6.0, -26.0, z) * smoothstep(-6.0, 6.0, x) * (3.5 + 2.0 * noise.get_noise_2d(x * 0.5, z * 0.5))
	var far := 5.0 * smoothstep(-34.0, -60.0, z) * (0.6 + 0.4 * noise.get_noise_2d(x * 0.3, z * 0.3 + 20.0))
	return near + far


## Where the foot of the cliff runs, as a z position for each x.
static func cliff_line(x: float) -> float:
	return -13.0 + 1.2 * sin(x * 0.31) + 0.6 * sin(x * 0.83 + 1.0)


## Carves the lake: a main basin joined to the waterfall pool, shallow at the edge and deep in the middle.
## Warping the position with noise before measuring turns the two ovals into an irregular shore.
## The tree's knoll pushes the shore back, leaving a small point that reaches into the water.
func lake(x: float, z: float, land: float) -> float:
	var warp := Vector2(noise.get_noise_2d(x * 0.5, z * 0.5 + 50.0), noise.get_noise_2d(x * 0.5 + 50.0, z * 0.5))
	var p := Vector2(x, z) + warp * 3.0
	var d := minf(oval(p, Vector2(-2.0, -3.0), Vector2(12.0, 7.5)), oval(p, Vector2(-8.4, -10.4), Vector2(3.6, 2.8)))
	d += 0.06 * noise.get_noise_2d(x * 2.0, z * 2.0)
	d += 0.7 * bump(Vector2(x, z), World.TREE_SPOT, 4.5)
	var bed := -0.35 - 2.9 * smoothstep(0.9, 0.25, d)
	return lerpf(bed, land, smoothstep(0.86, 1.04, d))


static func oval(p: Vector2, center: Vector2, radius: Vector2) -> float:
	return ((p - center) / radius).length()


## 1 at the center, easing to 0 at the radius.
static func bump(p: Vector2, center: Vector2, radius: float) -> float:
	return smoothstep(radius, 0.0, p.distance_to(center))
