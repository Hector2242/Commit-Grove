extends RefCounted
## What one animal wants, what it notices, and what it does about it. Every second or so the
## strongest need wins: food, water, rest, company, play or plain curiosity. It then picks a
## place anywhere in the valley that suits the need, walks there and stays as long as it likes.
## Danger interrupts anything. It remembers where it has grazed, where it was frightened and how
## that ended, and it only knows what it can see, hear or smell from where it stands.
const Creature := preload("res://world/wildlife/creature.gd")

## Who worries whom: from how many meters it takes notice, and from how many it gets out of the way.
const FEARS := {
	"Doe": {"Wolf": [13.0, 8.2], "Bear": [9.5, 5.8]},
	"Buck": {"Wolf": [12.5, 7.6], "Bear": [9.0, 5.6]},
	"Fawn": {"Wolf": [14.0, 9.5], "Bear": [10.5, 6.4]},
	"Calf": {"Wolf": [14.0, 9.0], "Bear": [10.5, 6.4]},
	"Elk": {"Wolf": [11.0, 5.0], "Bear": [9.5, 5.8]},
	"Wolf": {"Bear": [9.0, 4.2]},
	"Bear": {"Wolf": [11.0, 6.5]},
	"Raccoon": {"Wolf": [9.0, 6.0], "Bear": [6.0, 3.4], "Elk": [2.4, 1.3], "Buck": [2.2, 1.2], "Doe": [2.2, 1.2]},
}
## Stretches of ground worth a visit, as x, z and reach. The grazers tour them in their own order.
const PASTURES := [Vector3(-7.5, 7.2, 2.6), Vector3(-1.5, 7.6, 3.0), Vector3(5.5, 7.4, 2.8), Vector3(11.0, 5.2, 2.4),
	Vector3(12.8, 0.4, 2.4), Vector3(16.0, -3.6, 2.4), Vector3(15.4, -8.4, 2.2), Vector3(5.0, -12.6, 2.2),
	Vector3(3.0, -14.8, 1.8), Vector3(-12.6, 1.6, 1.8), Vector3(9.0, 2.8, 2.0), Vector3(-10.8, 6.0, 2.2), Vector3(-4.6, 6.4, 1.8)]
const HERD := ["Doe", "Buck", "Fawn"]

var life: Creature
var valley
var kind: String
var dice := RandomNumberGenerator.new()

var hunger := 0.5
var thirst := 0.3
var tired := 0.2
var curious := 0.4
var lonely := 0.0
var playful := 0.3
var fear := 0.0

var action := ""
## Things done since it last moved on. The grass is always greener after a few of them.
var stayed := 0
var stage := 0
var until := 0.0
var began := 0.0
var target := Vector2.INF
var partner: RefCounted
## The one it stays with, and how far it strays: x comfortable, y at most.
var leader: RefCounted
var tether := Vector2(3.0, 7.5)
var pasture := -1
var visited := {}
var eaten := {}
var scares: Array[Vector3] = []
var threat: Creature
var calm_until := -1.0
var listening_until := -1.0
## A sleeper that got up in the small hours stays up until then, and thinks of it again after.
var awake_until := -1.0
## The bush the bear or the raccoon looked at last.
var larder := 0
var dreaming := false
var next_stir := 0.0
var dabbled := 0
## Until then it does not try to join the others, because there was no way through a moment ago.
var apart_until := 0.0
## How long it has stood there with the bear between it and everything else.
var pinned := 0.0
## For the bear: how often somebody has asked him to move lately.
var stared_at := 0
var last_stare := -100.0
## Until then it stands its ground when the bear only shuffles about.
var made_way := 0.0
var to_hole := false
## When the bear will next put up with fishing, and when it will next pick a quarrel.
var next_fishing := 0.0
var next_quarrel := 0.0
var next_look := 0.0
var next_glance := 0.0
var bed := Vector2.INF
var bed_yaw := 0.0
var tries := 0
var route: Array[Vector2] = []
## The tree it scratches its back on. See valley.gd's post_for.
var post := {}
## Things worth knowing from outside: catches, drinks, howls.
var meals := 0
var next_hunt := 0.0
## Until then a wolf that has set the herd running keeps well away from it.
var berth_until := -1.0
## When a doe will next bolt at nothing, and when wings will next frighten this one.
var next_fright := 0.0
var next_call := 0.0
var lookout := Vector2.INF
var next_shadow := 0.0
## Where it has bolted from lately, as x, z and time. It does not run back there.
var bolted: Array[Vector3] = []
var hides_for := 0.0
var bolts := 0
var last_action := ""


func _init(body: Creature, hub, seed_value: int) -> void:
	life = body
	valley = hub
	kind = body.kind
	dice.seed = seed_value ^ (kind + " mind").hash()
	hunger = dice.randf_range(0.45, 0.8)
	thirst = dice.randf_range(0.1, 0.55)
	tired = dice.randf_range(0.05, 0.4)
	curious = dice.randf_range(0.2, 0.7)
	playful = dice.randf_range(0.2, 0.9)
	next_hunt = hub.time + dice.randf_range(35.0, 90.0)
	next_fright = hub.time + dice.randf_range(100.0, 330.0)


func now() -> float:
	return valley.time


## Down for the night, apart from the odd hour when it gets up to feed.
func turned_in() -> bool:
	return valley.asleep(kind) and now() > awake_until


func think(dt: float) -> void:
	wear(dt)
	if now() >= next_look:
		next_look = now() + 0.16 + 0.05 * dice.randf()
		notice()
	if kind == "Wolf":
		life.shy = 4.6 if now() < berth_until and action not in ["stalk", "chase"] else 1.6
	if pinned > 8.0 and kind not in ["Bear", "Wolf", "Raccoon"] and action in ["", "idle", "wary"]:
		start("slip")
	if action == "":
		choose()
	stay_together()
	match action:
		"idle": idle()
		"graze": graze()
		"drink": drink()
		"rest": rest()
		"sleep": sleep()
		"travel": travel()
		"follow": follow()
		"greet": greet()
		"play": play()
		"flee": flee()
		"yield": step_aside()
		"slip": slip_past()
		"wary": wary()
		"shelter": shelter()
		"thrash": thrash()
		"bugle": bugle()
		"fish": fish()
		"sit": sit()
		"stand": stand_tall()
		"rub": rub()
		"face off": face_off()
		"forage": forage()
		"patrol": patrol()
		"stalk": stalk()
		"chase": chase()
		"howl": howl()
		"wash": wash()
		"den": go_home()
		"gather": gather()
		_: finish()
	glance_about()


## A youngster that finds itself far from its mother drops everything and goes to her. If it does
## not, she looks up, calls and comes to fetch it.
func stay_together() -> void:
	if fear > 0.4 or turned_in():
		return
	if leader:
		if action in ["graze", "drink", "rest", "play", "idle", "greet", "wary"] and life.bed < 0.05 and life.at.distance_to(leader.life.at) > tether.y * 1.2 and leader.action != "sleep" and now() > apart_until:
			start("follow")
	elif action in ["graze", "drink", "travel", "idle", "thrash", "bugle"] and now() > next_call:
		next_call = now() + 1.0
		var child = valley.child_of(self)
		if child and child.kind != "Buck" and life.at.distance_to(child.life.at) > child.tether.y * 1.5 and child.action != "sleep":
			partner = child
			start("gather")


func gather() -> void:
	if not partner or not valley.about(partner.life):
		finish()
		return
	var other: Creature = partner.life
	var gap := life.at.distance_to(other.at)
	if stage == 0:
		look_at(other.at, 1.0, 2.5)
		until = now() + 1.6
		stage = 1
	elif stage == 1:
		life.facing = atan2(other.at.x - life.at.x, other.at.y - life.at.y)
		if now() > until:
			life.facing = INF
			if partner.action not in ["flee", "yield", "follow"]:
				partner.start("follow")
			stage = 2
			until = now() + 25.0
	elif gap < partner.tether.x * 1.3 or now() > until:
		next_call = now() + 15.0
		finish()
	else:
		reach(other.at + (life.at - other.at).normalized() * partner.tether.x, walk() * 1.2)


## Needs grow with time and fall with what it is doing.
func wear(dt: float) -> void:
	var eating := life.head_down() if not life.drinking else 0.0
	hunger = clampf(hunger + dt * (0.0065 - 0.030 * eating), 0.0, 1.0)
	thirst = clampf(thirst + dt * (0.0021 + 0.0022 * minf(life.speed, 2.0) - (0.16 * life.head_down() if life.drinking else 0.0)), 0.0, 1.0)
	tired = clampf(tired + dt * (0.0036 + 0.0035 * life.speed - 0.026 * life.bed), 0.0, 1.0)
	curious = clampf(curious + dt * (0.010 if life.speed < 0.2 else -0.012), 0.0, 1.0)
	playful = clampf(playful + dt * (0.012 if life.speed < 1.5 else -0.09), 0.0, 1.0)
	if leader:
		lonely = move_toward(lonely, smoothstep(tether.x, tether.y, life.at.distance_to(leader.life.at)), dt * 0.4)
	fear = move_toward(fear, 0.0, dt * 0.16)
	if threat and threat.kind == "Bear" and life.speed < 0.2 and life.bed < 0.1 and fear > 0.6:
		pinned += dt
	else:
		pinned = move_toward(pinned, 0.0, dt * 0.5)


func start(what: String, seconds := 0.0) -> void:
	last_action = action
	action = what
	visited["did " + what] = now()
	if what == "flee":
		# Wherever it ends up, it will lie down there.
		bed = Vector2.INF
	stayed = 0 if what in ["travel", "flee", "sleep"] else stayed + 1
	stage = 0
	tries = 0
	lookout = Vector2.INF
	began = now()
	until = now() + seconds
	life.wants_food = false
	life.drinking = false
	life.wants_sniff = 0.0
	life.wants_seat = false
	life.wants_height = false
	life.wants_rub = false
	life.wants_crouch = 0.0
	life.wants_howl = 0.0
	life.thrash = 0.0
	life.nuzzle = 0.0
	life.spring = 0.0
	life.facing = INF
	if what not in ["rest", "sleep"]:
		life.wants_bed = false
		life.wants_sleep = false


func finish() -> void:
	life.halt()
	if action == "sleep" and stage < 2:
		# The way to that bed was blocked. Pick another.
		bed = Vector2.INF
	# If a plan fell through at once, stand a moment before the next one.
	if action not in ["", "idle"] and now() - began < 0.4:
		start("idle", dice.randf_range(1.0, 2.8))
	else:
		start("")


func idle() -> void:
	if now() > until:
		finish()


## Walks to the target. Returns true once there. Gives up on a place it cannot reach.
## `roomy` is for places that need not be met to the hand's breadth.
func reach(to: Vector2, pace: float, near := 0.45, roomy := true) -> bool:
	if life.at.distance_to(to) <= near and not life.travelling():
		return true
	if life.travelling() and life.goal.distance_to(to) > 0.9:
		life.halt()
	if life.travelling():
		life.pace = pace
		if life.held > 1.6 and roomy and near >= 0.45 and life.at.distance_to(to) < near + 0.95:
			# The last step is taken up by somebody else. Right here will do.
			life.halt()
			return true
		if life.held > 1.6:
			# Someone is standing in the way. Plan around them, then think of something else.
			tries += 1
			life.held = 0.0
			set_out(to, pace, 3)
		return false
	tries += 1
	set_out(to, pace, 4)
	return false


func set_out(to: Vector2, pace: float, most: int) -> void:
	# Somebody always seems to lie in the way. When it is time to go home it squeezes past.
	if tries <= most and life.go(to, pace, action != "den" or tries < 3):
		if life.barred:
			valley.rouse(life.barred, life)
		return
	# The way is closed. It stands and looks about before it thinks of something else.
	if action == "follow":
		# Somebody lies across it. Nothing stops it from grazing where it is in the meantime.
		apart_until = now() + dice.randf_range(14.0, 28.0)
	var pressed := action in ["flee", "yield", "stalk", "chase"]
	finish()
	if not pressed:
		start("idle", dice.randf_range(2.5, 6.0))


func walk() -> float:
	return life.build.walk


## --- Noticing ---

func notice() -> void:
	var worst: Creature
	var most := 0.0
	var too_near := 0.0
	for other: Creature in life.others:
		var limits = FEARS.get(kind, {}).get(other.kind)
		if limits == null or not valley.about(other):
			continue
		var gap := life.at.distance_to(other.at)
		var reach_of: float = limits[0]
		var too_close: float = limits[1]
		# A wolf that is only passing through is watched, not fled from.
		if other.kind == "Wolf" and kind not in ["Raccoon", "Bear"] and valley.mood_of(other) not in ["stalk", "chase"]:
			# One that comes straight at them is another matter.
			var closing: float = other.forward().dot((life.at - other.at).normalized()) if other.speed > 0.3 else 0.0
			too_close *= lerpf(0.58, 0.95, smoothstep(0.55, 0.9, closing))
		if life.bed > 0.5:
			reach_of *= 0.62
		if other.bed > 0.6:
			# Asleep it is only half the bear. They tiptoe past.
			reach_of *= 0.6
			too_close *= 0.42 if other.kind == "Bear" else 0.7
		# A stalking wolf is easy to miss from behind, and any animal is easier to see than to smell.
		var off := absf(angle_difference(life.yaw, atan2(other.at.x - life.at.x, other.at.y - life.at.y)))
		if other.crouch > 0.5:
			reach_of *= 0.52 if off > 1.7 else 0.74
		elif off > 2.2 and other.speed < 1.4:
			reach_of *= 0.72
		if gap > reach_of or not life.land.can_see(life.at, other.at) and gap > 3.5:
			continue
		var level := 1.0 - (gap - too_close) / maxf(0.5, reach_of - too_close) * 0.7
		if other.kind == "Wolf" and other.speed > 2.0:
			level += 0.35
		if level > most:
			most = level
			worst = other
			too_near = too_close
	threat = worst
	if worst:
		fear = maxf(fear, minf(1.0, most))
		if most >= 1.0:
			scares.append(Vector3(worst.at.x, worst.at.y, now()))
			if scares.size() > 5:
				scares.pop_front()
			if kind == "Bear":
				if now() > next_quarrel and action not in ["face off", "sleep", "rest"] and not life.striking and life.seat < 0.1 and life.height < 0.1:
					partner = null
					start("face off")
			elif worst.kind == "Wolf" and kind != "Raccoon":
				# After a run they do not bolt again at every step the wolf takes.
				var hunted: bool = valley.mood_of(worst) in ["stalk", "chase"]
				if action != "flee" and (hunted or now() > calm_until or life.at.distance_to(worst.at) < 3.2):
					valley.alarm(self, worst)
					start("flee")
			elif action not in ["yield", "flee"] and (action != "slip" or life.at.distance_to(worst.at) < 1.9) and (worst.kind == "Wolf" or now() > made_way or life.at.distance_to(worst.at) < too_near * 0.62):
				start("flee" if kind == "Raccoon" and worst.kind == "Wolf" else "yield")
	life.wants_alert = 1.0 if worst and fear > 0.35 and action not in ["flee", "yield", "slip"] else maxf(0.0, valley.thunder * 0.9)
	if worst and action in ["graze", "greet", "play", "drink", "travel", "follow", "rest", "thrash"] and fear > 0.3:
		look_at(worst.at, 1.0, 1.2)
	hear()
	if now() < listening_until and action not in ["flee", "yield", "slip"]:
		life.wants_alert = 1.0


## Splashes, thunder and clicks. Close ones turn the whole head.
func hear() -> void:
	for noise: Dictionary in valley.noises:
		if noise.time < now() - 0.4 or noise.get("heard", {}).has(self):
			continue
		if not noise.has("heard"):
			noise.heard = {}
		noise.heard[self] = true
		var gap: float = life.at.distance_to(noise.at)
		if gap > noise.reach or noise.by == life or life.doze > 0.6 and gap > noise.reach * 0.3:
			continue
		look_at(noise.at, 1.0, 1.5 + dice.randf())
		if gap < noise.reach * 0.55 and life.bed < 0.3:
			listening_until = now() + dice.randf_range(1.6, 3.0)
		if noise.get("startles", false) and gap < 2.6 and action not in ["flee", "yield"] and kind != "Bear":
			scares.append(Vector3(noise.at.x, noise.at.y, now()))
			start("yield")


func look_at(place: Vector2, hard: float, seconds: float) -> void:
	life.gaze = place
	life.interest = hard
	next_glance = now() + seconds


## Wings that large overhead stop everybody in the middle of a mouthful. The young run to their mothers.
func watch_the_sky() -> void:
	if not valley.raptor.is_finite() or life.doze > 0.4 or action == "flee":
		return
	var over := Vector2(valley.raptor.x, valley.raptor.z)
	var gap := life.at.distance_to(over)
	if gap > 13.0 or valley.raptor.y > 11.0:
		return
	look_at(over, 1.0, 0.8)
	listening_until = maxf(listening_until, now() + 1.6)
	if kind in HERD and gap < 7.0 and valley.raptor.y < 5.6 and now() > next_shadow and life.bed < 0.3:
		# That low it might mean them. Nobody waits to find out.
		next_shadow = now() + dice.randf_range(150.0, 320.0)
		valley.fright(self, over, 0.0)
		return
	if kind in ["Fawn", "Calf"] and leader and action not in ["follow", "sleep", "yield"] and life.at.distance_to(leader.life.at) > tether.x * 0.5:
		start("follow")
		life.spring = 0.0


## Between other things it watches whatever moves nearby.
func glance_about() -> void:
	watch_the_sky()
	if now() < next_glance:
		return
	if life.interest > 0.0:
		life.interest = 0.0
		next_glance = now() + dice.randf_range(1.6, 5.5)
		return
	next_glance = now() + dice.randf_range(1.2, 2.8)
	if life.doze > 0.4 or life.head_down() > 0.5 and dice.randf() < 0.7:
		return
	var best := 0.35
	for other: Creature in life.others:
		var gap := life.at.distance_to(other.at)
		if gap > 11.0 or not valley.about(other):
			continue
		var draw := (0.35 + other.speed * 0.6) * (1.0 - gap / 12.0) + 0.3 * dice.randf()
		if draw > best:
			best = draw
			life.gaze = other.at
	life.interest = 0.8
	if best <= 0.35:
		life.gaze = life.at + life.forward().rotated(dice.randf_range(-1.0, 1.0)) * 5.0
		life.interest = 0.6


## --- Choosing ---

func choose() -> void:
	if turned_in() and kind not in ["Wolf", "Raccoon"]:
		start("sleep")
		return
	match kind:
		"Bear": choose_bear()
		"Wolf": choose_wolf()
		"Raccoon": choose_raccoon()
		"Fawn", "Calf": choose_young()
		_: choose_grazer()


## Habits come round again: this grows for five minutes after the last time.
func overdue(what: String) -> float:
	return 0.62 * clampf((now() - float(visited.get("did " + what, -150.0))) / 300.0, 0.0, 1.0)


func pick(options: Dictionary) -> String:
	var best := ""
	var most := -INF
	for name: String in options:
		var value: float = options[name] + dice.randf() * 0.16 - (0.22 if name == last_action else 0.0)
		if value > most:
			most = value
			best = name
	return best


func choose_grazer() -> void:
	if kind == "Doe" and now() > next_fright and valley.light > 0.5 and valley.rain < 0.3 and not turned_in():
		# A twig, a gust, a smell. Deer bolt at less than nothing.
		next_fright = now() + dice.randf_range(260.0, 540.0)
		var from := life.at + Vector2.from_angle(dice.randf() * TAU) * dice.randf_range(4.0, 6.5)
		scares.append(Vector3(from.x, from.y, now()))
		start("wary", 4.0)
		valley.fright(self, from, dice.randf_range(0.9, 1.8))
		return
	if valley.storm > 0.45 or valley.rain > 0.8 and dice.randf() < 0.5:
		start("shelter", 26.0)
		return
	if valley.asleep(kind):
		# Up for an hour in the middle of the night: a little grass, a drink, a look around.
		pasture = -1
		start(pick({"graze": 0.7, "drink": 0.2 + thirst, "greet": 0.45 if valley.child_of(self) else 0.0}))
		return
	if leader and lonely > 0.75 and now() > apart_until:
		start("follow")
		return
	var day: float = valley.light
	var options := {
		"graze": 0.34 + hunger * 0.95,
		"drink": thirst * 1.25,
		"rest": tired * 1.15 * lerpf(0.75, 1.0, day),
		"travel": 0.10 + curious * 0.72 + 0.11 * stayed if not leader else 0.0,
	}
	if valley.child_of(self):
		options["greet"] = 0.30 + 0.25 * dice.randf()
	elif leader and leader.life.speed < 0.2:
		options["greet"] = 0.22 + 0.25 * dice.randf()
	# What is worth seeing is done where it can be seen.
	var seen: bool = life.land.on_stage(life.at) > 0.42
	if kind in ["Buck", "Elk"]:
		options["thrash"] = 0.18 + 0.34 * curious
	if kind == "Elk" and seen:
		options["bugle"] = 0.16 + 0.42 * maxf(valley.phase.y, valley.phase.z) + 0.2 * dice.randf()
	start(pick(options))


func choose_young() -> void:
	if valley.asleep(kind):
		start(pick({"graze": 0.5, "follow": 0.35 + lonely, "greet": 0.45}))
		return
	var mother: Creature = leader.life
	if valley.storm > 0.45 and leader.action == "shelter":
		start("follow")
	elif mother.bed > 0.6 and tired > 0.12:
		start("rest", dice.randf_range(18.0, 40.0))
	elif lonely > 0.55 and now() > apart_until:
		start("follow")
	else:
		start(pick({"graze": 0.25 + hunger * 0.7, "play": 0.05 + playful * 0.95 if mother.speed < 1.0 else 0.0,
			"greet": 0.38 + 0.3 * dice.randf(), "rest": tired * 0.8, "drink": thirst * 0.9 if leader.action == "drink" else 0.0,
			"follow": 0.2 + lonely if now() > apart_until else 0.0}))


func choose_bear() -> void:
	if valley.asleep(kind):
		# It turns out in the small hours for a stretch, a scratch, a long drink, and a look at the
		# falls, because salmon run by night as well.
		start(pick({"stand": 0.42 + overdue("stand"), "rub": 0.42 + overdue("rub"), "sit": 0.24, "forage": 0.46 + overdue("forage"),
			"drink": 0.40 + 0.5 * thirst + overdue("drink"),
			"fish": 0.44 + overdue("fish") if valley.fishing_open() and now() > next_fishing else 0.0}))
		return
	if valley.storm > 0.45:
		start("shelter", 30.0)
		return
	var fish_near: float = valley.fish_about()
	if meals >= 2:
		meals = 0
		hunger = 0.1
		tired = maxf(tired, 0.75)
	start(pick({
		"fish": (0.30 + 0.75 * hunger) * (0.55 + 0.6 * fish_near) if valley.fishing_open() and now() > next_fishing else 0.0,
		"forage": 0.22 + 0.55 * hunger,
		"rest": tired * 1.2,
		"sit": 0.12 + 0.30 * tired + overdue("sit"),
		"rub": 0.12 + 0.24 * curious + overdue("rub"),
		"stand": 0.08 + 0.34 * curious + overdue("stand"),
		"drink": thirst,
		"travel": 0.16 + 0.6 * curious + 0.14 * stayed}))


## --- Eating, drinking, resting ---

## The best of a few places near `middle`: fresh grass, on view, away from others and from old scares.
## `poses` means that it will sit or stand there facing the pond, and not the way it came, and `tall`
## how far up its head will be when it does.
func good_spot(middle: Vector2, radius: float, gap := 2.4, poses := false, tall := 0.0) -> Vector2:
	var best := -INF
	var chosen := Vector2.INF
	var seen := 0.0
	for i in 16:
		var p: Vector2 = life.land.somewhere(middle, radius, Creature.Land.WIDTHS[life.build.width] + 0.25, dice, 4)
		if not p.is_finite():
			continue
		var gone := life.at.distance_to(p)
		var value: float = 1.5 * life.land.on_stage(p) - 0.055 * gone + 0.25 * dice.randf()
		var heading := atan2(p.x - life.at.x, p.y - life.at.y)
		var shows: float = life.land.showing(p, overlook(p) if poses else heading, life.fore, life.aft)
		value += 2.1 * shows
		if tall > 0.0:
			value += 3.2 * life.land.towering(p, tall, overlook(p))
		# What lies ahead is better than what lies behind, or it would turn on its heel all day.
		value -= 0.95 * absf(angle_difference(life.yaw, heading)) / PI * smoothstep(8.0, 2.5, gone)
		# Up on the far slope they are only specks.
		value -= 1.3 * smoothstep(-13.5, -17.0, p.y)
		for den: Vector2 in valley.Burrows.DENS:
			value -= 1.4 * (1.0 - smoothstep(1.0, 2.0, p.distance_to(den)))
			value -= 1.2 * (1.0 - smoothstep(0.5, 1.2, (p + Vector2(sin(heading), cos(heading)) * float(valley.MUZZLE[kind])).distance_to(den)))
		value -= 0.9 * maxf(0.0, 1.0 - (now() - float(eaten.get(Vector2i((p / 1.5).round()), -200.0))) / 90.0)
		for other: Creature in life.others:
			if not valley.about(other):
				continue
			var room := gap + other.girth + (1.8 if kind == "Bear" else 0.0)
			value -= 1.6 * (1.0 - smoothstep(room * 0.6, room * 1.25, p.distance_to(other.at)))
			# Nor right under its nose, or two animals grow into one.
			var nose: Vector2 = other.at + other.forward() * float(valley.MUZZLE[other.kind])
			value -= 1.8 * (1.0 - smoothstep(life.fore + life.girth + 0.25, life.fore + life.girth + 0.9, p.distance_to(nose)))
			if FEARS.get(kind, {}).has(other.kind):
				value -= 2.2 * (1.0 - smoothstep(5.0, 10.5, p.distance_to(other.at)))
				if other.kind == "Bear" and valley.DEAD_END.has_point(p):
					value -= 2.0 * (1.0 - smoothstep(9.0, 14.0, p.distance_to(other.at)))
			if kind == "Wolf" and other.rank > 0 and other.kind != "Bear":
				# It rests and waits where the herd can forget about it.
				value -= 1.5 * (1.0 - smoothstep(6.0, 12.0, p.distance_to(other.at)))
			# Beside another animal both can be seen. In front of it or behind it neither can.
			var spread := absf(p.x / (Creature.Land.EYE.z - p.y) - other.at.x / (Creature.Land.EYE.z - other.at.y)) * (Creature.Land.EYE.z - p.y)
			value -= 0.75 * (1.0 - smoothstep(0.8, 2.2, spread)) * (1.0 - smoothstep(5.0, 9.0, absf(p.y - other.at.y)))
		for scare in scares:
			var fresh := 1.0 - smoothstep(20.0, 120.0, now() - scare.z)
			value -= 1.2 * fresh * (1.0 - smoothstep(3.0, 9.0, p.distance_to(Vector2(scare.x, scare.y))))
		if value > best:
			best = value
			chosen = p
			seen = shows
	if chosen.is_finite() and radius < 9.0 and kind in ["Bear", "Elk", "Buck", "Doe"] and seen < 0.62:
		# Nothing but the back of a tree round here. A few more steps, then.
		return good_spot(middle, 10.0, gap, poses, tall)
	return chosen


## Facing the pond and the viewer looks best, and gives a sitting bear something to watch.
func overlook(p: Vector2) -> float:
	return clampf(atan2(-3.0 - p.x, 6.0 - p.y), -1.1, 1.1)


## The next pasture on its round: one it has not seen for a while and nobody else has taken.
func next_pasture() -> int:
	var best := -INF
	var chosen := maxi(pasture, 0)
	for i in PASTURES.size():
		var place: Vector3 = PASTURES[i]
		var spot := Vector2(place.x, place.y)
		if i == pasture:
			continue
		var value := minf(1.0, (now() - float(visited.get(i, -400.0))) / 260.0) - 0.035 * life.at.distance_to(spot)
		value += 0.55 * life.land.on_stage(spot) + 0.45 * dice.randf()
		value -= valley.claimed(i, self)
		for other: Creature in life.others:
			if FEARS.get(kind, {}).has(other.kind) and valley.about(other):
				value -= 2.2 * (1.0 - smoothstep(5.0, 11.5, spot.distance_to(other.at)))
			elif kind == "Bear" and other.rank > 0 and valley.about(other):
				value -= 0.9 * (1.0 - smoothstep(4.0, 9.0, spot.distance_to(other.at)))
		if value > best:
			best = value
			chosen = i
	return chosen


func graze() -> void:
	if stage == 0:
		var middle := life.at
		var radius := 3.4
		if leader:
			middle = leader.life.at
			radius = tether.x
		elif pasture >= 0:
			var place: Vector3 = PASTURES[pasture]
			middle = Vector2(place.x, place.y)
			radius = place.z
		target = good_spot(middle, radius, 1.5 if kind in ["Fawn", "Calf"] else 2.4)
		if not target.is_finite():
			target = life.at
		stage = 1
		tries = 0
	elif stage == 1:
		if reach(target, walk()):
			stage = 2
			life.facing = clear_mouthful()
			until = now() + dice.randf_range(9.0, 19.0) * (0.55 if kind in ["Fawn", "Calf"] else 1.0)
	elif stage == 2:
		life.wants_food = true
		if now() > until:
			eaten[Vector2i((life.at / 1.5).round())] = now()
			life.wants_food = false
			stage = 3
			# Heads go up in turns. Someone in the herd is always looking.
			until = now() + dice.randf_range(1.8, 4.2)
			look_at(life.at + life.forward().rotated(dice.randf_range(-1.1, 1.1)) * 7.0, 0.9, until - now())
	elif stage == 3 and now() > until:
		# A step or two to the next mouthful, or done here.
		if hunger < 0.16 or dice.randf() < 0.24 or turned_in():
			finish()
			return
		var ahead := life.at + life.forward().rotated(dice.randf_range(-0.8, 0.8)) * dice.randf_range(0.7, 1.7)
		var on_a_burrow: bool = valley.Burrows.DENS.any(func(den: Vector2) -> bool: return den.distance_to(ahead) < life.fore + 0.7)
		if not on_a_burrow and life.land.fits(ahead, Creature.Land.WIDTHS[life.build.width] + 0.2) and valley.free_for(life, ahead, 1.3 if kind in ["Fawn", "Calf"] else 2.0):
			target = ahead
			tries = 0
			stage = 1
		else:
			finish()


## The way to face for a mouthful that does not end in somebody's fur, or INF if it is fine as it is.
func clear_mouthful() -> float:
	for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3]:
		var way := Vector2(sin(life.yaw + turn), cos(life.yaw + turn))
		var mouth: Vector2 = life.at + way * (float(valley.MUZZLE[kind]) + 0.1)
		var free := true
		for other: Creature in life.others:
			if other.at.distance_to(life.at) > 5.0:
				continue
			var tail := other.at - other.forward() * other.aft * 1.2
			var nose: Vector2 = other.at + other.forward() * float(valley.MUZZLE[other.kind])
			if Geometry2D.get_closest_point_to_segment(mouth, tail, nose).distance_to(mouth) < other.girth + 0.42:
				free = false
				break
		if free:
			return INF if turn == 0.0 else wrapf(life.yaw + turn, -PI, PI)
	return INF


func drink() -> void:
	if stage == 0:
		# Up in the middle of the night it does not go far for a drink.
		var place: Vector3 = valley.bank_for(life, dice, leader.target if leader and leader.action == "drink" and leader.target.is_finite() else Vector2.INF, eaten, (0.26 if kind != "Bear" else 0.10) if valley.asleep(kind) else 0.055)
		if valley.asleep(kind) and is_finite(place.x) and Vector2(place.x, place.y).distance_to(life.at) > (11.0 if kind != "Bear" else 19.0):
			place.x = INF
		if not is_finite(place.x):
			thirst = 0.2
			finish()
			return
		target = Vector2(place.x, place.y)
		bed_yaw = place.z
		stage = 1
	elif stage == 1:
		if reach(target, walk(), 0.3):
			stage = 2
			life.facing = bed_yaw
			until = now() + 5.0
	elif stage == 2:
		if absf(angle_difference(life.yaw, bed_yaw)) < 0.12 or now() > until:
			stage = 3
			life.drinking = true
			life.wants_food = true
			until = now() + dice.randf_range(6.5, 10.5)
	elif stage == 3 and now() > until:
		life.wants_food = false
		stage = 4
		until = now() + dice.randf_range(2.0, 3.6)
		look_at(life.at + life.forward().rotated(dice.randf_range(-0.9, 0.9)) * 8.0, 1.0, until - now())
	elif stage == 4 and now() > until:
		if thirst > 0.3 and dice.randf() < 0.75:
			stage = 2
			until = now() + 0.1
		else:
			thirst = minf(thirst, 0.08)
			eaten[Vector2i((life.at / 3.0).round())] = now()
			finish()


func rest() -> void:
	if stage == 0:
		var middle := life.at
		# The wolf goes a long way off to lie down, out of the herd's sight and mind.
		var radius := 13.0 if kind == "Wolf" else 4.5
		if leader:
			middle = leader.life.at
			radius = tether.x * 0.8
		target = good_spot(middle, radius, 1.9 if kind in ["Fawn", "Calf"] else 2.9)
		if not target.is_finite():
			finish()
			return
		until = now() + (dice.randf_range(28.0, 65.0) if until <= now() + 1.0 else until - now())
		stage = 1
	elif stage == 1:
		if reach(target, walk()):
			stage = 2
			began = now()
			life.wants_bed = true
	elif stage == 2:
		# The young get up when their mother does.
		var called: bool = leader != null and leader.life.speed > 0.6 and lonely > 0.3
		if now() - began > until - began and life.bed > 0.9 or turned_in() or called or valley.storm > 0.45:
			life.wants_bed = false
			stage = 3
	elif stage == 3 and life.bed < 0.05:
		tired = minf(tired, 0.15)
		finish()


## Down for the night, close to its own kind, until morning.
func sleep() -> void:
	if stage == 0:
		if not bed.is_finite():
			var place: Vector3 = valley.bed_for(self)
			bed = Vector2(place.x, place.y)
			bed_yaw = place.z
		stage = 1
		tries = 0
		until = INF
	elif stage == 1:
		if life.at.distance_to(bed) < 1.5:
			until = minf(until, now() + 5.0)
		if now() > until and life.travelling():
			# Somebody lies half on that spot already. Right beside them will do.
			life.halt()
			bed = life.at
			bed_yaw = life.yaw
		if reach(bed, walk(), 0.5):
			life.facing = bed_yaw
			if absf(angle_difference(life.yaw, bed_yaw)) < 0.3 or now() - began > 40.0:
				life.facing = INF
				stage = 2
				life.wants_bed = true
	elif stage == 2:
		# Hoofed animals sleep in snatches. Between them the head is up and the ears are busy.
		if now() > next_stir:
			next_stir = now() + (dice.randf_range(9.0, 24.0) if tries % 2 == 0 else dice.randf_range(12.0, 30.0))
			tries += 1
		var nodding := tries % 2 == 1
		life.wants_sleep = life.bed >= 0.97 and fear < 0.25 and now() - began > 4.0 and nodding
		if not dreaming:
			dreaming = true
			until = now() + (dice.randf_range(26.0, 130.0) if kind != "Bear" else dice.randf_range(70.0, 150.0))
		if kind in ["Doe", "Buck", "Elk", "Bear"] and now() > until and life.doze < 0.2:
			if valley.may_stir(self):
				until = now() + dice.randf_range(70.0, 150.0)
				awake_until = now() + dice.randf_range(60.0, 130.0) * (1.0 if kind != "Bear" else 1.25)
				hunger = maxf(hunger, 0.7)
			else:
				# Not now. It lifts its head again before long.
				until = now() + dice.randf_range(10.0, 25.0)
		elif kind in ["Fawn", "Calf"] and leader and leader.awake_until > now() + 25.0 and leader.life.bed < 0.4 and awake_until < now() and valley.may_stir(self):
			# Its mother is up. So is it, a moment later.
			awake_until = leader.awake_until - dice.randf_range(4.0, 12.0)
		if not turned_in():
			life.wants_bed = false
			life.wants_sleep = false
			stage = 3
	elif stage == 3 and life.bed < 0.04:
		bed = Vector2.INF
		dreaming = false
		hunger = maxf(hunger, 0.6)
		tired = 0.05
		finish()


func shelter() -> void:
	if stage == 0:
		var place: Vector3 = valley.cover_for(self)
		target = Vector2(place.x, place.y)
		stage = 1
	elif stage == 1:
		if reach(target, lerpf(walk(), life.build.trot, 0.7)):
			stage = 2
			until = now() + 14.0
			life.facing = overlook(life.at)
	elif stage == 2 and kind == "Bear" and not life.wants_seat and (absf(angle_difference(life.yaw, life.facing)) < 0.2 or now() > until - 9.0):
		life.wants_seat = true
	elif stage == 2 and now() > until and valley.storm < 0.2 and valley.rain < 0.5:
		finish()


## --- Company ---

func travel() -> void:
	if stage == 0:
		pasture = next_pasture()
		visited[pasture] = now()
		var place: Vector3 = PASTURES[pasture]
		target = good_spot(Vector2(place.x, place.y), place.z)
		if not target.is_finite():
			finish()
			return
		stage = 1
	elif reach(target, walk() * 1.06):
		curious = 0.0
		finish()


func follow() -> void:
	var other: Creature = leader.life
	var gap := life.at.distance_to(other.at)
	if stage == 0 or now() > until:
		# A place beside it and a little behind, where it is about to be.
		stage = 1
		until = now() + 1.4
		var side := 1.0 if (life.at - other.at).dot(other.forward().orthogonal()) > 0.0 else -1.0
		target = other.at + other.velocity * 1.2 - other.forward() * tether.x * 0.35 + other.forward().orthogonal() * side * tether.x * 0.5
		if not life.land.fits(target, 0.5):
			target = other.at - other.forward() * tether.x * 0.6
		tries = 0
	if gap < tether.x * 1.05 and other.speed < 0.3:
		finish()
		return
	var hurry := smoothstep(tether.x, tether.y * 1.3, gap)
	var pace := lerpf(walk(), life.build.trot, hurry)
	if kind != "Buck":
		# The further away she is, the faster the little legs go.
		pace = lerpf(pace, life.build.run * 0.72, smoothstep(tether.y * 1.4, tether.y * 2.4, gap))
	reach(target, maxf(pace, minf(other.speed * 1.12, life.build.run)))


## Nose to nose for a moment. The other one turns its head and lets it.
func greet() -> void:
	if stage == 0:
		partner = valley.child_of(self) if kind in ["Doe", "Elk"] else leader
		if not partner or partner.life.speed > 0.4 or partner.life.bed > 0.2 and kind not in ["Doe", "Elk"] or partner.action in ["flee", "yield", "greet", "sleep"]:
			finish()
			return
		stage = 1
	if not partner or not valley.about(partner.life):
		# Gone home, or gone altogether because somebody looks at an earlier day.
		finish()
		return
	var other: Creature = partner.life
	if stage == 1:
		var beside := (life.at - other.at).normalized()
		# Whoever lies down is reached with the neck stretched, not walked into.
		var room: float = life.fore + other.fore + 0.42 * (life.girth + other.girth) + 0.10 + 0.34 * other.bed
		target = other.at + other.forward().slerp(beside, 0.42) * room if other.forward().dot(beside) > -0.95 else other.at + other.forward() * room
		if other.speed > 0.4 or now() - began > 14.0:
			finish()
		elif reach(target, walk() * 0.9, 0.4 if other.bed < 0.2 else 0.22):
			stage = 2
			until = now() + dice.randf_range(3.5, 7.0)
	elif stage == 2:
		var toward := other.at - life.at
		life.facing = atan2(toward.x, toward.y)
		look_at(other.at + other.forward() * other.fore, 1.0, 0.5)
		partner.look_at(life.at + life.forward() * life.fore, 1.0, 0.8)
		life.nuzzle = 0.5 + 0.5 * sin((now() - began) * 2.1)
		if now() > until or other.speed > 0.4 or fear > 0.5:
			life.nuzzle = 0.0
			lonely = 0.0
			finish()


## Loops at full tilt around its mother, or after the other youngster.
func play() -> void:
	if stage == 0:
		route.clear()
		var middle: Vector2 = leader.life.at
		var mate: RefCounted = valley.playmate(self)
		if mate:
			middle = middle.lerp(mate.life.at, 0.5)
		var turn := 1.0 if dice.randf() < 0.5 else -1.0
		var angle := (life.at - middle).angle()
		for i in dice.randi_range(5, 9):
			angle += turn * dice.randf_range(0.7, 1.5)
			if dice.randf() < 0.22:
				turn = -turn
			var p := middle + Vector2.from_angle(angle) * dice.randf_range(2.0, 4.6)
			if life.land.fits(p, 0.6) and valley.free_for(life, p, 1.0):
				route.append(p)
		if route.size() < 3:
			playful = 0.2
			finish()
			return
		stage = 1
	elif stage == 1:
		if life.held > 1.2 or now() - began > 30.0:
			# Somebody lies in the way, or it has had its fun.
			life.halt()
			life.held = 0.0
			route.clear()
		if route.is_empty():
			playful = 0.0
			tired = minf(1.0, tired + 0.25)
			stage = 2
			until = now() + dice.randf_range(1.0, 2.6)
			return
		life.spring = 1.0
		if not life.travelling() or life.left_to_go() < 0.9:
			target = route.pop_front()
			life.go(target, life.build.run * dice.randf_range(0.72, 0.95), false)
	elif now() > until:
		life.spring = 0.0
		finish()


## --- Danger ---

## Away from the wolf, together, to open ground it can see across.
func flee() -> void:
	if stage == 0 and kind == "Raccoon":
		# Only if its hole is close. From the far bank it would have to run past everybody to get there.
		to_hole = life.at.distance_to(valley.den_of(kind)) < 9.0
	if to_hole:
		# Straight down, and a good wait before it looks out again.
		target = valley.den_of(kind)
		if reach(target, life.build.run, 0.5, false):
			hides_for = dice.randf_range(20.0, 45.0)
			valley.enter_den(life)
			finish()
		return
	if stage == 0:
		life.spring = 0.0
		var from: Vector2 = threat.at if threat else (Vector2(scares[-1].x, scares[-1].y) if not scares.is_empty() else life.at - life.forward())
		target = escape_from(from)
		if not target.is_finite():
			start("wary", 3.0)
			return
		stage = 1
		bolted.append(Vector3(life.at.x, life.at.y, now()))
		if bolted.size() > 4:
			bolted.pop_front()
		life.halt()
		life.go(target, life.build.run, false)
		tries = 0
	elif stage == 1:
		life.pace = life.build.run
		if life.held > 0.7:
			stage = 0
			life.held = 0.0
		if not life.travelling():
			if threat and threat.at.distance_to(life.at) < float(FEARS[kind].get(threat.kind, [0, 0])[1]) * 1.05 and bolts < 4:
				stage = 0
				bolts += 1
			else:
				bolts = 0
				calm_until = now() + dice.randf_range(12.0, 20.0)
				start("wary", dice.randf_range(4.5, 8.5))


func escape_from(from: Vector2) -> Vector2:
	var away := (life.at - from).normalized()
	var best := -INF
	var chosen := Vector2.INF
	var company := Vector2.INF
	if leader:
		company = leader.target if leader.action == "flee" and leader.target.is_finite() else leader.life.at
	for i in 60:
		if i >= 26 and chosen.is_finite():
			break
		# With its back to the wall it slips past on whichever side has more room.
		var spread := 1.7 if i < 26 else PI
		var p: Vector2 = life.at + away.rotated(dice.randf_range(-spread, spread)) * dice.randf_range(4.5, 13.0)
		if not life.land.fits(p, Creature.Land.WIDTHS[life.build.width] + 0.2):
			continue
		var value := 0.62 * minf(p.distance_to(from), 15.0) + 2.2 * life.at.direction_to(p).dot(away) + 2.4 * life.land.on_stage(p)
		value -= 0.24 * p.distance_to(company) if company.is_finite() else 0.0
		# Toward cover, which is up at the back among the firs, and never to and fro over the same grass.
		value += 0.17 * clampf(life.at.y - p.y, -8.0, 10.0) + 1.1 * smoothstep(-7.0, -13.0, p.y)
		for old in bolted:
			value -= 2.8 * (1.0 - smoothstep(60.0, 160.0, now() - old.z)) * (1.0 - smoothstep(2.0, 6.5, p.distance_to(Vector2(old.x, old.y))))
		# Not past its teeth, and not into a corner by the water.
		if Geometry2D.get_closest_point_to_segment(from, life.at, p).distance_to(from) < life.at.distance_to(from) - 0.6:
			value -= 6.0
		if not life.land.clear_line(life.at, p, 0.5):
			value -= 1.6
		for other: Creature in life.others:
			value -= 2.0 * (1.0 - smoothstep(0.9, 2.2, p.distance_to(other.at)))
		if value > best:
			best = value
			chosen = p
	return chosen


## Someone big wants to come through. It gives up its place without a fuss.
func step_aside() -> void:
	if stage == 0:
		var from: Vector2 = threat.at if threat else (Vector2(scares[-1].x, scares[-1].y) if not scares.is_empty() else life.at - life.forward())
		var away := (life.at - from).normalized()
		var side := away.orthogonal()
		var course := course_of(threat)
		var best := -INF
		target = Vector2.INF
		for i in 30:
			var p := life.at + (away * dice.randf_range(-0.2, 1.0) + side * dice.randf_range(-1.0, 1.0)).normalized() * dice.randf_range(3.0, 9.0)
			if not life.land.fits(p, Creature.Land.WIDTHS[life.build.width] + 0.2) or not valley.free_for(life, p, 1.2):
				continue
			var value := 0.42 * minf(9.0, p.distance_to(from)) + life.land.on_stage(p) - 0.10 * life.at.distance_to(p)
			value += 0.8 * life.land.showing(p, atan2(p.x - life.at.x, p.y - life.at.y), life.fore, life.aft) - 1.3 * smoothstep(-13.5, -17.0, p.y)
			# Under the cliff the beach comes to an end. With the bear in the way there is no coming back.
			value -= 4.0 * float(valley.DEAD_END.has_point(p))
			value -= 0.5 * absf(angle_difference(life.yaw, atan2(p.x - life.at.x, p.y - life.at.y))) / PI
			# Out of the way it is walking, not further along it, and not across its nose.
			value += 1.0 * minf(4.5, off_course(p, course))
			value -= 1.6 * maxf(0.0, minf(3.4, life.at.distance_to(from)) - Geometry2D.get_closest_point_to_segment(from, life.at, p).distance_to(from))
			if leader:
				value -= 0.22 * p.distance_to(leader.life.at)
			if value > best:
				best = value
				target = p
		if not target.is_finite():
			start("wary", 2.0)
			return
		stage = 1
		until = now() + 1.6
	elif now() - began > 15.0 and (threat == null or threat.at.distance_to(life.at) > 3.4):
		# It is being herded up and down. Better to leave that corner of the valley to the bear.
		pasture = -1
		start("travel" if not leader else "follow")
		return
	elif threat and now() > until:
		until = now() + 1.6
		if off_course(target, course_of(threat)) < 3.0:
			# It has changed its mind about where it is going. So must whoever makes way for it.
			stage = 0
			return
	var near := threat != null and threat.at.distance_to(life.at) < 5.0
	if reach(target, life.build.trot if near else walk() * 1.25):
		# It has made way once. It does not have to jump up again at the next step the bear takes.
		made_way = now() + dice.randf_range(9.0, 15.0)
		start("wary", dice.randf_range(1.8, 4.0))


## The bear has settled down between it and the rest of the valley. It has stared long enough. Now it
## goes round behind him at a trot, closer than it likes, to open ground on the other side.
func slip_past() -> void:
	if stage == 0:
		pinned = 0.0
		var best := -INF
		target = Vector2.INF
		for place: Vector3 in PASTURES:
			var p: Vector2 = life.land.somewhere(Vector2(place.x, place.y), place.z, Creature.Land.WIDTHS[life.build.width] + 0.2, dice, 3)
			if not p.is_finite() or threat and p.distance_to(threat.at) < 8.5:
				continue
			var value: float = life.land.on_stage(p) - 0.08 * life.at.distance_to(p) + 0.3 * dice.randf()
			if value > best and life.go(p, life.build.trot * 0.8, true, true, true):
				best = value
				target = p
		if not target.is_finite() or not life.go(target, life.build.trot * 0.8, true, true, true):
			# No way through at all. Somebody that size can tell when he is being stared at.
			var bear: RefCounted = valley.mind_of("Bear")
			if bear and threat == bear.life:
				bear.make_room(life.at)
			start("wary", 3.0)
			return
		stage = 1
		until = now() + 14.0
	elif not life.travelling() or now() > until or threat == null and now() - began > 5.0:
		life.halt()
		made_way = now() + dice.randf_range(6.0, 10.0)
		start("wary", dice.randf_range(1.0, 2.5))


## The bear has somebody cornered without meaning to. It was about to move on anyway.
func make_room(corner: Vector2) -> void:
	stared_at = stared_at + 1 if now() - last_stare < 90.0 else 1
	last_stare = now()
	if action == "rest" and stage == 2 and stared_at > 1 and not turned_in():
		# Nobody sleeps well with an elk staring at him. He gets up and thinks of somewhere else.
		scares.append(Vector3(corner.x, corner.y, now()))
		until = minf(until, now())
		return
	if life.striking or life.bed > 0.05 or action not in ["", "idle", "fish", "forage", "drink", "sit", "stand"] or now() - began < 5.0:
		return
	scares.append(Vector3(corner.x, corner.y, now()))
	next_fishing = maxf(next_fishing, now() + dice.randf_range(40.0, 90.0))
	start("travel")


## Where somebody is heading over the next few meters.
func course_of(other: Creature) -> PackedVector2Array:
	var course := PackedVector2Array()
	if other == null:
		return course
	course.append(other.at)
	if other.travelling():
		var left := 9.0
		for i in range(other.leg, other.path.size()):
			var step: float = course[-1].distance_to(other.path[i])
			course.append(course[-1].move_toward(other.path[i], left))
			left -= step
			if left <= 0.0:
				break
	else:
		course.append(other.at + other.forward() * 2.5)
	return course


static func off_course(p: Vector2, course: PackedVector2Array) -> float:
	var gap := 99.0
	for i in range(1, course.size()):
		gap = minf(gap, Geometry2D.get_closest_point_to_segment(p, course[i - 1], course[i]).distance_to(p))
	return gap


## Standing still, ears forward, until it trusts the place again.
func wary() -> void:
	life.wants_alert = 1.0
	if threat:
		look_at(threat.at, 1.0, 0.6)
		var toward := threat.at - life.at
		if absf(angle_difference(life.yaw, atan2(toward.x, toward.y))) > 1.5:
			life.facing = atan2(toward.x, toward.y)
	elif not scares.is_empty():
		look_at(Vector2(scares[-1].x, scares[-1].y), 1.0, 0.6)
	if now() > until and fear < 0.75:
		life.wants_alert = 0.0
		life.facing = INF
		finish()
	elif now() > until + 6.0:
		# It does not like the company. Better to move on than to stare all day.
		start("yield" if threat else "")


## --- The stags ---

## Antlers against a sapling.
func thrash() -> void:
	if stage == 0:
		var tree: Vector3 = valley.trunk_for(life, dice)
		if not is_finite(tree.x):
			curious = 0.2
			finish()
			return
		var trunk := Vector2(tree.x, tree.y)
		var toward := (life.at - trunk).normalized()
		target = trunk + toward * (tree.z + life.fore + life.girth + 0.32)
		if not life.land.fits(target, 0.42):
			finish()
			return
		route = [trunk]
		stage = 1
	elif stage == 1:
		if reach(target, walk(), 0.4):
			var toward := route[0] - life.at
			life.facing = atan2(toward.x, toward.y)
			stage = 2
			until = now() + dice.randf_range(6.0, 11.0)
	elif stage == 2:
		life.thrash = smoothstep(0.0, 1.0, now() - until + 10.5) * (0.6 + 0.4 * sin(now() * 0.9)) if absf(angle_difference(life.yaw, life.facing)) < 0.25 else 0.0
		if now() > until:
			curious = 0.2
			finish()


func bugle() -> void:
	if stage == 0:
		until = now() + dice.randf_range(3.6, 5.2)
		stage = 1
		valley.make_noise(life.at, 16.0, false, life)
	elif stage == 1:
		life.wants_howl = 1.0
		if now() > until:
			life.wants_howl = 0.0
			stage = 2
			until = now() + dice.randf_range(1.5, 4.0)
	elif now() > until:
		if tries < 1 and dice.randf() < 0.5:
			tries += 1
			stage = 0
		else:
			finish()


## --- The bear ---

## Stands over the shelf and waits for the shoal. salmon.gd does the striking.
func fish() -> void:
	if stage == 0:
		target = valley.fishing_place()
		stage = 1
		# Half turned, so that one sees its face over the water and not only its forehead.
		bed_yaw = 0.46 if dice.randf() < 0.5 else -0.46
	elif stage == 1:
		if reach(target, walk(), 0.35):
			life.facing = bed_yaw
			stage = 2
			until = now() + dice.randf_range(20.0, 34.0)
	elif stage == 2:
		# It shuffles along the bank with the fish and gives up when they stay away.
		life.wants_sniff = 0.42 + 0.14 * sin(now() * 1.3)
		life.facing = clampf(atan2(life.prey.x - life.at.x, life.prey.y - life.at.y), -0.75, 0.75) if life.striking else bed_yaw
		var better: Vector2 = valley.fishing_place()
		if absf(better.x - life.at.x) > 0.75 and not life.striking and now() - began > 6.0 and valley.fish_about() > 0.3:
			target = better
			stage = 1
			tries = 0
			life.facing = INF
		elif (now() > until or meals >= 2 or valley.storm > 0.45) and not life.striking:
			hunger = maxf(0.0, hunger - 0.1)
			next_fishing = now() + dice.randf_range(110.0, 220.0)
			finish()


## Berries on the bank, roots under a stone. It noses along with its head low.
func forage() -> void:
	if stage == 0:
		target = good_spot(valley.berries(self), 2.2, 2.8)
		if not target.is_finite():
			finish()
			return
		stage = 1
	elif stage == 1:
		life.wants_sniff = 0.35
		if reach(target, walk() * 0.86, 0.45, false):
			stage = 2
			until = now() + dice.randf_range(6.0, 12.0)
	elif stage == 2:
		life.wants_sniff = 0.82 + 0.12 * sin(now() * 2.3)
		if now() > until:
			hunger = maxf(0.0, hunger - 0.16)
			if dice.randf() < 0.5:
				stage = 0
			else:
				finish()


## A wolf has come too near. The bear rises to be seen, and if that is not enough it comes down
## running, pulls up short and watches the wolf think better of it.
func face_off() -> void:
	var wolf := threat
	if wolf == null and stage < 4:
		next_quarrel = now() + 40.0
		life.wants_height = false
		if life.height < 0.02:
			finish()
		return
	if wolf:
		look_at(wolf.at, 1.0, 0.6)
	if stage == 0:
		life.halt()
		next_quarrel = now() + dice.randf_range(90.0, 180.0)
		until = now() + 3.0
		stage = 1
	elif stage == 1:
		life.facing = atan2(wolf.at.x - life.at.x, wolf.at.y - life.at.y)
		if absf(angle_difference(life.yaw, life.facing)) < 0.3 or now() > until:
			life.wants_height = true
			stage = 2
			until = now() + dice.randf_range(3.2, 5.0)
	elif stage == 2 and now() > until:
		life.wants_height = false
		stage = 3
	elif stage == 3 and life.height < 0.03:
		if life.at.distance_to(wolf.at) < 9.0:
			valley.make_noise(life.at, 13.0, false, life)
			life.facing = INF
			life.go(wolf.at - life.at.direction_to(wolf.at) * 2.6, life.build.run * 0.86, false)
			until = now() + 1.7
		else:
			until = now()
		stage = 4
	elif stage == 4 and now() > until:
		life.halt()
		stage = 5
		until = now() + dice.randf_range(2.4, 4.4)
	elif stage == 5 and now() > until:
		finish()


## Back on its haunches in the sun, like a teddy bear on a shelf.
func sit() -> void:
	if stage == 0:
		target = good_spot(life.at, 3.4 if valley.asleep(kind) else 7.0, 2.8, true, 2.4)
		if not target.is_finite():
			finish()
			return
		stage = 1
	elif stage == 1:
		if reach(target, walk()):
			life.facing = overlook(life.at)
			stage = 2
			until = now() + 4.0
	elif stage == 2:
		if absf(angle_difference(life.yaw, life.facing)) < 0.15 or now() > until:
			life.wants_seat = true
			stage = 3
			until = now() + dice.randf_range(14.0, 30.0)
	elif stage == 3 and now() > until:
		life.wants_seat = false
		tired = maxf(0.0, tired - 0.25)
		stage = 4
	elif stage == 4 and life.seat < 0.02:
		finish()


## Up on its hind legs for a better look and a better smell.
func stand_tall() -> void:
	if stage == 0:
		# In the open, not with its face in the branches.
		if life.land.showing(life.at, overlook(life.at), life.fore, life.aft) < 0.8 or life.land.towering(life.at, 3.2, overlook(life.at)) < 0.7:
			if not lookout.is_finite():
				lookout = good_spot(life.at, 8.0, 2.8, true, 3.2)
			if lookout.is_finite() and not reach(lookout, walk()):
				return
		life.facing = overlook(life.at)
		stage = 1
		until = now() + 4.0
	elif stage == 1:
		if absf(angle_difference(life.yaw, life.facing)) < 0.2 or now() > until:
			life.wants_height = true
			stage = 2
			until = now() + dice.randf_range(6.0, 11.0)
	elif stage == 2 and now() > until:
		life.wants_height = false
		stage = 3
	elif stage == 3 and life.height < 0.02:
		curious = 0.15
		finish()


## A good scratch against bark.
func rub() -> void:
	if stage == 0:
		# It backs up to the tree from the side, so that the viewer sees both of them.
		post = valley.post_for(life, dice)
		if post.is_empty():
			finish()
			return
		target = post.at
		stage = 1
	elif stage == 1:
		if reach(target, walk(), 0.4):
			life.facing = atan2(post.out.x, post.out.y)
			stage = 2
			until = now() + 6.0
	elif stage == 2:
		if absf(angle_difference(life.yaw, life.facing)) < 0.12 or now() > until:
			life.wants_height = not post.sits
			life.wants_seat = post.sits
			life.wants_rub = true
			stage = 3
			until = now() + dice.randf_range(9.0, 16.0)
	elif stage == 3 and now() > until:
		life.wants_rub = false
		life.wants_height = false
		life.wants_seat = false
		stage = 4
	elif stage == 4 and maxf(life.height, life.seat) < 0.02:
		curious = 0.2
		finish()


## --- The wolf ---

func choose_wolf() -> void:
	if valley.asleep("Wolf") or valley.rain > 0.75:
		start("den")
		return
	var prey := scent_prey() if now() > next_hunt else null
	if prey and hunger > 0.42 and tired < 0.7:
		partner = prey
		start("stalk")
		return
	start(pick({"patrol": 0.62, "howl": 0.12 + 0.55 * smoothstep(40.0, 160.0, now() - float(visited.get("howl", -100.0))),
		"drink": thirst * 0.9, "rest": tired * 0.95}))


## The nearest of the herd it can see or smell. Sleepers that keep still are easily passed by.
func scent_prey() -> RefCounted:
	var best := 14.5
	var found: RefCounted
	for mind in valley.minds:
		if mind.kind not in HERD or not valley.about(mind.life):
			continue
		var gap := life.at.distance_to(mind.life.at)
		if mind.life.bed > 0.6 and gap > 11.5:
			continue
		if gap < best:
			best = gap
			found = mind
	return found


## It has shown itself for nothing. The herd will not be had for a good while, and it knows that.
func give_room(seconds: float) -> void:
	berth_until = maxf(berth_until, now() + seconds)
	next_hunt = maxf(next_hunt, berth_until)
	if action == "patrol":
		finish()


## Hungry, it does not leave it to chance. On about every other round it follows its nose to where it
## can watch the herd from, not so close that they would smell it as well.
func trace() -> Vector2:
	if kind != "Wolf" or hunger < 0.42 or tired > 0.7 or now() < maxf(next_hunt, berth_until) or dice.randf() < 0.25:
		return Vector2.INF
	var best := -INF
	var chosen := Vector2.INF
	for mind in valley.minds:
		if mind.kind not in HERD or not valley.about(mind.life):
			continue
		for i in 8:
			var p: Vector2 = mind.life.at + Vector2.from_angle(dice.randf() * TAU) * dice.randf_range(8.5, 11.5)
			if not life.land.fits(p, 0.7) or p.distance_to(life.at) < 4.0:
				continue
			var value: float = life.land.on_stage(p) - 0.04 * p.distance_to(life.at) + 0.6 * dice.randf()
			if value > best:
				best = value
				chosen = p
	return chosen


## A long round of the valley. It never takes the same one twice: it heads for whatever ground it
## has not checked for longest, and stops to read what passed there.
func patrol() -> void:
	if stage == 0:
		target = trace()
		if target.is_finite():
			stage = 1
			tries = 0
			return
		var best := -INF
		for i in 22:
			var p: Vector2 = life.land.somewhere(Vector2(1.5, -7.0), 21.0, 0.7, dice, 6)
			if not p.is_finite() or p.distance_to(life.at) < 5.0:
				continue
			var patch := Vector2i((p / 4.0).round())
			var value := minf(1.0, (now() - float(visited.get(patch, -300.0))) / 240.0) * 1.6 + 0.7 * life.land.on_stage(p) + 0.5 * dice.randf()
			value -= 0.03 * p.distance_to(life.at)
			for other: Creature in life.others:
				if other.kind == "Bear" or other.rank > 0 and kind == "Wolf":
					value -= 2.0 * (1.0 - smoothstep(4.0, 9.0, p.distance_to(other.at)))
					value -= 1.2 * (1.0 - smoothstep(3.0, 7.0, Geometry2D.get_closest_point_to_segment(other.at, life.at, p).distance_to(other.at)))
					if now() < berth_until and other.kind != "Bear":
						value -= 3.0 * (1.0 - smoothstep(7.0, 13.0, p.distance_to(other.at)))
						value -= 2.2 * (1.0 - smoothstep(5.0, 9.0, Geometry2D.get_closest_point_to_segment(other.at, life.at, p).distance_to(other.at)))
			if value > best:
				best = value
				target = p
		if best == -INF:
			finish()
			return
		stage = 1
		tries = 0
	elif stage == 1:
		visited[Vector2i((life.at / 4.0).round())] = now()
		var lope := lerpf(walk(), life.build.trot, 0.35 + 0.35 * sin(began))
		if reach(target, lope):
			stage = 2
			until = now() + dice.randf_range(2.0, 5.0)
		elif hunger > 0.5 and tired < 0.6 and now() > next_hunt and now() - began > 5.0 and dice.randf() < 0.01 and scent_prey():
			finish()
	elif stage == 2:
		life.wants_sniff = 1.0
		if now() > until:
			finish()


func stalk() -> void:
	if not partner or not valley.about(partner.life):
		finish()
		return
	var prey: Creature = partner.life
	var gap := life.at.distance_to(prey.at)
	look_at(prey.at, 1.0, 0.5)
	if gap > 17.0 or now() - began > 50.0:
		hunger = maxf(0.2, hunger - 0.2)
		finish()
		return
	if partner.action == "flee" or prey.speed > 2.4:
		start("chase", dice.randf_range(5.5, 9.0))
		return
	if gap < 4.6:
		start("chase", dice.randf_range(4.5, 7.5))
		return
	# Low and slow. It freezes whenever the prey lifts its head.
	var watched := prey.alert > 0.45 or prey.head_down() < 0.2 and absf(angle_difference(prey.yaw, atan2(life.at.x - prey.at.x, life.at.y - prey.at.y))) < 1.0
	life.wants_crouch = 1.0 if gap < 10.5 else 0.0
	if watched and gap < 9.5 and dice.randf() < 0.97:
		life.pace = 0.05
		if life.travelling():
			life.pace = 0.05
		return
	if stage == 0 or now() > until or not life.travelling():
		stage = 1
		until = now() + 1.1
		life.go(prey.at, 0.72 if gap < 10.5 else life.build.trot, true, true)
	life.pace = 0.72 if gap < 10.5 else life.build.trot


## All out for a few seconds. The herd has the legs, and it knows when it is beaten.
func chase() -> void:
	life.wants_crouch = 0.0
	if not partner or not valley.about(partner.life):
		finish()
		return
	var prey: Creature = partner.life
	var gap := life.at.distance_to(prey.at)
	look_at(prey.at, 1.0, 0.5)
	if stage == 0 or stage == 1 and fmod(now(), 0.5) < 0.05:
		stage = 1
		life.go(prey.at - life.at.direction_to(prey.at) * 1.6, life.build.run, false)
	life.pace = life.build.run * smoothstep(1.5, 3.4, gap)
	if now() > until or gap > 14.0:
		hunger = maxf(0.15, hunger - 0.45)
		tired = minf(1.0, tired + 0.45)
		# Beaten, it leaves the herd alone for a good while.
		next_hunt = now() + dice.randf_range(230.0, 460.0)
		berth_until = now() + dice.randf_range(170.0, 260.0)
		life.halt()
		start("wary", dice.randf_range(3.0, 6.0))
		threat = null


func howl() -> void:
	if stage == 0:
		target = good_spot(Vector2(3.0, -4.0).lerp(life.at, 0.6), 9.0, 3.0)
		if not target.is_finite():
			finish()
			return
		stage = 1
	elif stage == 1:
		if reach(target, walk() * 1.2):
			life.facing = dice.randf_range(-1.2, 1.2)
			life.wants_seat = true
			stage = 2
			until = now() + 3.2
	elif stage == 2 and now() > until:
		life.wants_howl = 1.0
		valley.make_noise(life.at, 30.0, false, life)
		stage = 3
		until = now() + dice.randf_range(3.4, 5.0)
	elif stage == 3 and now() > until:
		life.wants_howl = 0.0
		tries += 1
		stage = 2 if tries < 3 else 4
		until = now() + dice.randf_range(1.6, 3.4)
	elif stage == 4 and now() > until:
		visited["howl"] = now()
		life.wants_seat = false
		finish()


func go_home() -> void:
	if stage == 0:
		target = valley.den_of(kind)
		stage = 1
		tries = 0
	elif reach(target, lerpf(walk(), life.build.trot, 0.5), 0.36, false):
		valley.enter_den(life)
		finish()


## --- The raccoon ---

func choose_raccoon() -> void:
	if valley.asleep("Raccoon") or valley.rain > 0.75:
		start("den")
		return
	start(pick({"wash": 0.36 + 0.34 * hunger + 0.5 * overdue("wash"), "forage": 0.46 + 0.3 * dice.randf(), "patrol": 0.40 + 0.3 * curious}))


## Both hands in the shallows, feeling for snails. It works its way along the beach.
func wash() -> void:
	if stage == 0:
		dabbled = 0
		var place: Vector3 = valley.bank_for(life, dice, Vector2.INF, eaten)
		if not is_finite(place.x):
			finish()
			return
		target = Vector2(place.x, place.y)
		bed_yaw = place.z
		stage = 1
	elif stage == 1:
		if reach(target, walk(), 0.3):
			life.facing = bed_yaw
			stage = 2
			until = now() + dice.randf_range(8.0, 16.0)
	elif stage == 2:
		life.drinking = true
		# Every few seconds it looks up, and its hands go on without it.
		var dabbling := fposmod(until - now(), 4.6) > 1.2
		life.wants_sniff = 0.9 + 0.1 * sin(now() * 7.0) if dabbling else 0.1
		if now() > until:
			hunger = maxf(0.0, hunger - 0.14)
			eaten[Vector2i((life.at / 3.0).round())] = now()
			dabbled += 1
			var next: Vector3 = valley.bank_for(life, dice, Vector2.INF, eaten, 0.55) if dabbled < 4 and dice.randf() < 0.75 else Vector3(INF, INF, 0.0)
			if is_finite(next.x) and life.at.distance_to(Vector2(next.x, next.y)) < 6.0:
				target = Vector2(next.x, next.y)
				bed_yaw = next.z
				life.facing = INF
				stage = 1
			else:
				finish()


## Lets go of everybody. Minds, bodies and the valley all know each other, and would never be freed.
func forget() -> void:
	partner = null
	leader = null
	threat = null
	valley = null
	life.others = []
