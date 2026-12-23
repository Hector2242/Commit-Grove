extends MeshInstance3D
## The ground. Builds a mesh from heightmap.png once at startup and answers
## "how high is the ground here?" for the lake shader, plant placement and tests.
## Reshape the land by painting heightmap.png in Aseprite: black is MIN_HEIGHT, white is MAX_HEIGHT.

const HEIGHTMAP_PATH := "res://world/terrain/heightmap.png"
const MIN_HEIGHT := -5.0
const MAX_HEIGHT := 15.0
## World area under the heightmap in meters. Rect x and width run left to right,
## rect y and height run along world z from the far cliffs toward the viewer.
const AREA := Rect2(-48.0, -64.0, 96.0, 80.0)
## An 8-bit image stores height in steps of about 8 cm. Smoothing hides those steps on gentle slopes.
const SMOOTHING_PASSES := 2

var columns := 0
var rows := 0
var heights := PackedFloat32Array()
## The smoothed heights in meters as a float texture, for shaders that need the ground height.
var height_texture: ImageTexture


func _ready() -> void:
	load_heights(load(HEIGHTMAP_PATH))
	preload("res://world/ecology/brook.gd").cut(self)
	mesh = build_mesh()
	var image := Image.create_from_data(columns, rows, false, Image.FORMAT_RF, heights.to_byte_array())
	height_texture = ImageTexture.create_from_image(image)


func load_heights(image: Image) -> void:
	columns = image.get_width()
	rows = image.get_height()
	heights.resize(columns * rows)
	for row in rows:
		for column in columns:
			heights[row * columns + column] = lerpf(MIN_HEIGHT, MAX_HEIGHT, image.get_pixel(column, row).r)
	for i in SMOOTHING_PASSES:
		smooth()


## Blends every inner height with its four neighbors. The border stays as painted.
func smooth() -> void:
	var source := heights.duplicate()
	for row in range(1, rows - 1):
		for column in range(1, columns - 1):
			var i := row * columns + column
			heights[i] = (source[i] * 4.0 + source[i - 1] + source[i + 1]
				+ source[i - columns] + source[i + columns]) / 8.0


## Ground height in meters at world position (x, z), blended between the four nearest pixels.
func height_at(x: float, z: float) -> float:
	var u := clampf((x - AREA.position.x) / AREA.size.x * (columns - 1), 0.0, columns - 1.001)
	var v := clampf((z - AREA.position.y) / AREA.size.y * (rows - 1), 0.0, rows - 1.001)
	var i := int(v) * columns + int(u)
	var back := lerpf(heights[i], heights[i + 1], u - int(u))
	var front := lerpf(heights[i + columns], heights[i + columns + 1], u - int(u))
	return lerpf(back, front, v - int(v))


## How steep the ground is at (x, z): 0 on flat ground, approaching 1 on a cliff face.
func steepness_at(x: float, z: float) -> float:
	var step := AREA.size.x / (columns - 1)
	var slope_x := height_at(x + step, z) - height_at(x - step, z)
	var slope_z := height_at(x, z + step) - height_at(x, z - step)
	return 1.0 - Vector3(-slope_x, 2.0 * step, -slope_z).normalized().y


## The heightmap area as (x, z, width, depth), the form the lake shader expects.
func area_vector() -> Vector4:
	return Vector4(AREA.position.x, AREA.position.y, AREA.size.x, AREA.size.y)


func build_mesh() -> ArrayMesh:
	var step := AREA.size.x / (columns - 1)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	vertices.resize(columns * rows)
	normals.resize(columns * rows)
	for row in rows:
		for column in columns:
			var i := row * columns + column
			vertices[i] = Vector3(AREA.position.x + column * step, heights[i], AREA.position.y + row * step)
			var left := heights[i - 1] if column > 0 else heights[i]
			var right := heights[i + 1] if column < columns - 1 else heights[i]
			var back := heights[i - columns] if row > 0 else heights[i]
			var front := heights[i + columns] if row < rows - 1 else heights[i]
			normals[i] = Vector3(left - right, 2.0 * step, back - front).normalized()
	for row in rows - 1:
		for column in columns - 1:
			var i := row * columns + column
			indices.append_array([i, i + 1, i + columns, i + 1, i + columns + 1, i + columns])
	# Very wide desktops can see the edges of the heightmap. Continue both
	# banks up toward the horizon with a strip sharing the exact edge vertices.
	for side in [-1, 1]:
		var edge := 0 if side == -1 else columns - 1
		for row in rows:
			var inner := row * columns + edge
			var outer := vertices.size()
			vertices.append(vertices[inner] + Vector3(side * 160.0, 6.0, 0.0))
			normals.append(Vector3.UP)
			if row > 0:
				var a := inner - columns
				var b := outer - 1
				if side == 1:
					indices.append_array([a, b, inner, b, outer, inner])
				else:
					indices.append_array([b, a, outer, a, inner, outer])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result
