extends RefCounted
## Water queries shared by the shore animals and the lake fish.

const TURNS := [0.55, -0.55, 1.08, -1.08, 1.65, -1.65, PI]


static func water(terrain: Node, point: Vector2, depth: float) -> bool:
	return Rect2(-22.8, -17.8, 39.6, 29.6).has_point(point) and (terrain == null or terrain.height_at(point.x, point.y) < -depth)


static func heading(terrain: Node, point: Vector2, desired: Vector2, depth: float, distance: float) -> Vector2:
	if water(terrain, point + desired * distance, depth):
		return desired
	for turn: float in TURNS:
		var other := desired.rotated(turn)
		if water(terrain, point + other * distance, depth):
			return other
	return Vector2.ZERO


static func forage(terrain: Node, point: Vector2, radius: float, depth: float, rng: RandomNumberGenerator, bounds: Rect2) -> Vector2:
	for i in 10:
		var offset := Vector2.from_angle(rng.randf_range(-PI, PI)) * rng.randf_range(radius * 0.3, radius)
		var candidate := point + offset
		if bounds.has_point(candidate) and water(terrain, candidate, depth):
			return candidate
	return point
