extends RefCounted
## Design units are independent of the render resolution. Wing panels pivot
## at the thorax so their tips can travel between beats at any frame rate.
const Swatches := preload("res://world/habitats/sprites.gd")
var species: int
var colors := PackedColorArray()
var tip: int


func _init(zone: int, variant: int) -> void:
	species = zone
	for hex in Swatches.VISITORS[zone][variant].split(" "):
		colors.append(Color(hex))
	tip = [6, 2, 3, 1][variant]


func paint(canvas: Node2D, at: Vector2, spread: float, flip: bool, fade := 1.0) -> void:
	var size: float = [0.48, 0.40, 0.48][species]
	var s := Vector2(-size if flip else size, size)
	var ink := Color(colors[0], fade)
	var bright := Color(colors[3], fade)
	var glint := Color(colors[6], fade)
	var mid := Color(colors[2], fade)
	var shade := Color(colors[1], fade)
	var film := Color(colors[5], fade * 0.72)
	var pivot := Vector2.ZERO
	match species:
		0:
			for side in [-1.0, 1.0]:
				# Forewing and scalloped hindwing share a narrow dark border.
				var wing := Vector2(s.x * side * (0.17 + 0.83 * spread), s.y)
				canvas.draw_set_transform(at, side * (spread - 0.45) * 0.24, wing)
				canvas.draw_colored_polygon(PackedVector2Array([Vector2(-0.3, 0), Vector2(4, -4.7),
					Vector2(7.4, -5.4), Vector2(7.9, -3.1), Vector2(5.5, 0.1),
					Vector2(5.8, 2.2), Vector2(4.1, 3.8), Vector2(1.6, 3.0)]), ink)
				canvas.draw_colored_polygon(PackedVector2Array([pivot, Vector2(4, -3.9), Vector2(6, -3.4),
					Vector2(5, -0.9), Vector2(2.1, 0.3)]), mid)
				canvas.draw_colored_polygon(PackedVector2Array([Vector2(0.7, 0.3), Vector2(4.3, 0.4),
					Vector2(4.7, 2.1), Vector2(2.7, 2.8)]), bright)
				canvas.draw_line(pivot, Vector2(5.5, -2.7), shade, 0.45)
				canvas.draw_circle(Vector2(6.4, -4.15), 0.52, glint)
				canvas.draw_circle(Vector2(6.4, -2.3), 0.35, glint)
			canvas.draw_set_transform(at, 0, s)
			canvas.draw_line(Vector2(0, -1.9), Vector2(0, 2.8), ink, 1.12)
			canvas.draw_circle(Vector2(0, -1.8), 0.83, ink)
			for side in [-1.0, 1.0]:
				canvas.draw_line(Vector2(0, -1.8), Vector2(side * 1.4, -3.9), ink, 0.33)
		1:
			canvas.draw_set_transform(at, 0.24, s)
			for side in [-1.0, 1.0]:
				var end := Vector2(-2.7 + side * 2.5, -1.3 - 3.28 * spread)
				canvas.draw_line(pivot, end, film, 2.1)
				canvas.draw_circle(end, 1.16, glint)
			canvas.draw_line(Vector2(-2, 0), Vector2(1.7, 0), ink, 3.9)
			canvas.draw_circle(Vector2(-2.1, 0), 1.98, ink)
			canvas.draw_circle(Vector2(2, 0), 2.0, ink)
			canvas.draw_line(Vector2(-2.3, -1.65), Vector2(-2.3, 1.6), mid, 1.18)
			canvas.draw_circle(Vector2(0.4, -0.2), 1.7, bright)
			canvas.draw_circle(Vector2(0.25, -0.95), 0.64, Color(colors[4], fade))
			canvas.draw_circle(Vector2(3.5, 0.5), 1.39, ink)
			canvas.draw_circle(Vector2(3.9, 0.08), 0.41, glint)
			canvas.draw_line(Vector2(3, 0), Vector2(4.6, -1.99), ink, 0.37)
			canvas.draw_line(Vector2(2, 0.6), Vector2(2.6, 2.81), ink, 0.46)
		2:
			canvas.draw_set_transform(at, -0.09, s)
			for side in [-1.0, 1.0]:
				for pair in [-1, 1]:
					var end := Vector2(1.5 + 3.2 * pair, side * (3.2 + spread * 3.1))
					var edge := end.orthogonal().normalized() * 0.81
					canvas.draw_colored_polygon(PackedVector2Array([pivot, end * 0.67 + edge,
						end, end * 0.82 - edge]), film)
					canvas.draw_line(pivot, end, glint, 0.29)
					canvas.draw_circle(end, 0.45, Color(colors[tip], fade))
			canvas.draw_line(Vector2(-9, 0.35), Vector2(3, 0), ink, 1.42)
			for i in 7:
				canvas.draw_rect(Rect2(-8.6 + i * 1.32, -0.24, 1.03, 0.66), bright if i % 2 else mid)
			canvas.draw_circle(Vector2(1, 0), 1.38, ink)
			canvas.draw_circle(Vector2(1, -0.25), 0.93, mid)
			canvas.draw_circle(Vector2(3.32, 0), 1.28, ink)
			canvas.draw_circle(Vector2(3.5, -0.25), 0.79, bright)
			canvas.draw_circle(Vector2(3.66, -0.68), 0.36, glint)
