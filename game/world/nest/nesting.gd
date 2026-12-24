extends Node3D
## The calendar tracks nest development. The birds react to light, cover,
## live feeding sites, and the young birds' condition.
const Bird := preload("res://world/nest/bluebird.gd")
const Bough := preload("res://world/nest/bough.gd")
const FIRST_DAY := 20
const PERIOD := 21
const FIRST_EGG := 7
const HATCH := 12
const LEAVE := 18
const PERCH := Bough.PERCH
const COVER := PERCH+Vector3(3.1,1.0,-1.7)
## Where she sits on the eggs, down in the bowl.
const BROOD := Vector3(-0.06,0.335,0.02)
const STEP := 1.0/30.0
const LEAVE_RANGE := 41.0
var limb: Bough
var parent_bird: Bird
var chicks: Array[Bird] = []
var calls_enabled := false
var voice: AudioStreamPlayer
var day := -1
var age := -1
var still := false
var shelter := 0.0
var start_time := -1.0
var leader: Node3D
var rng := RandomNumberGenerator.new()
var parent := {}
var young := []
var elapsed := 0.0
var blend := 1.0
var laid := 0.0
var settled := 0.0
var frame_time := 0.0
var feeding_spots: Array[Vector3] = []
var foraged := PackedFloat32Array()
var last_note := -12.0
var farewell := false
var habitat: Node3D
@onready var world := get_parent()


func _ready() -> void:
	position = Vector3(-0.86,6.28,-11.96)
	scale = Vector3.ONE * 0.47
	set_process(false)
	world.light_changed.connect(light_changed)
	hide()


func light_changed(daylight: float) -> void:
	if visible and still:
		sample(0.0,daylight<0.32)


func build() -> void:
	limb = Bough.new()
	add_child(limb)
	limb.build()
	parent_bird = Bird.new()
	add_child(parent_bird)
	parent_bird.build(false)
	for i in 2:
		var bird := Bird.new()
		add_child(bird)
		bird.build(true)
		chicks.append(bird)


func present(days: int, reduced: bool) -> void:
	var old_age := age
	var jumped := days != day and days != day+1
	age = (days-FIRST_DAY)%PERIOD if days >= FIRST_DAY else -1
	still = reduced
	visible = age >= 0
	if jumped:
		farewell = false
	if old_age >= 0 and old_age <= LEAVE and (age > LEAVE or age < 0) and day >= 0 and not still and not parent.is_empty() \
			and parent.state not in ["away","gone"]:
		# The family has left and the season is over. She flies off, she does not blink out.
		farewell = true
		parent.state = "farewell"
		parent.goal = PERCH+Vector3(LEAVE_RANGE*0.8,11.0,-15.0)
	elif age >= 0 and age <= LEAVE:
		farewell = false
	set_process(visible and (age <= LEAVE or farewell) and not still)
	if voice and (still or age < HATCH or age >= LEAVE):
		voice.stop()
	if not visible:
		day = days
		return
	if not limb:
		build()
	if days != day:
		if old_age > 0 and old_age < FIRST_EGG:
			limb.tiers[old_age-1].transform = Transform3D.IDENTITY
		day = days
		start_time = -1.0
		elapsed = 0.0
		frame_time = 0.0
		last_note = -12.0
		laid = 0.0
		if (parent.is_empty() or jumped or age == 0 or old_age > LEAVE) and not farewell:
			reset_family(old_age >= 0 and not still)
	update_pose()


## `arriving` keeps the adult where it is, or brings it in on the wing, instead of
## putting it on the perch between two frames.
func reset_family(arriving := false) -> void:
	rng.seed = 17703+day*9277
	var before := parent
	parent = actor(roost())
	if arriving:
		if before.is_empty() or before.state in ["away","gone","farewell"]:
			parent.at = PERCH+Vector3(15.5,4.6,-7.5)
		else:
			parent.at = before.at
			parent.velocity = before.velocity
			parent.yaw = before.yaw
			parent.flap = before.flap
		parent.previous = parent.at
		parent.last_yaw = parent.yaw
		parent.goal = roost()
		parent.state = "inbound"
	young = [actor(nest_spot(0)),actor(nest_spot(1))]
	for i in young.size():
		young[i].need = rng.randf_range(0.44,0.77)
		young[i].confidence = rng.randf_range(0.09,0.29)
	foraged.fill(-24.0)


func actor(at: Vector3) -> Dictionary:
	return {at=at,previous=at,velocity=Vector3.ZERO,goal=at,state="rest",
		flap=0.0,last_flap=0.0,stroke=0.0,last_stroke=0.0,launch=0.0,bend=1.0,
		yaw=-0.12,last_yaw=-0.12,need=0.28,payload="",pause=0.0,confidence=0.0,site=-1}


func _process(_delta: float) -> void:
	if not world.paused and not still:
		update_pose()


func update_pose() -> void:
	var sleeping: bool = world.lighting.phase.x < 0.32
	if leader and leader.day == day:
		start_time = leader.start_time
		if not still:
			frame_time = leader.frame_time
			blend = leader.blend
			parent = leader.parent
			young = leader.young
			laid = leader.laid
			render_family(frame_time,sleeping)
			return
	elif start_time < 0.0 and (age != LEAVE or not sleeping):
		start_time = world.time
	sample(maxf(0.0,world.time-start_time) if start_time >= 0.0 else 0.0,sleeping)


func sample(seconds: float, sleeping := false) -> void:
	if not still and (age <= LEAVE or farewell):
		if seconds<frame_time:
			reset_family()
			elapsed = 0.0
			laid = 0.0
		var stop := minf(seconds,elapsed+1.0)
		while elapsed+STEP<=stop:
			elapsed += STEP
			parent.previous = parent.at
			parent.last_yaw = parent.yaw
			parent.last_flap = parent.flap
			parent.last_stroke = parent.stroke
			for chick in young:
				chick.previous = chick.at
				chick.last_yaw = chick.yaw
			think(elapsed,sleeping)
			beat_wings()
		blend = clampf((seconds-elapsed)/STEP,0.0,1.0)
	frame_time = seconds
	render_family(0.73 if still else seconds,sleeping)


## She sits on the clutch once it is laid. Before and after that she keeps the perch.
func roost() -> Vector3:
	return BROOD if age > FIRST_EGG and age < HATCH else PERCH


## Wings open within a few strokes of leaving and fold only once the feet are down.
func beat_wings() -> void:
	var airborne: bool = parent.state in ["forage","inbound","lead","depart","cover","farewell"] and parent.launch <= 0.0
	airborne = airborne and Vector3(parent.velocity).length_squared() > 0.02
	parent.flap = move_toward(parent.flap,1.0 if airborne else 0.0,STEP*(6.5 if airborne else 3.4))
	# Hard strokes to climb and to brake, an easy bounding rhythm between.
	var toil := clampf(0.4+0.22*parent.velocity.y+0.5*(1.0-smoothstep(0.4,2.6,parent.at.distance_to(parent.goal))),0.25,1.0)
	parent.stroke += STEP*lerpf(4.9,7.6,toil)


func think(t: float, sleeping: bool) -> void:
	var flight_day := age == LEAVE
	if parent.state == "farewell":
		steer(parent,7.6,true)
		if parent.at.distance_to(parent.goal)<3.0 or parent.at.distance_to(PERCH)>LEAVE_RANGE:
			parent.state = "gone"
			farewell = false
		return
	var building := age > 0 and age < FIRST_EGG
	var feeding := age >= HATCH and age < LEAVE
	var eagle := Vector3.INF
	var visitors = world.weather.visitors
	if visitors and visitors.ecology:
		eagle = visitors.ecology.ridge.air_threat()
	var dangerous := shelter > 0.31 or (eagle.is_finite() and to_global(parent.at).distance_squared_to(eagle)<28.0)
	if sleeping and parent.state in ["forage","search","lead","guide","depart"]:
		parent.state = "inbound"
		parent.goal = roost()
		parent.payload = ""
	if dangerous and parent.state not in ["cover","away","gone"]:
		parent.state = "cover"
		parent.goal = COVER
		parent.payload = ""
	if parent.state == "cover" and not dangerous:
		parent.state = "inbound"
		parent.goal = roost()
	if parent.state == "away" and not dangerous and not sleeping:
		parent.state = "inbound"
		parent.goal = roost()
	if parent.launch > 0.0:
		parent.launch -= STEP
	for i in young.size():
		chick_step(i,t,flight_day,feeding,sleeping,dangerous)
	if parent.state == "cover":
		if steer(parent,7.4,true):
			parent.state = "away"
		return
	if parent.state in ["away","gone"]:
		return
	parent.pause -= STEP
	match parent.state:
		"rest":
			parent.yaw = lerp_angle(parent.yaw,-0.12,STEP*3.1)
			if sleeping or parent.pause > 0.0:
				return
			if flight_day and young[0].confidence > 0.38 and young[0].state == "rest" and young[1].state == "rest":
				parent.goal = choose_site("guide",t)
				parent.state = "lead"
			elif building and laid < 1.0:
				depart_for("twig",t)
			elif feeding and maxf(young[0].need,young[1].need) > 0.65:
				depart_for("meal",t)
			elif age == 0 and parent.site < 0:
				depart_for("site",t)
			elif age > FIRST_EGG and age < HATCH:
				# Off the eggs for a quick bite, then straight back.
				depart_for("",t)
		"forage":
			if sleeping:
				parent.payload = ""
				parent.goal = roost()
				parent.state = "inbound"
			elif parent.launch > 0.0:
				return
			elif steer(parent,7.8,true):
				parent.state = "search"
				parent.pause = rng.randf_range(0.28,0.9)
		"search":
			if parent.pause<=0.0:
				if parent.site >= 0 and parent.site<foraged.size():
					foraged[parent.site] = t
				parent.goal = roost()
				parent.state = "inbound"
				parent.bend = -1.0 if rng.randf() < 0.5 else 1.0
		"inbound":
			if steer(parent,8.8,false):
				parent.state = "offer" if parent.payload in ["twig","meal"] else "rest"
				parent.pause = rng.randf_range(0.28,0.64)
				if roost() == BROOD:
					parent.pause = rng.randf_range(24.0,46.0)
		"offer":
			parent.yaw = lerp_angle(parent.yaw,-0.12,STEP*4.4)
			if parent.payload == "twig":
				laid = minf(1.0,laid+STEP*1.4)
			if parent.pause<=0.0 and (parent.payload != "twig" or laid >= 1.0):
				if parent.payload == "meal":
					var recipient: Dictionary = young[0] if young[0].need>young[1].need or emergence(1,t)<0.8 else young[1]
					recipient.need = maxf(0.14,recipient.need-0.62)
				parent.payload = ""
				parent.state = "rest"
				parent.pause = rng.randf_range(0.7,1.5)
		"lead":
			if steer(parent,6.2,false):
				parent.state = "guide"
				parent.pause = rng.randf_range(0.6,1.1)
		"guide":
			var arriving: bool = young[0].state == "follow" and young[1].state == "follow"
			if arriving and parent.pause<=0.0:
				var away: Vector3 = parent.at-PERCH
				away.y = 0.0
				parent.goal = PERCH+away.normalized()*(LEAVE_RANGE+5.0)+Vector3.UP*2.0
				parent.state = "depart"
		"depart":
			steer(parent,6.2,true)
			var older_out: bool = young[0].at.distance_squared_to(PERCH)>LEAVE_RANGE*LEAVE_RANGE
			var younger_out: bool = young[1].at.distance_squared_to(PERCH)>LEAVE_RANGE*LEAVE_RANGE
			if older_out and younger_out:
				parent.state = "gone"
				for chick in young:
					chick.state = "away"


func chick_step(index: int, t: float, flight_day: bool, feeding: bool, sleeping: bool, danger: bool) -> void:
	var chick: Dictionary = young[index]
	if feeding and emergence(index,t)>0.7:
		chick.need = minf(1.0,chick.need+STEP*(0.054+index*0.005))
	if not flight_day or chick.state == "away":
		return
	if chick.state in ["follow","shelter","covered"]:
		if danger:
			chick.goal = COVER+Vector3(-0.36+index*0.57,-0.03,0.22)
			chick.state = "covered" if steer(chick,6.7,true) else "shelter"
			return
		if sleeping or chick.state != "follow" or parent.state == "inbound":
			chick.state = "shelter"
			chick.goal = nest_spot(index)
			if steer(chick,6.7,false):
				chick.state = "rest"
			return
	if chick.state == "rest" and not sleeping and not danger:
		var near_adult: bool = parent.at.distance_squared_to(chick.at)<272.0
		var cue: bool = near_adult and parent.state in ["lead","guide"]
		chick.confidence += STEP*(0.085+0.19*float(cue)-0.036*index)
		if chick.confidence > 0.74+0.11*index and cue:
			chick.state = "follow"
	if chick.state == "follow":
		var forward := Vector3(cos(parent.yaw),0.0,-sin(parent.yaw))
		var spacing := forward.cross(Vector3.UP)*(0.64 if index == 0 else -0.69)
		chick.goal = parent.at-forward*(0.78+index*0.57)+spacing+Vector3.DOWN*0.11
		steer(chick,6.9-index*0.42,false)


func depart_for(payload: String, t: float) -> void:
	parent.payload = payload
	parent.goal = choose_site(payload,t)
	parent.state = "forage"
	parent.launch = 0.26
	parent.bend = -1.0 if rng.randf() < 0.5 else 1.0


func scan_sites() -> void:
	feeding_spots.clear()
	if habitat:
		for plot in habitat.patches+habitat.glades:
			if plot.stage >= 4 and plot.visible:
				feeding_spots.append(plot.anchor+Vector3.UP*0.98)
	# Leaf litter and branch tips remain available before the beds bloom.
	for offset: Vector2 in [Vector2(2.4,-7.8),Vector2(-4.1,-8.6),Vector2(6.8,-5.7),Vector2(-7.2,-6.3)]:
		var height: float = world.terrain.height_at(offset.x,offset.y)
		if height>0.13:
			feeding_spots.append(Vector3(offset.x,height+0.68,offset.y))
	if foraged.size() != feeding_spots.size():
		foraged.resize(feeding_spots.size())
		foraged.fill(-24.0)


func choose_site(purpose: String, t: float) -> Vector3:
	scan_sites()
	var here := to_global(parent.at)
	var best := -INF
	var result := here
	var nest_origin := to_global(PERCH)
	for i in feeding_spots.size():
		var spot := feeding_spots[i]
		var distance := here.distance_to(spot)
		var yield_value := clampf((t-foraged[i])*0.095,0.0,1.0)
		var merit := yield_value-distance*0.04+rng.randf_range(0.0,0.76)
		if purpose == "guide":
			var away := nest_origin.distance_to(spot)
			merit = -absf(4.5-away)*0.42+rng.randf_range(0.0,0.56)
		if merit>best:
			best = merit
			parent.site = i
			result = spot
	var local := to_local(result)
	if purpose == "guide":
		var cue_at := PERCH+(local-PERCH).limit_length(13.5)
		cue_at.y = maxf(PERCH.y-0.5,cue_at.y)
		return cue_at
	return local


func steer(state: Dictionary, speed: float, clear_ground: bool) -> bool:
	var at: Vector3 = state.at
	var target: Vector3 = state.goal
	if at.distance_squared_to(target)<0.056:
		state.at = target
		state.velocity = Vector3.ZERO
		return true
	var difference := target-at
	var intent := (difference*3.6).limit_length(speed)
	# Fly a bowed line, not a ruled one. It straightens out for the landing.
	var bow: float = 0.42*state.get("bend",0.0)*smoothstep(2.5,8.0,difference.length())
	intent = intent.rotated(Vector3.UP,bow)
	var ahead := to_global(at+intent*0.15)
	var floor_height: float = world.terrain.height_at(ahead.x,ahead.z)
	if clear_ground or difference.length_squared()>0.4:
		intent.y = maxf(intent.y,(floor_height+0.61-ahead.y)*9.0)
	var velocity: Vector3 = state.velocity.lerp(intent,1.0-exp(-STEP*5.0))
	state.velocity = velocity
	state.at += velocity*STEP
	if Vector2(velocity.x,velocity.z).length_squared()>0.04:
		state.yaw = lerp_angle(state.yaw,atan2(-velocity.z,velocity.x),0.41)
	return false


func emergence(index: int, t: float) -> float:
	if age < HATCH+index:
		return 0.0
	if age > HATCH+index or still:
		return 1.0
	return smoothstep(1.35,3.15,t)


func nest_spot(index: int) -> Vector3:
	return Vector3(-0.232+index*0.478,0.344,0.042-0.058*index)


func render_family(t: float, sleeping: bool) -> void:
	var a := emergence(0,t)
	var b := emergence(1,t)
	limb.arrange(age,t,a,b)
	parent_bird.visible = (age <= LEAVE or farewell) and (still or parent.state not in ["away","gone"])
	if age > 0 and age < FIRST_EGG:
		var amount := 1.0 if still or sleeping else laid
		var course := limb.tiers[age-1]
		course.visible = amount > 0.01
		course.scale = Vector3(0.52+0.48*amount,1.0,0.52+0.48*amount)
		course.position.y = (1.0-amount)*0.108
	if parent_bird.visible:
		var bow := 0.0
		if not still and not sleeping and parent.state == "offer":
			bow = 0.62+0.24*sin(t*8.0)
		elif age == FIRST_EGG and not sleeping:
			bow = 0.14+0.12*sin(t*1.83)
		var flying := 0.0 if still else smoothstep(0.0,1.0,lerpf(parent.last_flap,parent.flap,blend))
		var gap: float = parent.at.distance_to(parent.goal)
		var flare: float = flying*(1.0-smoothstep(0.25,2.1,gap)) if parent.state in ["inbound","lead"] else 0.0
		var crouch := 0.0 if still else sin(PI*clampf(parent.launch/0.26,0.0,1.0))
		var sit := 1.0 if roost() == BROOD and (still or parent.state == "rest") else 0.0
		settled = sit if still else move_toward(settled,sit,0.05)
		parent_bird.position = roost() if still else parent.previous.lerp(parent.at,blend)
		parent_bird.rotation.y = -0.12 if still else lerp_angle(parent.last_yaw,parent.yaw,blend)
		parent_bird.position += Vector3(0.12,-0.13,0.0)*bow
		parent_bird.twig.visible = not still and parent.payload == "twig" and parent.state in ["inbound","offer"]
		parent_bird.meal.visible = not still and parent.payload == "meal" and parent.state in ["inbound","offer"]
		var roosting := sleeping and flying < 0.15
		parent_bird.pose(t,flying,-0.24 if roosting else 0.081*sin(t*2.4)-0.078-0.92*bow,0.0,roosting,-0.76*bow,
			lerpf(parent.last_stroke,parent.stroke,blend),flare,crouch,settled)
	for i in chicks.size():
		render_chick(i,a if i == 0 else b,t,sleeping)


func render_chick(index: int, emerged: float, t: float, sleeping: bool) -> void:
	var chick := chicks[index]
	var state: Dictionary = young[index]
	chick.visible = age <= LEAVE and emerged > 0.22 and (still or state.state not in ["away","covered"])
	if not chick.visible:
		return
	var size := lerpf(0.34,0.61,clampf((age-HATCH-index)/5.0,0.0,1.0))
	chick.scale = Vector3.ONE*size
	if not still and state.state in ["follow","shelter"]:
		chick.position = state.previous.lerp(state.at,blend)
		chick.rotation.y = lerp_angle(state.last_yaw,state.yaw,blend)
		chick.pose(t,0.94,0.08,0.0,false,0.17)
		return
	var peep := 0.0
	var safe_to_call: bool = not still and not sleeping and parent.state not in ["cover","away"]
	if safe_to_call and emerged >= 1.0 and state.need > 0.69 and age < LEAVE:
		var adjusted := t+index*0.62
		var note := fposmod(adjusted,3.7-1.25*float(state.need))
		peep = smoothstep(0.0,0.09,note)*(1.0-smoothstep(0.16,0.29,note))
		if calls_enabled and peep>0.2 and t-last_note>0.31 and not world.paused:
			chirp(index)
			last_note = t
	var turn := smoothstep(0.4,0.83,state.confidence) if age == LEAVE and not still else 0.0
	chick.rotation.y = lerp_angle(PI+0.23-0.17*sin(t*2.1+index),-0.16,turn)
	chick.position = nest_spot(index)+Vector3(0.0,(emerged-1.0)*0.36+0.069*peep+0.11*turn,0.0)
	chick.pose(t+index*0.91,turn*0.72,-0.17 if sleeping else 0.23+0.27*peep,peep,sleeping)


func chirp(index: int) -> void:
	if not voice:
		voice = AudioStreamPlayer.new()
		voice.stream = whistle()
		voice.volume_db = -22
		# The scene stands still between two pictures. A call does not.
		voice.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(voice)
	voice.pitch_scale = 1.06 if index == 1 else 0.97
	voice.play()


static func whistle() -> AudioStreamWAV:
	var sound := AudioStreamWAV.new()
	sound.mix_rate = 22050
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	var samples := roundi(0.144*sound.mix_rate)
	var data := PackedByteArray()
	data.resize(samples*2)
	var phase := 0.0
	for i in samples:
		var u := float(i)/samples
		phase += TAU * (2480+867*sin(PI*u)+61*sin(18*u))/sound.mix_rate
		var wave := sin(phase) + 0.12*sin(phase*2.0)
		data.encode_s16(i*2,roundi(23000*wave*pow(sin(PI*u),2.0)))
	sound.data = data
	return sound
