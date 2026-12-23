extends Node3D
## All habitats use the world's render clock. Unlocks have no write path
## back to the profile. A preview can move in either direction.
const Shore := preload("res://world/ecology/shore.gd")
const Ridge := preload("res://world/ecology/ridge.gd")
const Run := preload("res://world/ecology/run.gd")
var understory := preload("res://world/ecology/understory.gd").new()
var encounter := preload("res://world/ecology/encounter.gd").new()
var shore := Shore.new()
var ridge := Ridge.new()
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
		add_child(encounter)
		understory.setup(world.terrain,visitors.session_seed)
		add_child(ridge)
		add_child(shore)
		add_child(salmon)
		add_child(year)
		ridge.setup(world.terrain,visitors.session_seed)
		salmon.setup(visitors.session_seed)
		started = true
	if days != day or still != quiet:
		encounter.reset(visitors)
	understory.visible = days >= 90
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
	var owl = visitors.night.owl if visitors.night and visitors.night.visible else null
	var strike: float = bear.school.splash if bear and bear.visible else 0.0
	if understory.visible:
		var wolf = visitors.night.wolf if day>=280 and visitors.night.hunting else null
		understory.sample(t,dt,light,rain,owl,wolf,visitors.doe)
	shore.sample(t,minf(dt,1.0),light,rain,strike,owl)
	ridge.sample(t,day,light,wind,rain,world.lighting.phase.w)
	year.sample(self,t,dt,light)
	if salmon.visible:
		# The school keeps swimming while the bear is away at night.
		salmon.sample(t,day>=145,bear,smoothstep(0.04,0.61,light))
