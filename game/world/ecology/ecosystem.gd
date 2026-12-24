extends Node3D
## All habitats use the world's render clock. Unlocks have no write path
## back to the profile. A preview can move in either direction.
const Shore := preload("res://world/ecology/shore.gd")
const Ridge := preload("res://world/ecology/ridge.gd")
const Run := preload("res://world/ecology/run.gd")
var understory := preload("res://world/ecology/understory.gd").new()
var shore := Shore.new()
var ridge := Ridge.new()
var crag
var salmon := Run.new()
var year := preload("res://world/ecology/year.gd").new()
var world: Node3D
var visitors: Node3D
var day := 0
var last := -1.0
var t := 0.0
var still := false
var wind := 0.0
var rain := 0.0
var snow := 0.0
var storm := 0.0
var started := false


func configure(residents: Node3D, days: int, quiet: bool) -> void:
	visitors = residents
	world = get_parent()
	if not started:
		add_child(understory)
		understory.setup(world.terrain,visitors.session_seed)
		understory.valley = visitors.valley
		add_child(ridge)
		add_child(shore)
		add_child(salmon)
		add_child(year)
		ridge.setup(world.terrain,visitors.session_seed)
		crag = world.crag
		crag.populate(visitors.session_seed)
		ridge.kid = crag.herd[1].body
		ridge.run = salmon
		salmon.setup(visitors.session_seed)
		started = true
	understory.visible = days >= 90
	for goat in crag.herd:
		goat.body.visible = days >= crag.FIRST_DAY
	if days < day:
		salmon.reset()
		t = 0.0
	day = days
	still = quiet
	last = world.time
	shore.present(world.terrain,day,visitors.session_seed)
	year.configure(self,day)
	salmon.visible = day >= 110
	visible = day >= 60
	if day < 70:
		sample(world.time)
	set_process(day >= 60 and day < 70 and not still)


func _process(_delta: float) -> void:
	sample(world.time)


func sample(seconds: float) -> void:
	if not visible:
		return
	var dt := maxf(seconds-last,0.0) if not still else 0.0
	last = seconds
	t += dt
	var light: float = world.lighting.phase.x
	wind = world.weather.wind
	rain = world.weather.rain
	snow = world.weather.snow
	storm = world.weather.storm
	var bear = visitors.bear if day>=160 else null
	var hour: float = world.lighting.hour
	# Nobody minds an owl that is away in its fir.
	var owl = visitors.night.owl if visitors.night and visitors.night.visible and visitors.night.owl and visitors.night.owl.visible else null
	var strike: float = bear.school.splash if bear and bear.visible else 0.0
	var above := ridge.danger()
	visitors.valley.raptor = above
	if above.is_finite():
		shore.disturbance = Vector2(above.x,above.z)
		shore.frightened = 1.0
	if understory.visible:
		var wolf = visitors.night.wolf if day>=280 and visitors.night.hunting else null
		understory.sample(t,dt,light,rain,owl,wolf,visitors.doe,hour,still)
	shore.sample(t,minf(dt,1.0),light,rain,strike,owl,hour,still)
	ridge.sample(t,day,light,wind,rain)
	crag.sample(t,day,ridge.air_threat(),maxf(rain,storm),hour,still)
	year.sample(self,t,dt,light)
	if salmon.visible:
		# The school keeps swimming while the bear sleeps. Moonlight still
		# picks the backs out of the dark water.
		salmon.sample(t,day>=145,bear,lerpf(0.42,1.0,smoothstep(0.04,0.61,light)))
	if not still:
		stir_water()


## Everything that touches the pond leaves rings on it.
func stir_water() -> void:
	var ripples = world.ripples
	for swimmer: Dictionary in shore.near_water:
		ripples.swim(swimmer.who,Vector2(swimmer.at.x,swimmer.at.z),swimmer.push)
	for kick: Vector3 in shore.kicks:
		world.spray.throw(kick,0.46,3,0.62)
	shore.kicks.clear()
	for blow: Vector3 in crag.clashes:
		# Dust and hair fly, and heads go up all over the valley.
		world.spray.throw(blow,0.62,11)
		visitors.valley.make_noise(Vector2(blow.x,blow.z),16.0)
	crag.clashes.clear()
	if not salmon.visible:
		return
	for splash: Vector4 in salmon.splashes:
		if splash.y<0.1:
			ripples.splash(Vector2(splash.x,splash.z),splash.w)
		world.spray.burst(Vector3(splash.x,splash.y,splash.z),splash.w)
		if splash.w>0.7:
			visitors.valley.make_noise(Vector2(splash.x,splash.z),7.0+4.0*splash.w)
	salmon.splashes.clear()
	for fish in salmon.population:
		var near := smoothstep(-0.22,-0.05,fish.at.y)*(1.0-smoothstep(0.02,0.12,fish.at.y))
		if near>0.05 and fish.mode in ["feeding","seeking brook"]:
			ripples.swim(fish.id,Vector2(fish.at.x,fish.at.z),0.11*near,0.38,0.42)
