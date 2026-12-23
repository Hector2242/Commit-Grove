extends MultiMeshInstance3D
## The lowest three lanterns share their positions and pulses with small
## shadowless lights. The rest of the swarm costs one instanced draw.
const CENTERS := [
	Vector2(-7.1, 5.7), Vector2(5.4, 5.9), Vector2(7.15, -4.4),
	Vector2(-1.4, -8.65), Vector2(-11.4, -6.6), Vector2(4.9, -18.0)]
const COUNT := 24
const GLOW := preload("res://world/sky/lantern.gdshader")
var lamps: Array[OmniLight3D] = []
var roots: Array[Vector3] = []
var last_time := -1.0
var last_strength := -1.0
var quiet := false
var positions := PackedVector3Array()
var offsets := PackedVector3Array()
var velocities := PackedVector3Array()
var goals := PackedVector3Array()
var rng := RandomNumberGenerator.new()
var approach := PackedVector3Array()
var crossing: Node3D
var startled := {}
var caught := {}
var earned := 0


func setup(terrain: Node) -> void:
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var face := QuadMesh.new()
	face.size = Vector2(0.74, 0.74)
	var paint := ShaderMaterial.new()
	paint.shader = GLOW
	face.material = paint
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = face
	multimesh.instance_count = COUNT
	positions.resize(COUNT)
	offsets.resize(COUNT)
	velocities.resize(COUNT)
	goals.resize(COUNT)
	approach.resize(CENTERS.size())
	rng.seed = 418
	for i in COUNT:
		var location: Vector2 = CENTERS[i % CENTERS.size()]
		if i >= CENTERS.size():
			location += Vector2(rng.randf_range(-2.35, 2.35), rng.randf_range(-1.1, 1.1))
		var height: float = terrain.height_at(location.x, location.y)
		var lift := 0.54 if i < 3 else rng.randf_range(0.67, 2.25)
		roots.append(Vector3(location.x, maxf(0.0, height) + lift, location.y))
		if i < 3:
			var lamp := OmniLight3D.new()
			lamp.light_color = Color("ffe75c")
			lamp.omni_range = 1.54
			lamp.omni_attenuation = 1.0
			lamp.shadow_enabled = false
			add_child(lamp)
			lamps.append(lamp)


# A close pass sends the targeted firefly scattering with its neighbors.
func scatter(index: int, seconds: float, captured: bool) -> void:
	if not quiet and not caught.has(index) and seconds - startled.get(index, -4.0) > 2.0:
		startled[index] = seconds
		if captured:
			caught[index] = seconds


# A firefly explores around its own patch. Nearby lights draw it in,
# but it turns away before the two points overlap.
func forage(i: int, dt: float) -> void:
	var p := offsets[i]
	if p.distance_squared_to(goals[i])<0.014:
		var neighbor := (i+CENTERS.size())%COUNT
		var delta := roots[neighbor]+offsets[neighbor]-roots[i]
		var goal := Vector3(rng.randf_range(-0.66,0.66),rng.randf_range(-0.19,0.25),rng.randf_range(-0.57,0.57))
		if not caught.has(neighbor):
			goal += (delta-p).limit_length(0.22)*(-1. if delta.distance_squared_to(p)<0.31 else 1.)
		goals[i] = goal
	var desired := (goals[i]-p).limit_length(0.34)*1.53
	velocities[i] = velocities[i].move_toward(desired,dt*1.18)
	offsets[i] += velocities[i]*dt


func illuminate(seconds: float, darkness: float) -> void:
	var strength := smoothstep(0.08, 0.83, darkness) * smoothstep(0.0, 12.0, earned)
	if seconds < last_time or strength <= 0.0 or quiet:
		startled.clear()
		caught.clear()
	if strength <= 0.0:
		visible = false
		return
	visible = true
	var t := 2.0 if quiet else seconds
	if t == last_time and strength == last_strength:
		return
	var dt := clampf(t-last_time,0.,0.12) if last_time>=0. and not quiet else 0.
	last_time = t
	last_strength = strength
	# Hooves approaching the two banks push the swarm out over the water.
	var left := Vector3.ZERO
	var right := Vector3.ZERO
	if not quiet and crossing and crossing.visible:
		var hoof := Vector2(crossing.position.x,crossing.position.z)
		left = Vector3(1.83,0.45,-1.46)*(1.-smoothstep(1.6,5.2,hoof.distance_to(CENTERS[0])))
		right = Vector3(-2.28,0.45,-1.62)*(1.-smoothstep(1.6,5.2,hoof.distance_to(CENTERS[1])))
	for i in COUNT:
		var phase := float(i) * 4.77
		var drift := t * (0.54 + 0.046 * (i % 8)) + phase
		var pulse := 0.5 + 0.5 * sin(t * (1.41 + 0.16 * (i % 7)) + phase + sin(drift))
		var glow := strength * (0.075 + 0.925 * smoothstep(0.18, 0.96, pulse))
		if dt>0.:
			forage(i,dt)
		var at := roots[i]+offsets[i]
		var cluster := i % CENTERS.size()
		if cluster < 2:
			at += left if cluster==0 else right
		if not quiet and startled.has(cluster):
			var age: float = seconds - startled[cluster]
			var delay := 0.0 if i == cluster else 0.07 + 0.03 * floorf(float(i) / CENTERS.size())
			var escape := smoothstep(delay, delay + 0.24, age) * (1.0 - smoothstep(0.47, 1.68, age))
			var alarm := 1.0 if i == cluster else 0.66
			at += escape * alarm * Vector3(0.88 * cos(phase), 0.58, 0.84 * sin(phase))
			# A short pulse reads as a disturbed cluster before it scatters.
			glow = maxf(glow,strength*smoothstep(delay,delay+0.09,age)*(1.-smoothstep(delay+0.12,delay+0.48,age)))
			glow *= 1.0 - escape * alarm * 0.80
			if age >= 1.68:
				startled.erase(cluster)
		if caught.has(i):
			# A new light drifts back from the edge after a successful catch.
			var since: float = seconds-caught[i]
			var refill := smoothstep(2.4,4.3,since)
			glow *= 1.-smoothstep(0.,0.07,since)+refill
			at.y += (1.-refill)*smoothstep(1.8,2.4,since)*0.72
			if since>=4.3:
				caught.erase(i)
		positions[i] = at
		if i==cluster:
			approach[i] = at
		if i < lamps.size():
			lamps[i].position = at
			lamps[i].light_energy = glow * 0.79
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
		multimesh.set_instance_color(i, Color(1.0, 1.0, 1.0, glow))
