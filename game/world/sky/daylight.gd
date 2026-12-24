extends RefCounted
## A single sky clock for every camera. It never changes the calendar used by the ledger.
const MODES := ["local", "dawn", "morning", "day", "golden", "sunset", "night", "fast"]
# A preset holds the light at a representative hour. Keep day/night keys for older preferences.
const HOURS := {"dawn": 6.0, "morning": 8.75, "day": 13.0, "golden": 17.75, "sunset": 19.5, "night": 0.0}
const CYCLE_SECONDS := 120.0
var mode := "local"
var start_time := 0.0
var hour := -1.0
var next_read := 0
var revision := 0
var phase := Vector4.ZERO
var orbit := Vector4.ZERO
var light_color := Color.WHITE
var energy := 0.0
var elevation := 0.0
var yaw := 0.0
var ambient := Color.WHITE
var fog := Color.WHITE
var fog_start := 0.0
var fog_end := 0.0
## How deep shadows are. The moon's stay open enough to see who stands in them.
var shade := 1.0


func select(value: String, seconds: float) -> void:
	if value not in MODES or (value == mode and revision > 0):
		return
	mode = value
	start_time = seconds
	next_read = 0
	update(seconds)


func update(seconds: float) -> void:
	match mode:
		"local":
			# Re-read the local clock after sleep, DST or a manual time change.
			var now := Time.get_ticks_msec()
			if now < next_read:
				return
			next_read = now + 1000
			var wall := Time.get_time_dict_from_system(false)
			sample(wall.hour + wall.minute / 60.0 + wall.second / 3600.0)
		"fast":
			sample(5.0 + (seconds - start_time) * 24.0 / CYCLE_SECONDS)
		_:
			sample(HOURS[mode])


func sample(hours: float) -> void:
	var h := fposmod(hours, 24.0)
	if h == hour:
		return
	hour = h
	revision += 1
	var daylight := smoothstep(4.95, 7.1, h) * (1.0 - smoothstep(18.9, 21.1, h))
	var dawn := smoothstep(4.95, 6.25, h) * (1.0 - smoothstep(6.25, 10.9, h))
	var dusk := smoothstep(16.0, 19.25, h) * (1.0 - smoothstep(19.25, 21.0, h))
	var mist := smoothstep(4.65, 5.85, h) * (1.0 - smoothstep(6.25, 8.15, h))
	phase = Vector4(daylight, dawn, dusk, mist)
	shade = lerpf(0.50, 1.0, daylight)

	# One shadow caster. Its energy reaches zero during each handover.
	var solar := h >= 5.5 and h < 20.5
	var progress := (h - 5.5) / 15.0 if solar else fposmod(h - 20.5, 24.0) / 9.0
	var arc := sin(progress * PI)
	var side := -cos(progress * PI)
	var strength := smoothstep(0.0, 0.17, arc)
	orbit = Vector4(side, arc, 1.0 if solar else 0.0, strength)
	elevation = lerpf(9.0 if solar else 10.0, 61.0 if solar else 36.0, pow(arc, 1.35 + (1.0 * (dawn + dusk) if solar else 0.0)))
	yaw = -164.0 + 328.0 * progress if solar else 161.0 + 6.0 * progress
	# Late in the day it stays low over the right shoulder for a while and gilds the cliff.
	yaw -= 42.0 * smoothstep(13.5, 17.2, h) * (1.0 - smoothstep(17.6, 20.4, h)) if solar else 0.0
	var warm := dawn + dusk
	if solar:
		light_color = Color("fff6dc").lerp(Color("ffb57e"), dawn).lerp(Color("ffa24f"), minf(1.0, dusk * 1.35))
		energy = strength * (0.49 + 0.33 * dawn + 0.78 * dusk)
	else:
		light_color = Color("90bdff")
		energy = strength * 0.56
	# Bright enough that the cliff and the firs keep their shapes in the moon's shadow.
	ambient = Color("475b97").lerp(Color("a2b6c6"), daylight)
	ambient = ambient.lerp(Color("ab91ae"), dawn * 0.74).lerp(Color("b98a86"), dusk * 0.88)
	fog = Color("253d67").lerp(Color("accfe0"), daylight)
	fog = fog.lerp(Color("efb2b5"), dawn).lerp(Color("fa947b"), dusk)
	fog_start = 37.0 - 8.0 * mist
	fog_end = 125.0 - 23.0 * mist - 19.0 * (1.0 - daylight)
	RenderingServer.global_shader_parameter_set("grove_phase", phase)
	RenderingServer.global_shader_parameter_set("grove_orbit", orbit)


func apply(sun: DirectionalLight3D, sky: Environment) -> void:
	sun.rotation_degrees = Vector3(-elevation, yaw, 0.0)
	sun.light_energy = energy
	sun.light_color = light_color
	sun.shadow_opacity = shade
	sun.shadow_blur = lerpf(2.6, 1.0, phase.x)
	sky.ambient_light_color = ambient
	sky.ambient_light_energy = 0.93
	sky.fog_light_color = fog
	sky.fog_depth_begin = fog_start
	sky.fog_depth_end = fog_end
	# Bright things bloom a little: the falls and the clouds by day, the low sun, and after dark the
	# moon on the water and the fireflies.
	var low := maxf(phase.y, phase.z)
	sky.glow_enabled = true
	sky.glow_intensity = lerpf(1.10, 0.62, phase.x) + 0.35 * low
	sky.glow_strength = 1.0
	sky.glow_bloom = lerpf(0.10, 0.035, phase.x) + 0.05 * low
	sky.glow_hdr_threshold = lerpf(0.52, 0.80, phase.x) - 0.08 * low
	sky.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	# Each aspect ratio has its own sky resource and framing.
	sky.sky.sky_material.set_shader_parameter("phase", phase)
	sky.sky.sky_material.set_shader_parameter("orbit", orbit)
