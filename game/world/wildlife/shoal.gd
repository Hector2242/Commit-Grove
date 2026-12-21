extends RefCounted
## One moving shoal shared by the route planner and the renderer.
const INTERVAL := 5.7
const REACH := 2.06
const START := 8.62
var seed_value: int
var enabled := true


class Encounter:
	var selected := -1
	var strike := INF
	var hooked := false
	var target := Vector3.ZERO


func _init(session: int) -> void:
	seed_value = session


func arrives(i: int) -> float:
	return START + INTERVAL * i + ((hash(Vector2i(seed_value, i)) % 100) - 50) * 0.012


func swim(i: int, t: float) -> Vector3:
	var u := t - arrives(i)
	var k := hash(Vector2i(i, seed_value + 37))
	var speed := 1.08 + (k % 29) * 0.013
	var lane := -9.94 + (k % 100) * 0.006
	var x := 1.98 + minf(u, 0.0) * speed + 1.38 * sin(maxf(0.0, u) * 1.06)
	var z := lane + 0.245 * u * u + 0.08 * sin(2.23 * u)
	var leap := maxf(0.0, 1.0 - pow((u + 0.33) / 0.54, 2.0))
	return Vector3(x, 0.044 + leap * (0.28 + (k % 23) * 0.012), z)


# Evaluate fish in time order. A fish on the outside edge of the
# strike cone may still get away between the windup and contact.
func survey(leg) -> Encounter:
	var result := Encounter.new()
	if not leg.fishing or not enabled:
		return result
	var ready: float = leg.finish() - leg.pause
	var yaw: float = leg.sample(ready).z
	var first := floori((ready - START) / INTERVAL)
	for i in range(first, first + 4):
		var when := arrives(i)
		if when < ready + 1.7 or when > leg.finish() - 3.63:
			continue
		var p := swim(i, when - 0.19)
		var to_fish := Vector2(p.x, p.z) - Vector2(leg.goal)
		if to_fish.length() > REACH + 0.27 or absf(angle_difference(yaw, atan2(to_fish.x, to_fish.y))) > 0.67:
			continue
		result.selected = i
		result.strike = when
		result.target = swim(i, result.strike)
		var reach := Vector2(result.target.x, result.target.z) - Vector2(leg.goal)
		result.hooked = reach.length() <= REACH and result.target.y > 0.08
		if not result.hooked:
			var edge := Vector2(leg.goal) + reach.limit_length(REACH - 0.08)
			result.target = Vector3(edge.x, 0.11, edge.y)
		break
	return result
