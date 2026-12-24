extends MeshInstance3D
## The spring crosses the western hillside. Water, the bank height field,
## leap trajectories and the returning fry all use this same spline.
const POOLS := [
	Vector3(-10.72,0.022,-4.78), Vector3(-12.85,0.22,-5.13),
	Vector3(-14.32,0.86,-6.68), Vector3(-14.86,1.46,-8.74),
	Vector3(-16.91,2.18,-9.72), Vector3(-19.34,3.34,-9.33),
	Vector3(-21.72,4.91,-8.04), Vector3(-25.42,6.44,-8.63)]
const STEPS := 4
const SPANS := 7
const RADII := [1.23,0.87,0.96,0.77,1.11,0.93,0.76,0.08]
const LIPS := [0.62,0.53,0.59,0.48,0.60,0.41,0.67]


static func channel(i: int, u: float) -> Vector3:
	var a: Vector3 = POOLS[i]
	var b: Vector3 = POOLS[i+1]
	var before: Vector3 = POOLS[i-1] if i>0 else a+a-b
	var after: Vector3 = POOLS[i+2] if i+2<POOLS.size() else b+b-a
	var p := a.cubic_interpolate(b,before,after,u)
	var lip: float = LIPS[i]
	var grade := smoothstep(lip-0.21,lip+0.13,u)
	p.y = lerpf(a.y,b.y,0.16*u+0.84*grade)
	return p


static func width(i: int, u: float) -> float:
	var r := lerpf(RADII[i],RADII[i+1],smoothstep(0.,1.,u))
	return r*(1.-0.26*exp(-20.*pow(u-LIPS[i],2.)) + 0.048*sin(10.*(i+u)))


static func across(i: int, u: float) -> Vector3:
	var direction := channel(i,u+0.01)-channel(i,u-0.01)
	return Vector3(direction.z,0,-direction.x).normalized()


static func cut(terrain) -> void:
	# A graded gravel margin keeps the water embedded even where the
	# valley bends across the half-metre terrain grid.
	var step: Vector2 = terrain.AREA.size / Vector2(terrain.columns-1,terrain.rows-1)
	var samples := PackedVector3Array()
	var radii := PackedFloat32Array()
	for k in SPANS*20+1:
		var i := mini(k/20,SPANS-1)
		var u := k/20.-i
		samples.append(channel(i,u))
		radii.append(width(i,u))
	for row in terrain.rows:
		var z: float = terrain.AREA.position.y+row*step.y
		if z < -12.6 or z > -2.1:
			continue
		for col in terrain.columns:
			var x: float = terrain.AREA.position.x+col*step.x
			if x < -27.8 or x > -10.4:
				continue
			var best := 10.0
			var nearest := 0
			for k in samples.size():
				var dx := samples[k].x-x
				var dz := samples[k].z-z
				var d := dx*dx+dz*dz
				if d < best:
					nearest = k
					best = d
			var margin := sqrt(best)-radii[nearest]
			if margin>1.12 or nearest==0:
				continue
			var index: int = row*terrain.columns+col
			var existing: float = terrain.heights[index]
			var bed := samples[nearest].y-0.37+0.57*smoothstep(-0.39,0.23,margin)
			var blend := (1.-smoothstep(0.16,1.12,margin))*smoothstep(0.,9.,nearest)
			terrain.heights[index] = lerpf(existing,bed,blend)


## Boulders where the brook comes over the brow of the hill, as mesh, place, size and turn.
## On a 16:9 screen this is the first of it anyone sees.
const BROW := [["boulder_c",Vector2(-19.36,-7.98),0.70,0.7],["boulder_a",Vector2(-20.45,-9.75),1.35,2.1],
	["boulder_d",Vector2(-18.82,-7.72),0.38,1.4],["boulder_b",Vector2(-20.05,-8.05),0.52,0.2]]


func _ready() -> void:
	var stream := SurfaceTool.new()
	stream.begin(Mesh.PRIMITIVE_TRIANGLES)
	var banks := SurfaceTool.new()
	banks.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rocks := get_parent().get_node("Rocks")
	var ground = get_parent().terrain
	var rng := RandomNumberGenerator.new()
	rng.seed = 93
	for j in SPANS*24+1:
		var i := mini(j/24,SPANS-1)
		var u := j/24.-i
		var p := channel(i,u)
		var r := width(i,u)
		var sideways := across(i,u)
		var fall := 1.-smoothstep(0.04,0.21,absf(u-LIPS[i]))
		for side: float in [-1.,1.]:
			var edge := p + sideways*r*side
			stream.set_normal(Vector3.UP.lerp(Vector3.RIGHT,0.6*fall).normalized())
			stream.set_uv(Vector2(0.5+side*0.5,i+u))
			stream.set_color(Color(fall,1.-smoothstep(0.02,0.21,absf(u-LIPS[i]+0.17)),0.,1.))
			stream.add_vertex(edge)
			if j>9 and j<150 and rng.randf()<0.19:
				var s := rng.randf_range(0.17,0.68)
				var stone := edge+sideways*side*rng.randf_range(0.,0.34)
				stone.y = ground.height_at(stone.x,stone.z)-0.23*s
				var shape := Vector3(1.16,rng.randf_range(0.48,0.87),0.84)*s
				var basis_rock := Basis(Vector3.UP,rng.randf_range(-PI,PI)).scaled(shape)
				var key: String = ["boulder_a","boulder_b","boulder_c","boulder_d"][rng.randi()%4]
				banks.append_from(rocks.small[key],0,Transform3D(basis_rock,stone))
		if j>0:
			for index in [0,1,2,2,1,3]:
				stream.add_index(j*2-2+index)
	for boulder: Array in BROW:
		var spot: Vector2 = boulder[1]
		var bulk: float = boulder[2]
		banks.append_from(rocks.kit[boulder[0]],0,Transform3D(
			Basis(Vector3.UP,boulder[3]).scaled(Vector3(1.1,0.8,0.9)*bulk),
			Vector3(spot.x,ground.height_at(spot.x,spot.y)-0.2*bulk,spot.y)))
	mesh = stream.commit()
	var water := ShaderMaterial.new()
	water.shader = preload("res://world/ecology/brook.gdshader")
	material_override = water
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var stones := MeshInstance3D.new()
	stones.mesh = banks.commit()
	stones.material_override = rocks.material
	add_child(stones)
