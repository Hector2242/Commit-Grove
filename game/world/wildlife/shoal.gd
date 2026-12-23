extends RefCounted
## Shared fishing state for the bear and the water simulation.
var seed_value: int
var enabled := true


class Encounter:
	var selected := -1
	var strike := INF
	var hooked := false
	var target := Vector3.ZERO


func _init(session: int) -> void:
	seed_value = session
