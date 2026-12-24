extends RefCounted
## When one animal turns in and gets up. The clock only names the moment. Walking home,
## lying down and waking all run on the animation clock, so nobody fades out on schedule.
## Each animal keeps its own variation, so a herd never settles on the same frame.

## Local hours as [turns in, gets up, most minutes either way]. Night animals turn in at dawn.
const HOURS := {
	"Squirrel": [19.95, 6.05, 12], "Goat": [20.35, 5.60, 17], "Duck": [20.50, 5.75, 12],
	"Bear": [20.85, 6.55, 15], "Elk": [21.10, 5.15, 15], "Buck": [21.25, 5.05, 14], "Doe": [21.30, 5.00, 14],
	"Rabbit": [21.60, 4.70, 14], "Chipmunk": [20.15, 6.20, 12],
	"Butterfly": [19.75, 6.75, 14], "Bumblebee": [19.55, 6.60, 14], "Dragonfly": [19.65, 6.90, 14],
	"Owl": [5.90, 19.20, 8], "Bat": [5.55, 19.70, 14], "Raccoon": [5.30, 20.20, 12], "Wolf": [5.80, 19.90, 9]
}
var turns_in: float
var gets_up: float


func _init(kind: String, who: int) -> void:
	var usual: Array = HOURS[kind]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s %d" % [kind, who])
	turns_in = usual[0] + rng.randf_range(-1.0, 1.0) * usual[2] / 60.0
	gets_up = usual[1] + rng.randf_range(-1.0, 1.0) * usual[2] / 60.0


func asleep(hour: float) -> bool:
	if turns_in > gets_up:
		return hour >= turns_in or hour < gets_up
	return hour >= turns_in and hour < gets_up
