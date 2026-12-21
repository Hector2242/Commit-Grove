extends MeshInstance3D
## A stream in the terrain's notch, then a ballistic arc over the lip.
## Each row has a shared left and right edge so the water cannot crack.
const STREAM := [
	# Height, distance in front of crest, half-width, sideways offset.
	Vector4(9.91, -8.6, 1.22, 0.19),
	Vector4(9.83, -5.2, 1.18, 0.18),
	Vector4(9.71, -3.0, 1.03, 0.09),
	Vector4(9.60, -1.6, 0.97, -0.05),
	Vector4(9.52, -0.6, 0.97, -0.06),
	Vector4(9.51, 0.0, 0.97, 0.0)
]


func _ready() -> void:
	var profile := STREAM.duplicate()
	for i in range(1, 26):
		var t := i / 25.0
		var half_width := 0.97 - 0.11 * sin(t * PI) + 0.19 * t * t
		profile.append(Vector4(9.51 - 9.49 * t * t, 3.48 * t, half_width, -0.09 * sin(t * PI)))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in profile.size():
		var row: Vector4 = profile[i]
		var phase := float(i - STREAM.size() + 1) / 25.0
		# Allow space for a few airborne drops either side of the impact.
		var margin := 0.60 * smoothstep(0.86, 0.94, phase)
		for side in [-margin, 1.0 + margin]:
			surface.set_uv(Vector2(side, phase))
			surface.set_normal(Vector3.FORWARD)
			surface.add_vertex(Vector3(row.w + (2 * side - 1) * row.z, row.x, row.y))
		if i:
			var right := i * 2 + 1
			for index in [right - 3, right - 2, right, right - 3, right, right - 1]:
				surface.add_index(index)
	mesh = surface.commit()
