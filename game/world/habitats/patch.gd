extends Node2D
## One planting and its visitor. All motion happens in the low-res world viewport,
## in whole pixels with brief pauses for flower visits and wing beats.
const Sprites := preload("res://world/habitats/sprites.gd")
# x, y and stem length in world pixels, back to front. Each bank has a different contour.
const STEMS := [
	[Vector3i(-16, -3, 11), Vector3i(5, -3, 13), Vector3i(-5, -2, 17),
	 Vector3i(17, 0, 10), Vector3i(-11, 2, 11), Vector3i(9, 3, 12), Vector3i(0, 4, 11)],
	[Vector3i(-8, -3, 9), Vector3i(8, -2, 10), Vector3i(0, -1, 14),
	 Vector3i(-14, 0, 8), Vector3i(14, 2, 9), Vector3i(4, 4, 11), Vector3i(-5, 4, 10)],
	[Vector3i(-13, -3, 13), Vector3i(9, -3, 14), Vector3i(0, -1, 21),
	 Vector3i(17, 2, 12), Vector3i(-6, 3, 14), Vector3i(5, 5, 13)]
]
const GUEST_REST := [Vector2(-5, -25), Vector2(0, -21), Vector2(0, -30)]
const FRAME_SECONDS := 1.0 / 16.0
const SCOUT_PERIOD := 9.6
const RESIDENT_PERIOD := [7.8, 8.5, 9.2]
const WIND := Color("e6ed91")
var zone := 0
var anchor := Vector3.ZERO
var still := false
var tiles: Sprites
var stage := 0
var variant := -1
var reaction := "silent"
var flight_offset := 0.0
var elapsed := 0.0
var frame := 0

# Keep pixel-art stems on one texture, but let the world's depth buffer
# decide whether an animal is in front of them. Insects still fly freely.
var canvas := SubViewport.new()
var bed := Node2D.new()
var flowers := Sprite3D.new()


func _ready() -> void:
	canvas.size = Vector2i(56, 44)
	canvas.disable_3d = true
	canvas.transparent_bg = true
	canvas.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(canvas)
	canvas.add_child(bed)
	bed.position = Vector2(28, 33)
	bed.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	bed.draw.connect(draw_bed)
	add_child(flowers)
	flowers.texture = canvas.get_texture()
	flowers.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	flowers.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	flowers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visibility_changed.connect(sync_bed)
	sync_bed()


func sync_bed() -> void:
	flowers.visible = is_visible_in_tree() and stage > 0
	if flowers.visible:
		bed.queue_redraw()
		canvas.render_target_update_mode = SubViewport.UPDATE_ONCE


func place(camera: Camera3D) -> void:
	position = camera.unproject_position(anchor).round()
	# The nearest row of leaves sits a little forward of the central stem.
	var depth := -camera.to_local(anchor).z - 0.75
	var center := position + Vector2(0, -11)
	var point := camera.project_position(center, depth)
	flowers.global_transform = Transform3D(camera.global_basis, point)
	flowers.pixel_size = point.distance_to(camera.project_position(center + Vector2.RIGHT, depth))


func show_stage(next: int, style: int, effect: String) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	visible = next > 0
	if not visible:
		stage = 0
		return
	# Don't restart a background visitor each time another bank grows.
	if next == stage and style == variant and effect == "silent" and is_processing():
		return
	if variant != style:
		tiles = Sprites.new(zone, style)
		variant = style
	stage = next
	reaction = effect
	# Start loaded residents on the flowers, and scouts in midair. This also
	# keeps a paused wallpaper legible before its first animation frame.
	flight_offset = 0.0
	if effect == "silent" or effect == "wind":
		flight_offset = 1.10 if stage == 4 else 2.3 + zone * 0.6
	elapsed = 0.0
	frame = 0
	queue_redraw()


func _process(delta: float) -> void:
	if not visible or still:
		return
	elapsed += delta
	var tick := floori(elapsed / FRAME_SECONDS)
	if tick != frame:
		frame = tick
		queue_redraw()


func _draw() -> void:
	if not visible or tiles == null:
		return
	var t := 0.0 if still else frame * FRAME_SECONDS
	var gust := not still and reaction != "silent"
	sync_bed()
	if gust and t < 2.5:
		draw_breeze(t)
	if stage >= 4 or (reaction == "extra" and not still and t < 4.7):
		draw_visitor(t)


func draw_bed() -> void:
	if tiles == null or stage == 0:
		return
	var t := 0.0 if still else frame * FRAME_SECONDS
	var gust := not still and reaction != "silent"
	var grow := gust and reaction == "day" and stage < 4
	var stems: Array = STEMS[zone]
	# Group the small tiles by texture so the canvas can batch each layer.
	var buds := PackedVector2Array()
	var blooms := PackedVector2Array()
	var leaves := PackedVector2Array()
	for stem: Vector3i in stems:
		bed.draw_rect(Rect2(stem.x - 5, stem.y, 12, 1), Color("1c33258e"))
	for i in stems.size():
		var stem: Vector3i = stems[i]
		var base := Vector2(stem.x, stem.y)
		var part := smoothstep(0.0, 0.72, t - 0.09 * i) if grow else 1.0
		if stage == 1:
			base.y += roundf((1.0 - part) * 4.0)
		if stage > 1 or part > 0.12:
			leaves.append(base - Vector2(6, tiles.leaves.get_height() - 1))
		if stage < 2:
			continue
		var shift := roundf(sin(t * 1.8 + base.x * 0.08 + zone) * 0.82)
		var height := stem.z * (0.60 + part * 0.31 if stage == 2 else 1.0)
		var tip := base + Vector2(shift, -roundf(height))
		bed.draw_line(base, tip, Color("263b25"), 1.0)
		bed.draw_line(base + Vector2.RIGHT, tip + Vector2.RIGHT, Color("acbd4d"), 1.0)
		var open := stage == 5 or (stage == 4 and i < 4) or (stage == 3 and i < 3)
		if open and part >= 0.53:
			blooms.append(tip)
		else:
			buds.append(tip)
	for tip in buds:
		bed.draw_texture(tiles.bud, tip - (tiles.bud.get_size() * 0.5).floor())
	for tip in blooms:
		bed.draw_texture(tiles.flower, tip - (tiles.flower.get_size() * 0.5).floor())
	for origin in leaves:
		bed.draw_texture(tiles.leaves, origin)


func draw_breeze(t: float) -> void:
	# A ripple of bending tips and seed heads runs into the patch from upwind.
	for i in 15:
		var x := 46 - i * 4 if zone != 1 else -46 + i * 4
		var u := (t - i * 0.065) * 1.2
		if u <= 0 or u >= 1:
			continue
		var amount := sin(u * PI)
		var start := Vector2(x, 4 + 2 * sin(i * 7.1)).round()
		var tip := start + Vector2(-4.0 * amount, -6.0 * amount).round()
		draw_line(start, tip, Color("a3bf58"), 1.0)
		draw_rect(Rect2(tip, Vector2(2, 1)), WIND)
	for i in 6:
		var u := (t - i * 0.16) * 0.66
		if u <= 0 or u >= 1:
			continue
		var x := lerpf(33.0, -27.0, u)
		var y := -3.0 - sin(u * PI) * (8.0 + i * 3.0) + 2.0 * sin(i * 2.0 + u * 6.0)
		draw_rect(Rect2(Vector2(x, y).round(), Vector2(1 + i % 2, 1)), Color("fff1a5"))


func draw_visitor(t: float) -> void:
	var rest: Vector2 = GUEST_REST[zone]
	if still:
		if stage == 4:
			place_guest(rest + Vector2(18 if zone == 0 else -18, -11), 0, zone == 0)
		else:
			place_guest(rest, 2, false)
		return
	var period: float = SCOUT_PERIOD if stage < 5 else RESIDENT_PERIOD[zone]
	var loop := fmod(t + flight_offset, period)
	var direction := 1 if zone == 0 else -1
	var approach := Vector2(direction * 64.0, -32)
	var pos := rest
	var pose := 2
	var flip := false
	if loop < 1.9:
		# Scout flies in, slows and lands on the tall stem.
		var u := loop/1.9
		pos += approach.lerp(Vector2.ZERO, smoothstep(0, 1, u))
		pos += flight(loop, zone) * sin(PI * u)
		pose = wingbeat(loop)
		flip = direction > 0
	elif stage < 5:
		if loop > 4.7:
			return
		if loop > 3.05:
			var u := (loop - 3.05) / 1.65
			pos += Vector2(-65 if zone == 0 else 63, -54) * u + flight(loop, zone) * sin(PI * u)
			pose = wingbeat(loop)
			flip = direction > 0
			place_guest(pos, pose, flip, 1.0-smoothstep(0.72, 1.0, u))
			return
	elif loop > 4.2:
		var u := (loop - 4.2) / (period - 4.2)
		pos += approach * smoothstep(0.0, 1.0, u) + flight(loop, zone) * sin(PI * u)
		pose = wingbeat(loop)
		flip = direction < 0
	elif zone == 0 and loop > 2.8 and loop < 3.65:
		pose = 0 if loop > 3.0 and loop < 3.42 else 1
	elif zone == 1 and loop > 2.55:
		# A second sip from the lower clover before leaving.
		var u := (loop - 2.55) / 1.65
		pos += Vector2(9 * sin(u * PI), -3.5 * sin(u * TAU) + 2 * sin(u * PI))
		pose = wingbeat(loop)
	elif zone == 2 and loop < 2.25:
		pose = 1
	place_guest(pos, pose, flip, smoothstep(0, 0.32, loop) if stage < 5 else 1.0)


func wingbeat(t: float) -> int:
	if zone == 0:
		return [0, 1, 2, 1][floori(t * 11.0) % 4]
	return floori(t * 15.0) % 2


func flight(t: float, species: int) -> Vector2:
	match species:
		0: # Butterfly bobs with its wingbeats.
			return Vector2(sin(t * 5.7) * 9, cos(t * 8.4) * 7)
		1: # Bee pauses to aim, then homes in on the flower.
			return Vector2(sin(t * 6.0) * 13, sin(t * 12.0) * 2.4)
		_: # Dragonfly darts between brief stationary hovers.
			return Vector2(tanh(sin(t * 5.0) * 4.0) * 11, tanh(cos(t * 3.0) * 5) * 8)


func place_guest(pos: Vector2, pose: int, flip: bool, opacity := 1.0) -> void:
	var tile := tiles.guest[pose]
	var at := pos.round() - (tile.get_size() * 0.5).floor()
	var area := Rect2(at, tile.get_size())
	if flip:
		area.size.x *= -1.0
	draw_texture_rect(tile, area, false, Color(1, 1, 1, opacity))
