extends SceneTree
## Paints art/textures/rock.png: fractured stone in tall, leaning facets with a few broken ledges.
## Light comes from the upper left. The tile is wide enough that the cliff shows it about twice,
## and it holds no lone mark the eye could pick out and count.
## Run: godot --headless --path game --script res://tools/make_rock.gd
const SIZE := 128
const OUT := "res://art/textures/rock.png"
const ROCK_ROW := 4
const MOSS := Vector2i(4, 5)
## Facets are this much taller than wide, and lean by this much per pixel of height.
const STRETCH := 1.75
const LEAN := 0.22
var rng := RandomNumberGenerator.new()
var tones := PackedFloat32Array()
var wobble := FastNoiseLite.new()


func _initialize() -> void:
	rng.seed = 214
	tones.resize(SIZE * SIZE)
	wobble.seed = 8
	wobble.frequency = 0.085
	var masses := points(13)
	var facets := points(64)
	for row in SIZE:
		for column in SIZE:
			var p := Vector2(column + 3.4 * wrapped_noise(column, row, 0.0), row + 3.4 * wrapped_noise(column, row, 40.0))
			var mass := nearest(masses, p, 1.0)
			var facet := nearest(facets, p, STRETCH)
			var from_center: Vector2 = facet.offset
			# Every facet is a tilted plane. Shade it across, then step it.
			var tone: float = 3.35 + 0.62 * masses[mass.id].z + 0.60 * facets[facet.id].z
			tone -= 0.052 * from_center.x + 0.030 * from_center.y
			# A crease is dark where a facet turns away and light where it turns up.
			if facet.gap < 1.35:
				var across: Vector2 = facet.across
				var up := -0.55 * across.x - 0.83 * across.y
				tone += 1.5 if up > 0.35 else (-1.7 if up < -0.1 else -0.6)
			tones[row * SIZE + column] = tone
	for i in 17:
		ledge()
	save()
	quit()


func points(count: int) -> Array[Vector3]:
	var list: Array[Vector3] = []
	var tries := 0
	while list.size() < count and tries < 40000:
		tries += 1
		var p := Vector2(rng.randf() * SIZE, rng.randf() * SIZE)
		var close := false
		for other in list:
			if wrap_offset(p - Vector2(other.x, other.y)).length() < SIZE / sqrt(count) * 0.70:
				close = true
				break
		if not close:
			list.append(Vector3(p.x, p.y, rng.randf_range(-1.0, 1.0)))
	return list


func nearest(list: Array[Vector3], p: Vector2, stretch: float) -> Dictionary:
	var first := INF
	var second := INF
	var id := 0
	var best := Vector2.ZERO
	var next := Vector2.ZERO
	for i in list.size():
		var offset := wrap_offset(p - Vector2(list[i].x, list[i].y))
		var metric := Vector2(offset.x + LEAN * offset.y, offset.y / stretch)
		var distance := metric.length()
		if distance < first:
			second = first
			next = best
			first = distance
			best = offset
			id = i
		elif distance < second:
			second = distance
			next = offset
	return {id=id, offset=best, gap=second - first, across=(best - next).normalized() * -1.0}


func wrap_offset(offset: Vector2) -> Vector2:
	return Vector2(wrapf(offset.x, -SIZE * 0.5, SIZE * 0.5), wrapf(offset.y, -SIZE * 0.5, SIZE * 0.5))


## Noise on a torus, so the tile has no seam.
func wrapped_noise(column: int, row: int, shift: float) -> float:
	var a := TAU * column / SIZE
	var b := TAU * row / SIZE
	var r := SIZE / TAU
	return wobble.get_noise_3d(r * cos(a) + shift, r * sin(a) + r * cos(b), r * sin(b) - shift) * 1.6


## A broken shelf: a lit lip a few pixels long, a shadow under it, then a gap.
func ledge() -> void:
	var x := rng.randi_range(0, SIZE - 1)
	var y := float(rng.randi_range(0, SIZE - 1))
	var slope := rng.randf_range(-0.16, 0.24)
	var length := rng.randi_range(9, 34)
	var gap := 0
	for i in length:
		if gap > 0:
			gap -= 1
		else:
			put(x + i, roundi(y), 5.2)
			put(x + i, roundi(y) + 1, 1.0 if rng.randf() < 0.7 else 2.0)
			if rng.randf() < 0.5:
				put(x + i, roundi(y) + 2, 2.0)
			if rng.randf() < 0.13:
				gap = rng.randi_range(1, 4)
		y += slope + rng.randf_range(-0.35, 0.35)


func put(column: int, row: int, tone: float) -> void:
	tones[posmod(row, SIZE) * SIZE + posmod(column, SIZE)] = tone


func save() -> void:
	var palette: Image = load("res://art/palette.png").get_image()
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	for row in SIZE:
		for column in SIZE:
			# A little dither between two steps keeps the planes from looking airbrushed.
			var tone := clampi(roundi(tones[row * SIZE + column] + rng.randf_range(-0.11, 0.11)), 1, 5)
			var color := palette.get_pixel(tone, ROCK_ROW)
			if tone == 5 and rng.randf() < 0.05:
				color = palette.get_pixel(MOSS.x, MOSS.y)
			image.set_pixel(column, row, color)
	image.save_png(ProjectSettings.globalize_path(OUT))
	print("Saved ", OUT)
