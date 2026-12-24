extends RefCounted
## What the ground is like for something that walks on it. One grid covers the whole valley, so an
## animal can plan a way from anywhere to anywhere: around the pond, between the stones and the
## trunks, and through shallow water if it does not mind wet feet. Nobody owns a part of it.
const World := preload("res://world/world.gd")
const Rocks := preload("res://world/rocks/rocks.gd")
const Habitats := preload("res://world/habitats/habitats.gd")
const Burrows := preload("res://world/ecology/understory.gd")
const AREA := Rect2(-15.5, -25.0, 34.5, 36.5)
const CELL := 0.5
## The middle of the front meadow. Everything worth walking to can be reached from here.
const HUB := Vector2(0.0, 7.6)
const EYE := Vector3(0.0, 12.0, 30.65)
## How wide a body the three path maps leave room for, in meters from its middle.
const WIDTHS := [0.34, 0.52, 0.80]

var terrain: Node
var columns := int(AREA.size.x / CELL)
var rows := int(AREA.size.y / CELL)
## Meters from each cell to the nearest thing that stops a walker, up to three.
var room := PackedFloat32Array()
## The same for the big waders, who also walk in the shallows.
var wade := PackedFloat32Array()
## How well a cell shows on screen, from 0 to 1.
var stage := PackedFloat32Array()
## 1 where no trunk and no leaves stand between the viewer and a body on this cell, down to 0.
var open := PackedFloat32Array()
## 1 where leaves would cover a body. A trunk hides it too, but only for two steps.
var leafy := PackedFloat32Array()
var maps: Array[AStarGrid2D] = []
var wading_maps: Array[AStarGrid2D] = []
## Trunks and stones as x, z and radius. Eyes cannot look through them either.
var solids: Array[Vector3] = []
## The trunks alone. They are tall enough to hide whoever walks behind them.
var stems: Array[Vector3] = []
## Fir skirts, stones and tall plants between the viewer and the ground, as [x, z, lowest, highest,
## half width, shape]. An animal behind one is a headless rump, so nobody stays there for long.
enum Veil { SKIRT, BOULDER }
var veils: Array[Array] = []
## The same, sorted by the directions they lie in, left to right. Only a few can hide any one place.
var fans: Array[Array] = []
const FAN := 0.02
const FANS := 70
## The crowns and boughs of the garden's trees, seen from where the viewer sits.
var shades: Array[Shade] = []
## Shoreline places to drink from, as x, z and the direction of the water.
var banks: Array[Vector3] = []


## What one tree hides. The viewer never moves, so its leaves and boughs are drawn once into a few small
## pictures, one behind the other: a deer below the crown stands in front of half the leaves.
class Shade:
	const STEP := 0.005
	const LAYERS := 4
	var corner := Vector2(INF, INF)
	var size := Vector2i.ZERO
	var near := 0.0
	var thick := 1.0
	var pictures: Array[PackedFloat32Array] = []

	## `parts` are the middles and radii of sprays and pieces of wood, in the world.
	func _init(parts: PackedVector4Array) -> void:
		var top := Vector2(-INF, -INF)
		var back := INF
		near = -INF
		for part in parts:
			var at := sight(Vector3(part.x, part.y, part.z))
			corner = corner.min(at)
			top = top.max(at)
			near = maxf(near, part.z)
			back = minf(back, part.z)
		corner -= Vector2(0.03, 0.03)
		size = Vector2i(((top + Vector2(0.03, 0.03) - corner) / STEP).ceil())
		thick = maxf(0.4, (near - back) / LAYERS)
		for layer in LAYERS:
			var picture := PackedFloat32Array()
			picture.resize(size.x * size.y)
			pictures.append(picture)
		for part in parts:
			var layer := clampi(int((near - part.z) / thick), 0, LAYERS - 1)
			var middle := (sight(Vector3(part.x, part.y, part.z)) - corner) / STEP
			var wide: float = part.w / (EYE.z - part.z) / STEP
			for y in range(maxi(0, floori(middle.y - wide)), mini(size.y, ceili(middle.y + wide) + 1)):
				for x in range(maxi(0, floori(middle.x - wide)), mini(size.x, ceili(middle.x + wide) + 1)):
					var gap := Vector2(x + 0.5, y + 0.5).distance_to(middle)
					if gap < wide + 0.5:
						var i := y * size.x + x
						# Light comes through a single spray, but not through three.
						pictures[layer][i] = 1.0 - (1.0 - pictures[layer][i]) * lerpf(0.30, 1.0, smoothstep(wide - 0.5, wide + 0.5, gap))

	static func sight(point: Vector3) -> Vector2:
		return Vector2(point.x - EYE.x, point.y - EYE.y) / (EYE.z - point.z)

	## 1 if it hides whatever is this far back in the direction `toward`.
	func covers(toward: Vector2, z: float) -> float:
		var at := (toward - corner) / STEP
		if at.x < 0.0 or at.y < 0.0 or at.x >= size.x or at.y >= size.y or z > near:
			return 0.0
		var i := int(at.y) * size.x + int(at.x)
		var through := 1.0
		for layer in LAYERS:
			if near - thick * (layer + 0.5) < z + 0.3:
				break
			through *= 1.0 - pictures[layer][i]
		return 1.0 - through


func _init(ground: Node, trunks: Array[Vector3] = [], crowns: Array[Array] = [], trees: Array[PackedVector4Array] = []) -> void:
	terrain = ground
	rebuild(trunks, crowns, trees)


## Takes over a map that was drawn in the background. Everybody keeps walking on this one.
func adopt(other) -> void:
	room = other.room
	wade = other.wade
	stage = other.stage
	open = other.open
	leafy = other.leafy
	maps = other.maps
	wading_maps = other.wading_maps
	solids = other.solids
	stems = other.stems
	veils = other.veils
	fans = other.fans
	shades = other.shades
	banks = other.banks


func rebuild(trunks: Array[Vector3], crowns: Array[Array] = [], trees: Array[PackedVector4Array] = []) -> void:
	veils = crowns
	fans.clear()
	for i in FANS:
		fans.append([])
	for veil in veils:
		var gone: float = EYE.z - float(veil[1])
		var middle: float = (float(veil[0]) - EYE.x) / gone
		var spread: float = 1.3 * (float(veil[4]) + 0.25) / gone
		for i in range(fan_at(middle - spread), fan_at(middle + spread) + 1):
			fans[i].append(veil)
	shades.assign(trees.map(func(parts: PackedVector4Array) -> Shade: return Shade.new(parts)))
	stems = trunks
	solids.clear()
	for rock: Array in Rocks.PLACED:
		solids.append(Vector3(rock[1], rock[2], float(rock[3]) * 0.43))
	solids.append_array(trunks)
	var dry := PackedByteArray()
	var wet := PackedByteArray()
	dry.resize(columns * rows)
	wet.resize(columns * rows)
	stage.resize(columns * rows)
	open.resize(columns * rows)
	leafy.resize(columns * rows)
	for row in rows:
		for column in columns:
			var i := row * columns + column
			var p := center(column, row)
			var height: float = terrain.height_at(p.x, p.y)
			var steep: float = terrain.steepness_at(p.x, p.y)
			var blocked := steep > (0.34 if height > 0.3 else 0.44) or height > 4.2
			for solid in solids:
				if p.distance_squared_to(Vector2(solid.x, solid.y)) < solid.z * solid.z:
					blocked = true
					break
			for bed: Vector2 in Habitats.BANKS:
				blocked = blocked or p.distance_squared_to(bed) < 0.72
			dry[i] = int(not blocked and height > 0.24)
			wet[i] = int(not blocked and height > -0.34)
			stage[i] = shown(p, height, i)
	room = distances(dry)
	wade = distances(wet)
	# A pocket behind a boulder that no one can walk out of is no place to go.
	for field: PackedFloat32Array in [room, wade]:
		var joined := reached_from(HUB, field, float(WIDTHS[0]) + 0.18)
		for i in field.size():
			if not joined[i]:
				field[i] = minf(field[i], 0.12)
	maps = path_maps(room)
	wading_maps = path_maps(wade)
	find_banks()


func center(column: int, row: int) -> Vector2:
	return AREA.position + Vector2(column + 0.5, row + 0.5) * CELL


func cell(p: Vector2) -> Vector2i:
	var at := (p - AREA.position) / CELL
	return Vector2i(clampi(int(at.x), 0, columns - 1), clampi(int(at.y), 0, rows - 1))


## Distance to the nearest blocked cell, by two sweeps over the grid.
func distances(open: PackedByteArray) -> PackedFloat32Array:
	var far := PackedFloat32Array()
	far.resize(open.size())
	for i in open.size():
		far[i] = 3.0 if open[i] else 0.0
	var straight := CELL
	var slant := CELL * 1.4142
	for sweep in 2:
		for step in open.size():
			var i := step if sweep == 0 else open.size() - 1 - step
			if far[i] <= 0.0:
				continue
			var column := i % columns
			var row := i / columns
			var side := -1 if sweep == 0 else 1
			# The rim of the map counts as a wall.
			var best := far[i]
			for near: Vector3 in [Vector3(side, 0, straight), Vector3(0, side, straight), Vector3(side, side, slant), Vector3(-side, side, slant)]:
				var c := column + int(near.x)
				var r := row + int(near.y)
				var there := far[r * columns + c] if c >= 0 and c < columns and r >= 0 and r < rows else 0.0
				best = minf(best, there + near.z)
			far[i] = best
	return far


## Every cell that can be walked to from `start` with this much room.
func reached_from(start: Vector2, clear: PackedFloat32Array, width: float) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(clear.size())
	var first := cell(start)
	var queue := PackedInt32Array([first.y * columns + first.x])
	seen[queue[0]] = 1
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var c := i % columns + step.x
			var r := i / columns + step.y
			var next := r * columns + c
			if c < 0 or r < 0 or c >= columns or r >= rows or seen[next] or clear[next] < width:
				continue
			seen[next] = 1
			queue.append(next)
	return seen


func path_maps(clear: PackedFloat32Array) -> Array[AStarGrid2D]:
	var result: Array[AStarGrid2D] = []
	for width: float in WIDTHS:
		var map := AStarGrid2D.new()
		map.region = Rect2i(0, 0, columns, rows)
		map.cell_size = Vector2.ONE * CELL
		map.offset = AREA.position + Vector2.ONE * CELL * 0.5
		map.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		map.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		map.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		map.update()
		var joined := reached_from(HUB, clear, width + 0.18)
		for i in clear.size():
			var id := Vector2i(i % columns, i / columns)
			if not joined[i]:
				map.set_point_solid(id)
				continue
			# Keep a little off the walls where there is room, and out of the water where there is not.
			var toll := 1.0 + 1.6 * smoothstep(width + 1.1, width + 0.2, clear[i])
			# Nobody likes twigs in the face, and nobody likes to watch a headless elk, least of all a
			# bear without a face. The little ones slip through, but not by choice.
			toll += (1.4 if width <= float(WIDTHS[0]) else (4.0 if width <= float(WIDTHS[1]) else 9.0)) * leafy[i]
			var p := center(id.x, id.y)
			for den: Vector2 in Burrows.DENS:
				# A hoof in a rabbit hole is a broken leg. Everybody walks round it who can.
				toll += 9.0 * (1.0 - smoothstep(0.55, 0.95, p.distance_to(den)))
			if terrain.height_at(p.x, p.y) < 0.12:
				# A bear does not mind wet feet. The smallest only go in as far as they must.
				toll += 1.3 if width > float(WIDTHS[0]) else 9.0
			map.set_point_weight_scale(id, toll)
		result.append(map)
	return result


func find_banks() -> void:
	banks.clear()
	for row in rows:
		for column in columns:
			var i := row * columns + column
			var p := center(column, row)
			var height: float = terrain.height_at(p.x, p.y)
			if room[i] < 0.45 or height < 0.26 or height > 0.62:
				continue
			# Which way is the water, and is it close enough to reach with the muzzle?
			var lowest := INF
			var toward := 0.0
			for k in 16:
				var angle := TAU * k / 16.0
				var tip := p + Vector2(sin(angle), cos(angle)) * 1.15
				var level: float = terrain.height_at(tip.x, tip.y)
				if level < lowest:
					lowest = level
					toward = angle
			if lowest < -0.03 and lowest > -0.8:
				banks.append(Vector3(p.x, p.y, toward))


## Whether an animal standing here is on screen, and how prominent it is.
func shown(p: Vector2, height: float, i: int) -> float:
	var eye := Vector3(p.x, height + 0.8, p.y) - EYE
	var pitch := deg_to_rad(-13.56)
	var forward := Vector3(0.0, sin(pitch), -cos(pitch))
	var depth := eye.dot(forward)
	var up := Vector3(0.0, cos(pitch), sin(pitch))
	var x := eye.x / depth / (tan(deg_to_rad(16.5)) * 1.7778)
	var y := eye.dot(up) / depth / tan(deg_to_rad(16.5))
	var inside := smoothstep(1.0, 0.86, absf(x)) * smoothstep(-0.98, -0.86, y) * smoothstep(1.0, 0.8, y)
	# The oak and its neighbors hide what walks behind them.
	open[i] = clear_of_trunks(p)
	if open[i] < 0.75:
		inside *= 0.35
	if inside > 0.02:
		var hidden := 0.0
		for tall: float in [0.45, 1.05, 1.65]:
			hidden += veiled(Vector3(p.x, height + tall, p.y)) / 3.0
		inside *= 1.0 - 0.86 * hidden
		open[i] *= 1.0 - hidden
		leafy[i] = hidden
	return inside * lerpf(1.0, 0.62, smoothstep(26.0, 52.0, depth))


## 0 for whoever is right behind a big trunk, 1 beside it.
func clear_of_trunks(p: Vector2) -> float:
	var clear := 1.0
	var sight := Vector2(EYE.x, EYE.z)
	for solid in stems:
		if solid.y > p.y + 0.4 and solid.z > 0.38:
			var middle := Vector2(solid.x, solid.y)
			var gap := Geometry2D.get_closest_point_to_segment(middle, p, sight).distance_to(middle)
			clear = minf(clear, smoothstep(solid.z * 0.9, solid.z + 0.35, gap))
	return clear


## True if the ground itself rises between the viewer and something this tall: a hollow, a ditch, the
## foot of a bank. Nobody sees a raccoon down there.
func sunken(p: Vector2, tall: float) -> bool:
	var top := Vector3(p.x, maxf(0.0, terrain.height_at(p.x, p.y)) + tall, p.y)
	var way := EYE - top
	way /= Vector2(way.x, way.z).length()
	for k in range(1, 12):
		var on_way := top + way * k * 0.32
		if terrain.height_at(on_way.x, on_way.z) > on_way.y - 0.03:
			return true
	return false


func fan_at(side: float) -> int:
	return clampi(int(side / FAN + FANS * 0.5), 0, FANS - 1)


## 1 where leaves stand between the viewer and this point.
func veiled(point: Vector3) -> float:
	var sight := Vector2(point.x - EYE.x, point.z - EYE.z)
	var most := 0.0
	var toward := Shade.sight(point)
	for shade in shades:
		most = maxf(most, shade.covers(toward, point.z))
	if most > 0.98:
		return most
	for veil: Array in fans[fan_at(toward.x)]:
		# Stems hide what is behind them or in among them.
		if veil[1] < point.z - (1.0 if veil[4] > 0.5 else 0.4):
			continue
		var off := Vector2(veil[0] - EYE.x, veil[1] - EYE.z)
		var along := clampf(off.dot(sight) / sight.length_squared(), 0.0, 1.0)
		var y := lerpf(EYE.y, point.y, along)
		if y < veil[2] or y > veil[3]:
			continue
		var share: float = (y - veil[2]) / (veil[3] - veil[2])
		var wide: float = veil[4]
		match veil[5]:
			Veil.SKIRT:
				wide *= 1.0 - share
			Veil.BOULDER:
				wide *= sqrt(maxf(0.0, 1.0 - pow(2.0 * share - 1.0, 2.0)))
		most = maxf(most, 1.0 - smoothstep(wide * 0.72, wide + 0.25, off.distance_to(sight * along)))
	return most


## How much of a body that stands here and faces `yaw` the viewer gets to see, from 0 to 1. The head
## counts for half of it: a bear with its face behind the oak is only a brown lump.
func showing(p: Vector2, yaw: float, fore: float, aft: float) -> float:
	var ahead := Vector2(sin(yaw), cos(yaw))
	var seen := 0.0
	for part: Vector2 in [Vector2(1.45 * fore, 0.52), Vector2(0.6 * fore, 0.18), Vector2(-0.2 * aft, 0.15), Vector2(-1.1 * aft, 0.15)]:
		var c := cell(p + ahead * part.x)
		seen += part.y * open[c.y * columns + c.x]
	return seen


## The same for one that stands or sits up here, facing `yaw`, this many meters tall: how much of its
## face and chest no leaves and no trunk cover.
func towering(p: Vector2, tall: float, yaw: float) -> float:
	var ground: float = maxf(0.0, terrain.height_at(p.x, p.y))
	var face := p + Vector2(sin(yaw), cos(yaw)) * 0.45
	var seen := minf(clear_of_trunks(p), clear_of_trunks(face))
	for share: float in [1.0, 0.82, 0.64]:
		seen = minf(seen, 1.0 - veiled(Vector3(face.x, ground + tall * share, face.y)))
	return seen


func openness(p: Vector2) -> float:
	var c := cell(p)
	return open[c.y * columns + c.x]


func on_stage(p: Vector2) -> float:
	var c := cell(p)
	return stage[c.y * columns + c.x] if AREA.has_point(p) else 0.0


func room_at(p: Vector2, wades := false) -> float:
	if not AREA.has_point(p):
		return 0.0
	# Blend the four nearest cells, or a walker along a wall would feel steps in it.
	var at := (p - AREA.position) / CELL - Vector2(0.5, 0.5)
	var column := clampi(int(floorf(at.x)), 0, columns - 2)
	var row := clampi(int(floorf(at.y)), 0, rows - 2)
	var u := clampf(at.x - column, 0.0, 1.0)
	var v := clampf(at.y - row, 0.0, 1.0)
	var field := wade if wades else room
	var i := row * columns + column
	return lerpf(lerpf(field[i], field[i + 1], u), lerpf(field[i + columns], field[i + columns + 1], u), v)


func fits(p: Vector2, width: float, wades := false) -> bool:
	return room_at(p, wades) >= width


## True if a body this wide can walk the straight line.
func clear_line(a: Vector2, b: Vector2, width: float, wades := false) -> bool:
	var steps := maxi(1, ceili(a.distance_to(b) / 0.3))
	for i in range(1, steps + 1):
		if room_at(a.lerp(b, float(i) / steps), wades) < width:
			return false
	return true


## True if nothing solid stands between two pairs of eyes.
func can_see(a: Vector2, b: Vector2) -> bool:
	for solid in solids:
		if solid.z > 0.6 and Geometry2D.get_closest_point_to_segment(Vector2(solid.x, solid.y), a, b).distance_to(Vector2(solid.x, solid.y)) < solid.z * 0.8:
			if a.distance_to(Vector2(solid.x, solid.y)) > solid.z + 0.3 and b.distance_to(Vector2(solid.x, solid.y)) > solid.z + 0.3:
				return false
	return true


## The nearest cell to `p` where this body fits.
func nearest(p: Vector2, map: AStarGrid2D) -> Vector2i:
	var c := cell(p)
	if not map.is_point_solid(c):
		return c
	for ring in range(1, 9):
		var best := Vector2i(-1, -1)
		var gap := INF
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) != ring:
					continue
				var id := c + Vector2i(dx, dy)
				if id.x < 0 or id.y < 0 or id.x >= columns or id.y >= rows or map.is_point_solid(id):
					continue
				var far := center(id.x, id.y).distance_squared_to(p)
				if far < gap:
					gap = far
					best = id
		if best.x >= 0:
			return best
	return c


## A way from `a` to `b` for a body of this width, with the corners taken out. `others` are bodies
## that stand in the way for now, as x, z and radius. Empty if there is no way.
func way(a: Vector2, b: Vector2, size: int, wades := false, others: Array[Vector3] = []) -> PackedVector2Array:
	var map: AStarGrid2D = (wading_maps if wades else maps)[size]
	var from := nearest(a, map)
	var to := nearest(b, map)
	var changed := {}
	for other in others:
		var reach := other.z + float(WIDTHS[size]) + 0.35
		var low := cell(Vector2(other.x - reach, other.y - reach))
		var high := cell(Vector2(other.x + reach, other.y + reach))
		for row in range(low.y, high.y + 1):
			for column in range(low.x, high.x + 1):
				var id := Vector2i(column, row)
				if changed.has(id) or map.is_point_solid(id) or center(column, row).distance_to(Vector2(other.x, other.y)) > reach:
					continue
				changed[id] = map.get_point_weight_scale(id)
				map.set_point_weight_scale(id, changed[id] + 14.0)
	var points := map.get_point_path(from, to, true)
	for id: Vector2i in changed:
		map.set_point_weight_scale(id, changed[id])
	# The last steps may be tighter than the way there: up to the water's edge, or in beside a tree.
	var snug := map.is_point_solid(cell(b)) and not points.is_empty() and clear_line(points[points.size() - 1], b, 0.16, wades)
	if points.size() < 2:
		return PackedVector2Array([a, b]) if a.distance_to(b) < 1.6 and clear_line(a, b, 0.16, wades) else PackedVector2Array()
	points[0] = a
	if not map.is_point_solid(cell(b)):
		points[points.size() - 1] = b
	points = straighten(points, float(WIDTHS[size]) * 0.92, wades, others)
	if snug:
		points.append(b)
	return points


## What is wrong with this place for a walker: leaves before its face, or a burrow under its feet.
func bother(p: Vector2) -> float:
	var c := cell(p)
	var much := leafy[c.y * columns + c.x]
	for den: Vector2 in Burrows.DENS:
		much += 3.0 * (1.0 - smoothstep(0.55, 0.95, p.distance_to(den)))
	return much


## The same, added up along a straight line.
func bother_along(a: Vector2, b: Vector2) -> float:
	var far := a.distance_to(b)
	var steps := maxi(1, ceili(far / CELL))
	var sum := 0.0
	for k in steps:
		sum += bother(a.lerp(b, (k + 0.5) / steps))
	return sum * far / steps


## Pull the string tight: keep only the corners the line of sight needs, and those that lead round
## something nobody likes to walk through.
func straighten(points: PackedVector2Array, width: float, wades: bool, others: Array[Vector3]) -> PackedVector2Array:
	var result := PackedVector2Array([points[0]])
	var borne := PackedFloat32Array([0.0])
	for k in range(1, points.size()):
		borne.append(borne[k - 1] + bother_along(points[k - 1], points[k]))
	var i := 0
	while i < points.size() - 1:
		var next := i + 1
		for j in range(mini(points.size() - 1, i + 26), i + 1, -1):
			var free := clear_line(points[i], points[j], width, wades)
			for other in others:
				if not free:
					break
				var middle := Vector2(other.x, other.y)
				var least := minf(other.z + width + 0.2, minf(points[i].distance_to(middle), points[j].distance_to(middle)) - 0.05)
				free = Geometry2D.get_closest_point_to_segment(middle, points[i], points[j]).distance_to(middle) >= least
			if free and bother_along(points[i], points[j]) <= borne[j] - borne[i] + 0.35:
				next = j
				break
		result.append(points[next])
		i = next
	return result


## A random open place no more than `reach` from `middle`, or INF.
func somewhere(middle: Vector2, reach: float, width: float, dice: RandomNumberGenerator, tries := 14) -> Vector2:
	for i in tries:
		var p := middle + Vector2.from_angle(dice.randf() * TAU) * sqrt(dice.randf()) * reach
		if fits(p, width):
			return p
	return Vector2.INF
