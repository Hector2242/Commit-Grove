extends Node3D
## The bear tracks live fish from the bank. Its paw can miss as fish turn or dive.
const Shoal := preload("res://world/wildlife/shoal.gd")
const Swimmer := preload("res://world/wildlife/swimmer.gd")
const WINDUP := 1.24
const PAD_REACH := 2.14
## How long it stands there with the fish crosswise in its jaws, so that everybody can see it.
const SAVOR := 1.5
var swimmer: Swimmer
var shoal: Shoal
var run: Node3D
var pass_by := Shoal.Encounter.new()
var now := 0.0
var steer := 0.0
var plunge := 0.0
var focus := 0.0
var chew := 0.0
var lift := 0.0
var splash := 0.0
var mouth := Vector3.ZERO
var last_seen := Vector3.INF
var velocity := Vector3.ZERO
var resolved := false
## The whole body goes into it: up off the forepaws first, then down and forward into the water,
## and a hard shake afterwards.
var rear := 0.0
var lunge := 0.0
var shiver := 0.0
## 1 while it straightens up with the fish crosswise in its jaws, and the shake that kills it.
var proud := 0.0
var worry := 0.0
var drips := 0
var waves := 3
var next_search := 0.0
var luck := RandomNumberGenerator.new()
var watch_origin := Vector3.ZERO
## True while the bear stands over the shelf and still has room for another.
var fishing := false
var grip_point := Vector3.ZERO


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	swimmer = Swimmer.new()
	add_child(swimmer)


func busy() -> bool:
	return pass_by.selected >= 0 and since_strike() < 3.2


## Seconds since the strike, as far as the show is concerned. It nearly stands still while the bear
## enjoys its catch.
func since_strike() -> float:
	var age := now - pass_by.strike
	if not pass_by.hooked or age < 0.94:
		return age
	return 0.94 + 0.10 * (age - 0.94) / SAVOR if age < 0.94 + SAVOR else age - SAVOR + 0.10


func sample(t: float, body: Node3D) -> void:
	if t < now or (not shoal.enabled and not resolved):
		pass_by = Shoal.Encounter.new()
		next_search = t
	var dt := t - now
	now = t
	var age := since_strike()
	var can_watch: bool = run != null and shoal.enabled and fishing
	var origin := Vector3(body.global_position.x, 0.0, body.global_position.z)
	watch_origin = origin
	if pass_by.selected < 0 or age > 3.12:
		if can_watch and t >= next_search:
			next_search = t + 0.14
			# It stands half turned to the water, but its eyes go all round, and it turns to what it sees.
			var facing := body.global_basis.z
			var target: int = run.prey_at(origin, PAD_REACH + 0.56, atan2(facing.x, facing.z) * 0.3)
			if target >= 0:
				pass_by = Shoal.Encounter.new()
				pass_by.selected = target
				pass_by.strike = t + WINDUP
				pass_by.target = run.prey_position(target)
				last_seen = pass_by.target
				velocity = Vector3.ZERO
				resolved = false
				age = -WINDUP
	elif age < -0.21:
		var live: Vector3 = run.prey_position(pass_by.selected)
		if live != Vector3.INF and dt > 0.0:
			velocity = velocity.lerp((live - last_seen).limit_length(dt * 2.5) / dt, 0.25)
			last_seen = live
			var anticipation := clampf(0.29 + age * 0.32, 0.0, 0.23)
			var expected := live + velocity * anticipation
			pass_by.target = origin + (expected - origin).limit_length(PAD_REACH)
			pass_by.target.y = maxf(0.035, pass_by.target.y)
	focus = smoothstep(-WINDUP, -0.53, age) * (1.0 - smoothstep(1.84, 3.12, age))
	var local := body.to_local(pass_by.target)
	steer = 0.68 * tanh(atan2(local.x, local.z) * 2.03)
	plunge = smoothstep(-0.32, 0.0, age) * (1.0 - smoothstep(0.14, 0.76, age))
	lift = smoothstep(0.11, 0.78, age) * (1.0 - smoothstep(2.56, 3.08, age))
	chew = 0.0
	if pass_by.hooked and age > 1.29 and age < 2.92:
		chew = (0.5 - 0.5 * cos(12.4 * (age - 1.29))) * (1.0 - smoothstep(2.36, 2.92, age))
	splash = smoothstep(-0.025, 0.072, age) * (1.0 - smoothstep(0.10, 0.69, age))
	rear = smoothstep(-1.06, -0.46, age) * (1.0 - smoothstep(-0.20, 0.02, age))
	lunge = smoothstep(-0.24, 0.03, age) * (1.0 - smoothstep(0.55, 1.55, age)) - 0.30 * rear
	proud = 0.0
	worry = 0.0
	if pass_by.hooked and age > 0.0:
		proud = smoothstep(0.24, 0.62, age) * (1.0 - smoothstep(1.12, 1.66, age))
		# It shakes the water out of its fur and the life out of the fish: once hard, once more on the
		# other side, and between the two it stands and shows what it has. Then it chews and swallows.
		var since := t - pass_by.strike
		var shake_now := maxf(smoothstep(1.3, 0.2, since - 0.94), smoothstep(1.72, 1.90, since) * smoothstep(2.74, 2.34, since))
		worry = smoothstep(0.50, 0.66, age) * (1.0 - smoothstep(1.12, 1.34, age)) * sin(since * 21.0) * shake_now
	var after := 2.72 if pass_by.hooked else 1.18
	shiver = smoothstep(after, after + 0.14, age) * (1.0 - smoothstep(after + 0.62, after + 1.02, age))


func present() -> void:
	var age := since_strike()
	if run and age >= 0.0 and pass_by.selected >= 0 and not resolved:
		resolved = true
		var live: Vector3 = run.prey_position(pass_by.selected)
		# Three times out of four. The jaws close wherever the fish has got to in the meantime.
		if live != Vector3.INF and live.y > -0.45 and watch_origin.distance_to(live) <= PAD_REACH + 0.25 and luck.randf() < 0.76:
			pass_by.hooked = run.take_prey(pass_by.selected, mouth, 0.95)
			if pass_by.hooked:
				grip_point = live
		run.startle(pass_by.target)
		run.splashes.append(Vector4(pass_by.target.x, 0.0, pass_by.target.z, 1.9))
		waves = 0
		next_search = now + (5.5 + SAVOR if pass_by.hooked else 2.8)
		drips = 0
	# Water pours off the muzzle on the way up, and flies off the coat in the shake.
	if run and resolved and pass_by.selected >= 0:
		var spill: Array[Vector2] = [Vector2(0.16, 0.8), Vector2(0.42, 0.5), Vector2(0.74, 0.3), Vector2(1.10, 0.2), Vector2(1.42, 0.35), Vector2(1.62, 0.30)]
		while drips < spill.size() and age > spill[drips].x:
			var off := Vector2(sin(drips * 2.4), cos(drips * 3.1)) * (0.12 + 0.11 * drips)
			run.splashes.append(Vector4(pass_by.target.x + off.x, 0.0, pass_by.target.z + absf(off.y), spill[drips].y))
			drips += 1
		# The hole it struck closes again and sends out ring after ring.
		while waves < 3 and age > 0.22 + 0.27 * waves:
			waves += 1
			run.splashes.append(Vector4(pass_by.target.x, 0.0, pass_by.target.z, 0.95 - 0.18 * waves))
	swimmer.visible = pass_by.hooked and age >= 0.0 and age < 2.49
	if swimmer.visible:
		var grip := grip_point.lerp(mouth, smoothstep(0.0, 0.14, age))
		# The fish is not done yet. It beats its tail in bursts.
		var beating := 1.5 * proud * sin((now - pass_by.strike) * 24.0) * smoothstep(-0.35, 0.45, sin((now - pass_by.strike) * 4.3))
		swimmer.swim(grip, velocity, age, 1.0 - smoothstep(1.44, 2.48, age), true, chew + 1.5 * beating)
