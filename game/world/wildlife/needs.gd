extends RefCounted
## A private memory per animal. Higher values mean more urgent needs.
## Route planning reads the choice. Speculative footsteps never satisfy it.
var hunger := 0.51
var thirst := 0.29
var fatigue := 0.19
var fear := 0.0
var curiosity := 0.37
var social := 0.0
var heat := 0.0
var action := "explore"
var catches := 0
var meals := 0
var last_strike := -INF
var last_review := -1.
var last_choice := -1.
var home := Vector2.ZERO
var water := Vector2.ZERO
## Where this animal sleeps at night. Naps and bad weather use home.
var bed := Vector2.INF
var bed_chosen := 0.0
## True from the time it turns in until it gets up. Danger still wakes it.
var bedtime := false
var companion := Vector2.INF
var companion_speed := Vector2.ZERO
var attraction := 0.
var sleeping := false
var reached := {}
var species: String


func _init(kind: String, seed_value: int) -> void:
	species = kind
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value ^ kind.hash()
	hunger = 0.91 if kind=="Bear" else rng.randf_range(0.43,0.68)
	thirst = rng.randf_range(0.23,0.52)
	curiosity = rng.randf_range(0.24,0.54)
	fatigue = rng.randf_range(0.11,0.33)


func catch_fish(strike: float) -> void:
	if strike<=last_strike:
		return
	last_strike = strike
	catches += 1
	meals += 1
	hunger = maxf(0.,hunger-0.49)
	thirst = maxf(0.,thirst-0.34)
	if meals>=2:
		fatigue = 1.
		action = "rest"


func review(t: float, at: Vector2, moving: bool, eating: bool, danger: float,
	light: float, wet: float, cold: float, friend := Vector2.INF, fish := 0.) -> void:
	if t<last_review:
		last_review = -1.
		last_choice = -1.
	var dt := clampf(t-last_review,0.,0.55) if last_review>=0. else 0.
	if last_review>=0. and dt<0.26 and danger<=fear:
		return
	last_review = t
	heat = clampf(1.64*light-0.98-cold-0.61*wet,-1.,1.)
	fear = maxf(danger, fear-dt*0.32)
	if friend!=Vector2.INF and companion!=Vector2.INF and dt>0.:
		companion_speed = companion_speed.lerp(((friend-companion)/dt).limit_length(2.2),minf(1.,dt*2.))
	else:
		companion_speed = Vector2.ZERO
	companion = friend
	attraction = fish
	var pair := friend!=Vector2.INF
	var gap := at.distance_to(friend) if pair else 0.
	social = move_toward(social,smoothstep(4.3,8.1,gap),dt*0.32)
	hunger = clampf(hunger+dt*(-0.12 if eating else (0.003 if species=="Bear" else 0.012)),0.,1.)
	var drinking := not moving and at.distance_squared_to(water)<1.54
	thirst = clampf(thirst+dt*(-0.25 if drinking else 0.009+0.007*maxf(heat,0.)),0.,1.)
	fatigue = clampf(fatigue+dt*(-0.055 if sleeping else (0.009 if moving else -0.005)),0.,1.)
	curiosity = clampf(curiosity+dt*(-0.043 if moving else 0.022),0.,1.)
	if not moving:
		reached[Vector2i(at.round())] = t
	if reached.size()>14:
		reached.erase(reached.keys()[0])
	if bedtime and fear<=0.38:
		action = "rest"
		last_choice = t
		if sleeping:
			meals = 0
		return
	if fear>0.38 or wet>0.57:
		action = "shelter"
		last_choice = t
		return
	if sleeping:
		action = "rest"
		meals = 0
		return
	if t-last_choice<1.4 and last_choice>=0.:
		return
	last_choice = t
	var options := {"explore":0.28+curiosity*0.43, "feed":hunger,
		"drink":thirst, "rest":fatigue*fatigue, "follow":social,
		"shade":maxf(heat,0.)*fatigue, "sun":maxf(0.,-heat)*0.84*smoothstep(0.02,0.24,light)}
	if species=="Bear":
		options["feed"] += 0.32*fish
		if meals>=2:
			options["rest"] = 1.6
	var best := -1.
	for key in options:
		var value: float = options[key]+(0.085 if key==action else 0.)
		if value>best:
			best = value
			action = key


func destination() -> Vector2:
	match action:
		"drink": return water
		"rest","shelter","shade": return bed if bedtime and bed.is_finite() else home
		"follow": return companion
	return Vector2.INF
