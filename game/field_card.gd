extends Control
## A study of the resident, using its field palette and a larger, still portrait.
const Sprites := preload("res://world/habitats/sprites.gd")
const BUTTERFLY := [
	".0000.................0000.",
	"0660000.............0000660",
	"05042300..00...00..00324050",
	"000443200..0...0..002344000",
	"0603433200..0.0..0023343060",
	"00203443210.000.01234430200",
	".0202333320000000233332020.",
	".0600223330000000333220060.",
	".0002200220050000220022000.",
	"..06022211000000011222060..",
	"...000000000500000000000...",
	"...060233200000002332060...",
	"..002323210.050.012323200..",
	"..050332200.000.002233050..",
	"..00042210..000..01224000..",
	"...0603200...0...0023060...",
	"....00000....0....00000....",
	".....00.............00.....",
]
const BEE := [
	"..........0000...0000..",
	".........0666600066660.",
	"........06666500666560.",
	"........06665506666550.",
	"..00....0565556655550..",
	"...0..00.05555555500...",
	"....0.0.0033000000.....",
	"...00000344300343000...",
	"..0344304333003330020..",
	".034333033320033200320.",
	".0360030233200322003200",
	".0300030232200222002100",
	".032223012210022100100.",
	"..022200011000110000...",
	"....00.0000000000......",
	"......00..0..0.........",
	".........00..00........",
]
const DRAGONFLY := [
	".......00000.............0000.....",
	".......0666600.........006660.....",
	"........0655560.......065a60......",
	".........06ab560.....065560.......",
	"..........0655560...06b560........",
	"...........0655560.065550....0000.",
	"............055555055550....034430",
	".............00000000000...0346430",
	"0000000000000033334433300000333300",
	"023203320332033203323223223022200.",
	".000000000000000000000000000000...",
	"...............055505550..........",
	"..............05556065550.........",
	".............055560.065550........",
	"............065560...065560.......",
	"...........065b60.....065a60......",
	"..........065560.......065560.....",
	".........066660.........066660....",
	".........00000...........00000....",
]

var chapter := 0
var leaves: Texture2D
var flower: Texture2D
var portrait: Texture2D


func set_art(zone: int, variant: int, earned := 0) -> void:
	chapter = floori(maxi(0, earned - 1) / 30.0)
	texture_filter = TEXTURE_FILTER_NEAREST
	leaves = Sprites.tile(Sprites.SPEARS if zone == 2 else Sprites.ROSETTE, Sprites.GREENS)
	flower = Sprites.tile(Sprites.FLOWER[zone], Sprites.FLOWERS[zone][variant])
	var rows: Array = [BUTTERFLY, BEE, DRAGONFLY][zone]
	if zone == 2:
		var bands: String = ["66", "26", "36", "13"][variant]
		rows = []
		for row: String in DRAGONFLY:
			rows.append(row.replace("a", bands[0]).replace("b", bands[1]))
	portrait = Sprites.tile(rows, Sprites.VISITORS[zone][variant])
	queue_redraw()


func _stripe(x: int, y: int, w: int, h: int, tint: String) -> void:
	var rect := Rect2i(x, y, w, h).intersection(Rect2i(0, 0, 144, 72))
	if rect.has_area():
		draw_rect(rect, Color(tint))


func _fir(x: int, base: int, height: int, shade: String, light: String) -> void:
	_stripe(x, base - height, 1, height, shade)
	for y in range(2, height - 1):
		var width := roundi((0.6 + 0.2 * y) * (0.55 + 0.13 * (y % 5)))
		_stripe(x - width, base - height + y, 2 * width + 1, 1, shade)
		if width > 0 and y % 3:
			var edge := x - width if x > 60 else x + width - 1
			_stripe(edge, base - height + y, 1 + y % 2, 1, light)


func _sky(dusk: bool) -> void:
	var sky := ["88bcc3", "bed7c8", "f5d69e", "ffdfab"]
	if dusk:
		sky = ["484a7a", "8e7299", "d49196", "ffbf91"]
	_stripe(0, 0, 144, 35, sky[0])
	_stripe(0, 7, 144, 28, sky[1])
	_stripe(0, 12, 144, 23, sky[2])
	_stripe(0, 19, 144, 16, sky[3])
	if dusk:
		for star in 18:
			_stripe((star * 17 + chapter) % 144, (star * 7) % 11, 1, 1, "fff2ca")
	for cloud in [Vector2i(18, 6), Vector2i(70, 11), Vector2i(125, 4)]:
		_stripe(cloud.x - 9, cloud.y, 24, 1, sky[3])
		_stripe(cloud.x - 4, cloud.y - 1, 12, 1, sky[3])
		_stripe(cloud.x - 13, cloud.y + 2, 7, 1, sky[3])
	var sun := 47 + chapter * 5 % 13
	for y in range(-7, 8):
		var w := roundi(sqrt(54 - y * y))
		_stripe(sun - w, 15 + y, 2 * w + 1, 1, "fff8d8")
	_stripe(sun - 13, 18, 14, 1, sky[3])
	for x in 144:
		var top := roundi(22 + 4 * sin(x * 0.16) + 4 * sin(x * 0.081) + 1.3 * sin(x * 0.51))
		_stripe(x, top, 1, 38 - top, "8ca4a3" if dusk else "91afa7")
		if top < 20:
			_stripe(x, top, 1, 20 - top + (x % 4), "f1dfc5")
		top = roundi(29 + 5 * sin(x * 0.083) + 2 * sin(x * 0.25))
		_stripe(x, top, 1, 42 - top, "568786")
	for x in range(2, 144, 3):
		_fir(x, 42, 7 + (x * 17 % 9) + roundi(4.0 * sin(x * 0.09)), "326364", "448078")


func _water(dusk: bool) -> void:
	_stripe(0, 42, 144, 30, "405985" if dusk else "1a8186")
	_stripe(0, 42, 144, 6, "6a88a0" if dusk else "36aba0")
	_stripe(0, 42, 144, 1, "a3e3ba")
	for i in 36:
		_stripe(i * 29 % 135, 44 + i * 11 % 17, 2 + i % 7, 1, "58bfae" if i % 4 else "cae9c5")
	for i in 8:
		_stripe(42 + chapter * 5 % 13 + i * 7 % 8, 43 + 2 * i, 9 - i, 1, "ffe3a9")
	# Overlapping ledges and a veil of white water opening out into the pool.
	for x in 43:
		var top := 14 + floori(x * 0.2) + roundi(1.2 * sin(x * 0.37))
		if x >= 37:
			top += (x - 37) * 3
		_stripe(x, top, 1, 47 - top, "344c61" if x % 9 < 6 else "4f6878")
		_stripe(x, top, 1, 6 + x % 5, "657f85")
		_stripe(x, top, 1, 3, "67964d")
		_stripe(x, top, 1, 1, "adc462")
	for i in 12:
		_stripe(2 + 7 * i % 35, 25 + 7 * i % 21, 4, 2, "293d54")
	for x in range(4, 37, 5):
		_fir(x, 15 + floori(x * 0.2), 8 + x % 9, "265752", "48785b")
	_stripe(23, 18, 8, 28, "41b7ac")
	_stripe(25, 18, 5, 28, "86e9ce")
	_stripe(25, 18, 2, 13, "ddffe6")
	_stripe(27, 25, 1, 13, "ddffe6")
	_stripe(29, 36, 1, 7, "ddffe6")
	_stripe(24, 35, 2, 9, "b6f5dc")
	_stripe(16, 46, 23, 2, "9edfcf")
	_stripe(19, 45, 15, 2, "defae1")
	_stripe(22, 44, 5, 1, "defae1")
	_stripe(30, 43, 3, 2, "defae1")
	_stripe(19, 49, 18, 1, "91e2c8")
	_stripe(24, 51, 9, 1, "c4ffde")


func _draw() -> void:
	if not portrait:
		return
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(2, 2))
	var dusk := chapter % 4 >= 2
	_sky(dusk)
	_water(dusk)
	for x in 144:
		var bank := roundi(65 - 0.003 * (x - 55) * (x - 55) + 1.7 * sin(x * 0.17))
		_stripe(x, bank, 1, 72 - bank, "183c37")
		_stripe(x, bank, 1, 3 + x % 4, "397545")
		_stripe(x, bank, 1, 1 + x % 2, "87b447")
	for tree in [Vector2i(13, 43), Vector2i(3, 58), Vector2i(128, 34), Vector2i(138, 52)]:
		_fir(tree.x, 55, tree.y, "123a40", "23594e")
	for stem in [Vector3i(10, 54, 2), Vector3i(27, 48, 2), Vector3i(39, 58, 1),
			Vector3i(69, 54, 1), Vector3i(82, 56, 2), Vector3i(101, 52, 2),
			Vector3i(116, 58, 1), Vector3i(131, 49, 2)]:
		var x: int = stem.x
		var y: int = stem.y
		var scale_factor: int = stem.z
		_stripe(x, y, scale_factor, 72 - y, "97bc60")
		draw_texture_rect(leaves, Rect2(x - 10, 55, 22, 17), false)
		var bloom := flower.get_size() * scale_factor
		draw_texture_rect(flower, Rect2((Vector2(x, y) - bloom * 0.5).round(), bloom), false)
	for x in [18, 46, 63, 78, 94, 111, 127, 141]:
		_stripe(x, 60 + x % 7, 1, 4, "93bb46")
		_stripe(x - 1, 60 + x % 7, 3, 2, "ffcf71")
	for point in [Vector2i(67, 17), Vector2i(60, 31), Vector2i(117, 9), Vector2i(119, 35)]:
		_stripe(point.x, point.y - 2, 1, 5, "fff7c7")
		_stripe(point.x - 1, point.y, 3, 1, "fff7c7")
	var extent := portrait.get_size() * 2.0
	draw_texture_rect(portrait, Rect2(Vector2(92, 23) - extent * 0.5, extent), false)
