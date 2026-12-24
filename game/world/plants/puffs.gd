extends RefCounted
## Rebuilds a crown as round lobes of leaves. The leaf cards of the source mesh say where the
## foliage hangs; this gathers them into a few lobes and covers each one with sprays that turn to
## face the viewer in plant.gdshader. Each spray is lit like the lobe it sits on, so a crown reads
## as soft masses with light on top and shade below, instead of a tangle of crossing cards.
##
## Every corner stores the middle of its spray and its size in CUSTOM0, and how deep it sits in the
## crown in COLOR: red is open sky, green a value of the spray's own. The mesh also carries the list
## of its sprays as the metadata "sprays", for whoever needs to know what the crown hides.

## Lobes, sprays per lobe and the size of a spray in meters.
const SHAPES := {
	"oak_foliage": [21, 84, 0.70], "oak_foliage_young": [12, 52, 0.72], "oak_buds": [8, 9, 0.66],
	"cherry_foliage": [20, 74, 0.66], "cherry_foliage_young": [10, 36, 0.66], "cherry_buds": [9, 8, 0.56],
}


static func rebuild(mesh_name: String, source: Mesh) -> Mesh:
	if not SHAPES.has(mesh_name):
		return source
	var lobe_count: int = SHAPES[mesh_name][0]
	var each: int = SHAPES[mesh_name][1]
	var size: float = SHAPES[mesh_name][2]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(mesh_name)
	var cards := card_centers(source)
	var lobes := gather(cards, lobe_count, rng)
	var heart := source.get_aabb().get_center()
	heart.y = lerpf(source.get_aabb().position.y, heart.y, 0.7)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	var sprays := PackedVector4Array()
	var index := 0
	for lobe: Vector4 in lobes:
		var middle := Vector3(lobe.x, lobe.y, lobe.z)
		for i in each:
			# A spiral over the ball spaces the sprays evenly. A fifth of them fill its inside.
			var inner := i % 5 == 4
			var up := 1.0 - 2.0 * (i + 0.5) / each
			var turn := i * 2.399963 + lobe.x
			var out := Vector3(cos(turn) * sqrt(1.0 - up * up), up, sin(turn) * sqrt(1.0 - up * up))
			# No lobe is a ball. It has shoulders and dents of its own, and here and there a twig has
			# outgrown the rest and stands clear of it.
			var lump := 1.0 + 0.11 * sin(turn * 2.0 + lobe.z * 3.0) * sqrt(1.0 - up * up) + 0.07 * sin(turn * 3.0 + up * 4.0 + lobe.y * 5.0)
			var stray := not inner and rng.randf() < 0.07
			var spot := middle + out * Vector3(1.0, 0.82, 1.0) * lobe.w * lump * (0.45 if inner else (rng.randf_range(1.03, 1.18) if stray else rng.randf_range(0.80, 1.0)))
			# Drop what another lobe swallows whole.
			var buried := false
			var shade := 1.0
			for other: Vector4 in lobes:
				var gap := spot.distance_to(Vector3(other.x, other.y, other.z)) / other.w
				if other != lobe and gap < 0.62:
					buried = true
				# Another lobe overhead keeps the sky off this one.
				if other.y > spot.y + 0.3:
					var side := Vector2(other.x - spot.x, other.z - spot.z).length() / other.w
					shade = minf(shade, lerpf(0.30, 1.0, smoothstep(0.35, 1.25, side)))
			if buried:
				continue
			var light := (out * 0.72 + (spot - heart).normalized() * 0.45 + Vector3.UP * 0.12).normalized()
			var open := clampf((0.38 if inner else 1.0) * shade * (0.62 + 0.38 * smoothstep(-0.7, 0.5, up)), 0.0, 1.0)
			var spray := size * rng.randf_range(0.78, 1.16) * (0.9 if inner else (0.84 if stray else 1.0))
			var own := rng.randf()
			var tile := Vector2(rng.randi() % 2, rng.randi() % 2) * 0.5
			sprays.append(Vector4(spot.x, spot.y, spot.z, spray * 0.5))
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				surface.set_custom(0, Color(spot.x, spot.y, spot.z, spray * 0.5))
				surface.set_color(Color(open, own, 0.0))
				surface.set_normal(light)
				surface.set_uv(tile + Vector2(corner.x * 0.5 + 0.5, 0.5 - corner.y * 0.5) * 0.5)
				surface.add_vertex(spot + Vector3(corner.x, corner.y, 0.0) * spray * 0.5)
			for step in [0, 2, 1, 0, 3, 2]:
				surface.add_index(index + step)
			index += 4
	var crown := surface.commit()
	crown.set_meta("sprays", sprays)
	return crown


static func card_centers(source: Mesh) -> PackedVector3Array:
	var arrays := source.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var middles := PackedVector3Array()
	for i in range(0, indices.size() - 5, 6):
		middles.append((points[indices[i]] + points[indices[i + 1]] + points[indices[i + 2]] + points[indices[i + 4]]) * 0.25)
	return middles


## Splits the cards into lobes: each card joins the nearest middle, and the middles move to the
## heart of their cards until they settle. Returns x, y, z and radius.
static func gather(cards: PackedVector3Array, count: int, rng: RandomNumberGenerator) -> Array[Vector4]:
	var middles := PackedVector3Array([cards[rng.randi() % cards.size()]])
	while middles.size() < count:
		var farthest := 0.0
		var pick := cards[0]
		for card in cards:
			var gap := INF
			for middle in middles:
				gap = minf(gap, card.distance_squared_to(middle))
			if gap > farthest:
				farthest = gap
				pick = card
		middles.append(pick)
	var spread := PackedFloat32Array()
	for turn in 8:
		var sums := PackedVector3Array()
		var counts := PackedInt32Array()
		sums.resize(count)
		counts.resize(count)
		spread.resize(count)
		spread.fill(0.0)
		for card in cards:
			var best := 0
			for i in count:
				if card.distance_squared_to(middles[i]) < card.distance_squared_to(middles[best]):
					best = i
			sums[best] += card
			counts[best] += 1
			spread[best] += card.distance_to(middles[best])
		for i in count:
			if counts[i] > 0:
				middles[i] = sums[i] / counts[i]
				spread[i] /= counts[i]
	var lobes: Array[Vector4] = []
	for i in count:
		lobes.append(Vector4(middles[i].x, middles[i].y, middles[i].z, clampf(spread[i] * 1.46, 0.62, 1.85)))
	return lobes
