extends Node2D
## Salmon approach the gravel shelf from open water, turn, and dive again.
## The bear has one chance at an incoming fish before the school scatters.
const Shoal := preload("res://world/wildlife/shoal.gd")
var shoal: Shoal
var pass_by := Shoal.Encounter.new()
var at_bank := -1.0
var mouth := Vector3.ZERO
var now := 0.0
var steer := 0.0
var plunge := 0.0
var focus := 0.0
var chew := 0.0
var lift := 0.0
var splash := 0.0


func sample(t: float, leg, body: Node3D) -> void:
	if leg.start != at_bank:
		at_bank = leg.start
		pass_by = shoal.survey(leg)
	now = t
	var age := t - pass_by.strike
	focus = smoothstep(-1.54, -0.53, age) * (1.0 - smoothstep(1.84, 3.12, age))
	var lock := smoothstep(-0.52, -0.27, age)
	var aim := pass_by.target
	if focus > 0.0 and age < -0.27:
		aim = shoal.swim(pass_by.selected, now).lerp(pass_by.target, lock)
	var local := body.to_local(aim)
	steer = clampf(atan2(local.x, local.z) * 1.45, -0.68, 0.68)
	plunge = smoothstep(-0.32, 0.0, age) * (1.0 - smoothstep(0.14, 0.76, age))
	lift = smoothstep(0.11, 0.78, age) * (1.0 - smoothstep(2.56, 3.08, age))
	chew = 0.0
	if pass_by.hooked and age > 1.29 and age < 2.92:
		chew = (0.5 - 0.5 * cos(12.4 * (age - 1.29))) * (1.0 - smoothstep(2.36, 2.92, age))
	splash = smoothstep(-0.025, 0.072, age) * (1.0 - smoothstep(0.10, 0.69, age))
	queue_redraw()


func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if not shoal.enabled or not camera:
		return
	var first := floori((now - Shoal.START) / Shoal.INTERVAL)
	for i in range(first - 1, first + 2):
		var phase := now - shoal.arrives(i)
		if phase < -4.0 or phase > 2.61:
			continue
		var point := shoal.swim(i, now)
		var held := i == pass_by.selected and pass_by.hooked and now >= pass_by.strike
		if held and phase > 2.51:
			continue
		var at := camera.unproject_position(point)
		var surface := camera.unproject_position(Vector3(point.x, 0.06, point.z))
		var fade := smoothstep(-4.0, -3.1, phase) * (1.0 - smoothstep(1.94, 2.61, phase))
		var tilt := -clampf((shoal.swim(i, now + 0.014).y - point.y) * 21.0, -0.58, 0.58)
		var bright := smoothstep(-1.31, -0.76, phase) * (1.0 - smoothstep(0.19, 0.61, phase))
		if held:
			at = camera.unproject_position(mouth)
			tilt = 0.27 * sin(phase * 15.2) * (1.0 - smoothstep(0.21, 1.18, phase))
			tilt -= 0.57 * smoothstep(1.40, 2.33, phase)
			bright = 1.0
			fade = 1.0 - smoothstep(1.66, 2.48, phase)
		else:
			wake(surface, phase, fade)
		if held:
			at.y += 1.0 + chew
		fish(at.round(), tilt, phase, fade, bright, held)
	var age := now - pass_by.strike
	if age >= 0.0 and age < 1.17:
		var origin := camera.unproject_position(Vector3(pass_by.target.x, 0.055, pass_by.target.z))
		for i in 11:
			if i in [4, 5, 6]:
				continue
			var u := (age - 0.04) / (0.38 + 0.053 * (i % 7))
			if u >= 0.0 and u <= 1.0:
				var p := origin + Vector2((i - 5) * (2.0 + 1.54 * u), -4.0 * u * (1.0 - u) * (4 + i * 3 % 7))
				draw_rect(Rect2(p.round(), Vector2(1, 1 + i % 2)), Color("dbfff1"))
		wake(origin, age, 1.0 - age / 1.17, 9.0 + 11.0 * age)


func wake(p: Vector2, phase: float, fade: float, width := 6.0) -> void:
	var color := Color(0.75, 1.0, 0.94, fade * 0.76)
	for side in [-1.0, 1.0]:
		for i in 4:
			var offset := Vector2(side * width * (0.56 + i * 0.15), 1.0 + i * 0.41 + 0.7 * sin(phase * 7.0))
			draw_rect(Rect2((p + offset).round(), Vector2(2, 1)), color)


# Paint on the native pixel grid. The forked tail beats separately from
# the body, then goes limp as the bear finishes swallowing.
func fish(at: Vector2, tilt: float, phase: float, fade: float, bright: float, held: bool) -> void:
	var ink := Color("135863").lerp(Color("172d37"), bright)
	var back := Color("216966").lerp(Color("873744"), bright)
	var stripe := Color("518981").lerp(Color("e87959"), bright)
	var belly := Color("85b7b3").lerp(Color("ffe7ac"), bright)
	var length := fade if held else 1.0
	var flick := 1.65 * sin(phase * 17.0) * length
	var tint := Color(1.0, 1.0, 1.0, 1.0 if held else fade * (0.42 + 0.58 * bright))
	var tail := -roundi(10 * sqrt(length))
	var nose := roundi(8 * length)
	draw_set_transform(at, tilt)
	# Draw the edge first, so a flapping tail never leaves a gap against
	# the pale gravel. Fold the fish around the bear's bite on the lift.
	var hold := smoothstep(0.02, 0.33, phase) if held else 0.0
	for outline in [true, false]:
		for x in range(tail, nose + 1):
			var y := roundi(flick * clampf((-x - 2) / 5.0, 0.0, 1.0) + hold * pow((x - 1) / 8.0, 2.0) * 1.7)
			var h := 2 if x >= -4 and x <= 5 else 1
			if x < -7:
				h = -x - 7
			if outline:
				draw_rect(Rect2(x - 1, y - h - 1, 3, h * 2 + 3), ink * tint)
				continue
			draw_rect(Rect2(x, y - h, 1, 2 * h + 1), stripe * tint)
			draw_rect(Rect2(x, y - h, 1, 1), back * tint)
			if x >= -6:
				draw_rect(Rect2(x, y + h, 1, 1), belly * tint)
			if x == -10:
				draw_rect(Rect2(x, y - 1, 1, 3), ink * tint)
	if length > 0.78:
		draw_rect(Rect2(5, -1, 2, 2), ink * tint)
		draw_rect(Rect2(5, -1, 1, 1), belly * tint)
		draw_rect(Rect2(3, 0, 1, 2), back * tint)
		draw_rect(Rect2(-4, -3, 3, 1), back * tint)
		draw_rect(Rect2(-3, -1, 2, 1), belly * tint)
	if held and length > 0.35:
		draw_rect(Rect2(-1, -3, 3, 2), ink)
	draw_set_transform(Vector2.ZERO)
