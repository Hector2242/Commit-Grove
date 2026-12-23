extends Node2D
## Weather is local to a world camera. Gusts and rain feed the same values
## to the trees, water, wildlife and foreground particles.
const MODES := ["auto","clear","wind","rain","storm","snow"]
const SEQUENCE := ["clear","wind","clear","rain","clear","clear","snow","clear","wind","storm","clear","clear"]
const SPECTRUM := [Color("fa807d"),Color("ffda79"),Color("98e9aa"),Color("75d6ff"),Color("ba9dff")]
var mode := "auto"
var condition := "clear"
var rain := 0.0
var snow := 0.0
var storm := 0.0
var wind := 0.0
var drift := 0.0
var light := 1.0
var last := -1.0
var t := 0.0
var quiet := false
var visitors: Node3D
var nest: Node3D
var day := 0
var tracks := []
var previous := {}
var effects_tick := -1.0
var sky_tick := -1.0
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
	sky_tick = -1.


func update(seconds: float) -> void:
	if not visitors:
		return
	var dt := clampf(seconds-last,0.,0.2) if last>=0. else 0.
	last = seconds
	var request: String = SEQUENCE[floori(seconds/98.)%SEQUENCE.size()] if mode=="auto" else mode
	if quiet and mode=="auto":
		request = "clear"
	if request!=condition:
		condition = request
		sky_tick = -1.
		effects_tick = -1.
	var pace := 1. if quiet else dt*(0.19 if mode=="auto" else 0.57)
	rain = move_toward(rain,1. if condition in ["storm","rain"] else 0.,pace)
	snow = move_toward(snow,1. if condition=="snow" else 0.,pace*0.69)
	storm = move_toward(storm,1. if condition=="storm" else 0.,pace)
	wind = move_toward(wind,1. if condition in ["storm","wind"] else rain*0.34,pace)
	light = world.lighting.phase.x
	t = 0. if quiet else seconds
	drift += 0. if quiet else dt*(0.0014+0.005*wind)
	nest.shelter = move_toward(nest.shelter,1. if storm>0.21 else 0.,1. if quiet else dt*0.65)
	var dim := 1.-0.45*rain-0.26*storm-0.32*snow
	var sun: DirectionalLight3D = world.get_node("Sun")
	var energy: float = world.lighting.energy * dim
	if absf(sun.light_energy-energy)>0.0001:
		sun.light_energy = energy
	if t>=sky_tick or t<sky_tick-0.21:
		sky_tick = t+0.16
		var env: Environment = world.get_node("Environment").environment
		env.ambient_light_energy = 0.93 - 0.16*rain-0.14*storm-0.13*snow
		sky.set_shader_parameter("drift",drift)
		sky.set_shader_parameter("overcast",minf(1.,rain*0.79+snow*0.53+storm*0.21))
		world.terrain.material_override.set_shader_parameter("snowfall",snow)
		lake.set_shader_parameter("rainfall",0. if quiet else rain)
		var gust := wind*(1.16+0.53*sin(2.72*t)+0.39*cos(t*1.38))
		if not world.follows_primary:
			RenderingServer.global_shader_parameter_set("wind_strength",0.0 if quiet else world.WIND_STRENGTH+gust)
	if t>=effects_tick or t<effects_tick-0.05:
		effects_tick = t+1./30.
		footprints()
		queue_redraw()


func footprints() -> void:
	if snow<0.22 or day<160:
		tracks.clear()
		previous.clear()
		return
	while not tracks.is_empty() and t-tracks.front().time>8.0:
		tracks.pop_front()
	var walkers := [visitors.bear,visitors.doe,visitors.buck]
	if visitors.ecology and day>=300:
		walkers.append(visitors.ecology.encounter.elk)
		walkers.append(visitors.ecology.year.calf)
	for animal in walkers:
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
			tracks.append({at=mark,time=t})
			if tracks.size()>96:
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
	var wet := maxf(rain,snow)
	var day_tint := 0.24+0.76*light
	for mark in tracks:
		var fade := 1.-smoothstep(4.,8.,t-mark.time)
		draw_circle(camera.unproject_position(mark.at),1.56*px,Color(0.14,0.29,0.36,fade*0.56*snow))
	var base := camera.unproject_position(Vector3(-8.6,0.,-12.2))
	for i in 34:
		var u := fposmod(t*(0.37+0.11*cos(i))+i*0.617,1.)
		var spread := 11.*sin(i*29.1)+u*(13.*sin(i*3.51)-wind*20.)
		var at := base+Vector2(spread,-u*(10.+7.*cos(i*3.7)))*px
		draw_circle(at,px*(1.+4.*u),Color(0.79,0.97,1.,sin(PI*u)*0.114*day_tint))
	var rainbow := smoothstep(0.76,0.98,cos(t*0.068-1.2))*light*(1.-wet)
	if rainbow>0.01:
		for i in 5:
			var c: Color = SPECTRUM[i]
			c.a = 0.24*rainbow
			draw_arc(base+Vector2(3.,4.)*px,(29.-i*1.48)*px,-2.94,-0.23,28,c,px*1.63)
	if day>=60 and visitors.ecology:
		var ecology = visitors.ecology
		for point in ecology.shore.near_water:
			var pos := camera.unproject_position(point)
			wake(pos,px*(8.+sin(t*3.)),0.34*day_tint,px)
		if ecology.salmon.visible:
			for i in ecology.salmon.splash_points.size():
				var u: float = ecology.salmon.splash_age[i]
				var pos := camera.unproject_position(ecology.salmon.splash_points[i])
				wake(pos,px*(3.+7.*u),0.78*(1.-u)*day_tint,px)
				for j in [-2,-1,1,2]:
					var spray := Vector2(j*(1.2+3.8*u),-4.*u*(1.-u)*(12.-3.*absf(j)))
					draw_rect(Rect2(pos+spray*px,Vector2(px,1.65*px)),Color(0.87,1.,1.,day_tint*(1.-u)))
			if visitors.bear and visitors.bear.visible:
				var shoal = visitors.bear.school
				var elapsed: float = shoal.now-shoal.pass_by.strike
				if elapsed>0. and elapsed<1.9:
					var at: Vector3 = shoal.pass_by.target
					at.y = 0.04
					var radius := elapsed*3.35
					var origin := camera.unproject_position(at)
					var width := camera.unproject_position(at+Vector3.RIGHT*radius).x-origin.x
					for j in 3:
						var a := 0.38+0.79*j
						var ripple := PackedVector2Array()
						for k in 12:
							var angle := a+0.057*k
							ripple.append(origin+Vector2(cos(angle),0.31*sin(angle))*width)
						draw_polyline(ripple,Color(0.64,0.97,1.,0.65*(1.-elapsed/1.9)*day_tint),px)
		if day>=60 and light>0.04:
			var origin := camera.unproject_position(Vector3(8.6,6.23,-1.6))
			for j in 18:
				var u := fposmod(t*(0.15+0.05*cos(j))+j*0.357,1.)
				var leaf := Vector2(58.*sin(8.*j)+sin(u*TAU*1.78+j)*8.-u*(33.+95.*wind),u*126.)
				var color := Color("cbab4d") if j%3==0 else Color("8fa447")
				color.a = (1.-wet*0.51)*day_tint*sin(PI*u)*smoothstep(j-1.,j+1.,2.1+wind*16.)
				if color.a>0.01:
					var start := origin+leaf*px
					draw_line(start,start+Vector2(3.6,1.7).rotated(t*4.+j)*px,color,px*1.5)
	if wet>0.01:
		for j in int(320.*wet):
			var speed := 0.47+0.25*sin(j*3.57)
			var u := fposmod(j*0.674+t*speed*(0.22 if snow>rain else 1.92),1.)
			var x := fposmod(j*0.618034-u*(wind*0.26+0.034)+0.009*snow*sin(j+t*2.),1.)
			var pos := Vector2(x,u)*screen
			if snow>rain:
				draw_circle(pos,px*(0.56+speed),Color(0.92,0.98,1.,0.86*day_tint))
			else:
				draw_line(pos,pos+Vector2(-wind*4.-1.,9.)*speed*px,Color(0.72,0.88,1.,0.41*day_tint),px)
	if storm>0.1:
		# One soft, localized glow in the clouds. No full-screen strobe.
		var flash := pow(maxf(cos(t*0.518-2.1),0.),44.)*storm
		if flash>0.01:
			for i in 9:
				draw_circle(screen*Vector2(0.65,-0.05),(60.+i*14.)*px,Color(0.77,0.85,1.,0.025*flash))
	var flash_strength := meteor()
	if flash_strength>0.:
		var flight := fposmod(t+61.0,73.)
		var at := screen*Vector2(0.536-0.088*flight,0.012+0.073*flight)
		draw_line(at,at+Vector2(16.,-8.)*px,Color(0.84,0.94,1.,0.69*flash_strength),px)


func wake(pos: Vector2, radius: float, amount: float, px: float) -> void:
	for side in [0.,PI]:
		var points := PackedVector2Array()
		for i in 9:
			var angle: float = side-1.28+i*0.32
			points.append(pos+Vector2(cos(angle),0.26*sin(angle))*radius)
		draw_polyline(points,Color(0.84,0.99,1.,amount),px*0.8)
