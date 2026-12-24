extends Node2D
## Weather is local to a world camera. Gusts and rain feed the same values
## to the trees, water, wildlife and foreground particles.
const MODES := ["auto","clear","wind","rain","storm","snow"]
## What tends to follow what in changing weather, as chances, and how many seconds each lasts.
const NEXT := {
	"clear": {"clear":3,"wind":4,"rain":3,"snow":1},
	"wind": {"clear":4,"rain":2,"storm":3},
	"rain": {"clear":4,"rain":1,"storm":2,"wind":1},
	"storm": {"rain":3,"clear":3},
	"snow": {"clear":5,"snow":1}}
const LASTS := {"clear":[90.,300.],"wind":[45.,110.],"rain":[60.,150.],"storm":[45.,95.],"snow":[80.,170.]}
const OVERCAST_DAY := Color("8d9ba9")
const OVERCAST_NIGHT := Color("1c2739")
var mode := "auto"
var condition := "clear"
var forecast := "clear"
var changes_at := -1.0
var dice := RandomNumberGenerator.new()
var rain := 0.0
var snow := 0.0
var storm := 0.0
var wind := 0.0
var drift := 0.0
var light := 1.0
## Snow lying on the ground. It builds up under falling snow and melts slowly afterward.
var cover := 0.0
## Distant lightning, 0 to 1. It swells and dies over a second and never strobes.
var flash := 0.0
## The roll that follows it. Large animals lift their heads to it.
var thunder := 0.0
## Seconds since the rain stopped. Wet animals shake themselves off.
var drying := 100.0
## Mist hangs over the pond for a while after rain.
var damp := 0.0
var last := -1.0
var t := 0.0
var quiet := false
var visitors: Node3D
var nest: Node3D
var day := 0
var tracks := []
var previous := {}
var rehearsing := false
var prints := preload("res://world/ecology/tracks.gd").new()
var effects_tick := -1.0
@onready var world := get_parent()
@onready var camera: Camera3D = world.get_node("Camera")
@onready var sky: ShaderMaterial = world.get_node("Environment").environment.sky.sky_material
@onready var lake: ShaderMaterial = world.get_node("Lake").material_override


func configure(wildlife: Node3D, branch: Node3D, days: int, still: bool) -> void:
	visitors = wildlife
	nest = branch
	if day>days:
		tracks.clear()
		previous.clear()
	day = days
	quiet = still
	effects_tick = -1.


func update(seconds: float) -> void:
	if not visitors:
		return
	var dt := clampf(seconds-last,0.,0.2) if last>=0. else 0.
	last = seconds
	var request: String = outlook(seconds) if mode=="auto" else mode
	if quiet and mode=="auto":
		request = "clear"
	if request!=condition:
		condition = request
		effects_tick = -1.
	var pace := 1. if quiet else dt*(0.19 if mode=="auto" else 0.57)
	rain = move_toward(rain,1. if condition in ["storm","rain"] else 0.,pace)
	snow = move_toward(snow,1. if condition=="snow" else 0.,pace*0.69)
	storm = move_toward(storm,1. if condition=="storm" else 0.,pace)
	wind = move_toward(wind,1. if condition in ["storm","wind"] else rain*0.34,pace)
	if quiet:
		cover = snow
	elif snow>0.35:
		cover = move_toward(cover,1.,dt*0.046*snow)
	else:
		cover = move_toward(cover,0.,dt*(0.021+0.05*rain))
	flash = 0. if quiet else lightning(seconds)*smoothstep(0.35,0.9,storm)
	thunder = 0. if quiet else smoothstep(0.02,0.5,lightning(seconds-1.3)+lightning(seconds-1.9))*smoothstep(0.35,0.9,storm)
	drying = 0. if rain>0.42 else drying+dt
	damp = move_toward(damp,1. if rain>0.42 else 0.,dt*(0.3 if rain>0.42 else 0.016))
	light = world.lighting.phase.x
	t = 0. if quiet else seconds
	if not quiet and rain>0.02:
		world.ripples.rain(rain,dt)
	drift += 0. if quiet else dt*(0.0026+0.006*wind)
	nest.shelter = move_toward(nest.shelter,1. if storm>0.21 else 0.,1. if quiet else dt*0.65)
	var dim := 1.-0.60*rain-0.18*storm-0.32*snow
	var sun: DirectionalLight3D = world.get_node("Sun")
	var cloud := minf(1.,rain*0.79+snow*0.53+storm*0.21)
	# Cloud spreads the light, so shadows go soft and pale before they go.
	sun.shadow_opacity = world.lighting.shade*(1.-0.82*cloud)
	RenderingServer.global_shader_parameter_set("grove_weather",Vector4(cloud,damp,cover,flash))
	sky.set_shader_parameter("flash",flash)
	sky.set_shader_parameter("drift",drift)
	var energy: float = world.lighting.energy * dim
	if absf(sun.light_energy-energy)>0.0001:
		sun.light_energy = energy
	# Every frame, or the light and the wind would climb in steps that a fast screen shows.
	var env: Environment = world.get_node("Environment").environment
	env.ambient_light_energy = 0.93 - 0.12*rain-0.10*storm-0.04*snow
	# Distance disappears into the same gray as the sky above it.
	var haze := OVERCAST_NIGHT.lerp(OVERCAST_DAY,light)
	# Under a thunderhead the haze is no brighter than the light that reaches it, or the far firs
	# would stand there like ghosts.
	haze = haze.darkened(0.27*storm)
	env.ambient_light_color = world.lighting.ambient.lerp(haze.lightened(0.16),cloud*0.45)
	env.fog_light_color = world.lighting.fog.lerp(haze,cloud*0.88)
	env.fog_depth_begin = world.lighting.fog_start-13.*cloud
	env.fog_depth_end = world.lighting.fog_end-(24.+20.*storm)*cloud
	sky.set_shader_parameter("overcast",cloud)
	sky.set_shader_parameter("gloom",storm)
	world.terrain.material_override.set_shader_parameter("snowfall",cover)
	for ice in [world.crag.icicles, world.crag.pillows]:
		ice.visible = cover>0.2 or rehearsing
	lake.set_shader_parameter("rainfall",0. if quiet else rain)
	if not world.follows_primary:
		var breath := 0.12*sin(t*0.23)+0.08*sin(t*0.61+1.7)
		RenderingServer.global_shader_parameter_set("wind_strength",0.0 if quiet else world.WIND_STRENGTH+breath+wind*(1.05+0.22*sin(t*0.9)))
	world.air.show_weather(rain,snow,wind,world.lighting.phase.x,quiet)
	world.air.show_mist(maxf(maxf(world.lighting.phase.w,0.42*(1.-light)*(1.-snow)),0.75*damp)*(1.-rain))
	world.air.show_rainbow(0. if quiet else smoothstep(0.55,0.98,maxf(cos(t*0.068-1.2),minf(1.,1.6*damp*(1.-rain))))*light*(1.-0.8*world.lighting.phase.z)*(1.-maxf(rain,snow)))
	if meteor()>0.:
		queue_redraw()
	if t>=effects_tick or t<effects_tick-0.05:
		effects_tick = t+1./30.
		footprints()
		queue_redraw()


## Changing weather draws its next turn when the last one is over, so no two afternoons are alike.
func outlook(seconds: float) -> String:
	if changes_at<0. or seconds<changes_at-400.:
		dice.seed = visitors.session_seed^77031
		forecast = "clear"
		changes_at = seconds+dice.randf_range(50.,120.)
	while seconds>=changes_at:
		var chances: Dictionary = NEXT[forecast]
		var total := 0
		for kind in chances:
			total += chances[kind]
		var pick := dice.randi_range(1,total)
		for kind in chances:
			pick -= chances[kind]
			if pick<=0:
				forecast = kind
				break
		changes_at += dice.randf_range(LASTS[forecast][0],LASTS[forecast][1])
	return forecast


## One soft double pulse behind the clouds, then a long wait.
func lightning(seconds: float) -> float:
	var round_time := 17.
	var turn := floorf(seconds/round_time)
	var begin := 3.+9.*fposmod(sin(turn*12.9898)*43758.5453,1.)
	var age := seconds-turn*round_time-begin
	if age<0. or age>1.9:
		return 0.
	var first := smoothstep(0.,0.16,age)*exp(-3.6*maxf(0.,age-0.16))
	var second := smoothstep(0.45,0.66,age)*exp(-2.7*maxf(0.,age-0.66))
	return clampf(0.62*first+second,0.,1.)*smoothstep(1.9,1.4,age)


## Shows everything the weather can bring, for the one hidden picture in which the graphics driver
## prepares it all: the first print in the first snow should not stop the picture either.
func rehearse(on: bool) -> void:
	rehearsing = on
	world.air.rehearse(on)
	for ice in [world.crag.icicles, world.crag.pillows]:
		ice.visible = on or cover>0.2
	lay_out_prints()
	prints.visible = on or cover>0.2


func lay_out_prints() -> void:
	if not prints.is_inside_tree():
		world.add_child(prints)
		prints.setup(world.terrain)


func footprints() -> void:
	lay_out_prints()
	prints.show_at(t,cover)
	if cover<0.22 or day<160:
		if not tracks.is_empty():
			prints.clear()
		tracks.clear()
		previous.clear()
		return
	while not tracks.is_empty() and t-tracks.front().time>prints.LASTS:
		tracks.pop_front()
	for animal in visitors.bodies.values():
		if not animal or not animal.is_visible_in_tree():
			continue
		# Use the foot solver's four actual support points. A stationary
		# animal does not stamp the same place again every frame.
		for foot in 4:
			var key: int = animal.get_instance_id()*4+foot
			var mark: Vector3 = animal.foot_positions[foot]
			var height: float = world.terrain.height_at(mark.x,mark.z)
			if absf(mark.y-height)>0.092 or mark.distance_to(previous.get(key,Vector3.INF))<0.32:
				continue
			previous[key] = mark
			stamp(mark,animal.life.yaw,Vector2(0.25,0.31) if animal.life.kind=="Bear" else Vector2(0.125,0.185)*animal.life.size/0.42)
	var small: Array = visitors.ecology.understory.residents if visitors.ecology else []
	for i in small.size():
		# Rabbits land on all four at once, the hind feet in front.
		if small[i].landed<0.9 or not small[i].body.visible:
			continue
		var spot: Vector3 = visitors.ecology.understory.surface(small[i].at)
		if spot.distance_to(previous.get(-1-i,Vector3.INF))<0.16:
			continue
		previous[-1-i] = spot
		var way := Vector3(cos(small[i].yaw),0.,-sin(small[i].yaw))
		for side: float in [-0.06,0.06]:
			stamp(spot+way*0.10+way.cross(Vector3.UP)*side*small[i].size,small[i].yaw+PI*0.5,Vector2(0.075,0.150)*small[i].size)
		stamp(spot-way*0.10,small[i].yaw+PI*0.5,Vector2(0.085,0.085)*small[i].size)


func stamp(at: Vector3, heading: float, size: Vector2) -> void:
	tracks.append({at=at,time=t})
	prints.press(at,heading,size,t)
	if tracks.size()>prints.COUNT:
		tracks.pop_front()


func meteor() -> float:
	var flight := fposmod(t+61.0,73.)
	if quiet or light>=0.18 or maxf(rain,snow)>=0.1 or flight>=1.08:
		return 0.
	return sin(flight*PI/1.08)


func _draw() -> void:
	if quiet or not visitors or not camera.is_inside_tree():
		return
	var screen := get_viewport_rect().size
	var px := maxf(1.,screen.y/540.)
	var flash_strength := meteor()
	if flash_strength>0.:
		var flight := fposmod(t+61.0,73.)
		var at := screen*Vector2(0.536-0.088*flight,0.012+0.073*flight)
		draw_line(at,at+Vector2(16.,-8.)*px,Color(0.84,0.94,1.,0.69*flash_strength),px)
