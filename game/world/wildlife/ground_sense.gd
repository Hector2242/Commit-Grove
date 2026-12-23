extends RefCounted
## Small local ground probes, shared by predators and fleeing ungulates.
const Rocks := preload("res://world/rocks/rocks.gd")
const Habitats := preload("res://world/habitats/habitats.gd")
var terrain: Node
var obstacles: Array[Vector3] = []
var bounds: Rect2


func _init(land: Node, area: Rect2) -> void:
	terrain = land
	bounds = area
	for rock in Rocks.PLACED:
		obstacles.append(Vector3(rock[1], rock[2], rock[3] * 0.43))
	for bank in Habitats.BANKS:
		obstacles.append(Vector3(bank.x, bank.y, 1.05))


func open(p: Vector2, width: float) -> bool:
	if not bounds.has_point(p) or terrain.height_at(p.x,p.y) <= 0.26 or terrain.steepness_at(p.x,p.y) >= 0.28:
		return false
	for rock in obstacles:
		if p.distance_squared_to(Vector2(rock.x,rock.y)) < (rock.z + width) ** 2:
			return false
	return true


func stance(p: Vector2, forward: Vector2, reach: float, width: float) -> bool:
	if not open(p, width):
		return false
	var across := forward.orthogonal() * width
	for foot: Vector2 in [p + forward * reach + across, p + forward * reach - across,
			p - forward * reach + across, p - forward * reach - across]:
		if terrain.height_at(foot.x,foot.y) < 0.14:
			return false
	return true


func clear_segment(a: Vector2, b: Vector2, reach: float, width: float) -> bool:
	var forward := a.direction_to(b)
	var samples := maxi(1,ceili(a.distance_to(b) / 0.43))
	for i in range(1,samples+1):
		if not stance(a.lerp(b,float(i)/samples),forward,reach,width):
			return false
	return true


func sight(a: Vector3, b: Vector3) -> bool:
	for i in range(1,6):
		var ray := a.lerp(b,float(i)/6.0)
		if terrain.height_at(ray.x, ray.z) + 0.19 > ray.y:
			return false
		for rock in obstacles:
			if Vector2(ray.x,ray.z).distance_squared_to(Vector2(rock.x,rock.y)) < rock.z * rock.z and ray.y < terrain.height_at(rock.x,rock.y) + rock.z:
				return false
	return true
