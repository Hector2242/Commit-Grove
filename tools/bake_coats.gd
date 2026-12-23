extends SceneTree
## Rebuild both coat meshes after replacing a source GLB.
## From the project root run godot --headless --path game --script ../tools/bake_coats.gd
const ART := "res://art/wildlife/"
const DEER_SPACE := Basis(Vector3(100, 0, 0), Vector3(0, 0, -100), Vector3(0, 100, 0))
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	rng.seed = 13157
	for animal in ["bear", "deer"]:
		var scene: Node3D = load(ART + animal + ".glb").instantiate()
		var body: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
		var brush := SurfaceTool.new()
		brush.begin(Mesh.PRIMITIVE_TRIANGLES)
		if animal == "bear":
			comb(brush, body.mesh.surface_get_arrays(0), true, false)
		else:
			comb(brush, body.mesh.surface_get_arrays(1), false, false)
			comb(brush, body.mesh.surface_get_arrays(0), false, true)
		var coat := brush.commit()
		var path: String = ART + animal + "_coat.res"
		var err := ResourceSaver.save(coat, path, ResourceSaver.FLAG_COMPRESS)
		scene.free()
		if err != OK:
			push_error(error_string(err))
			quit(1)
			return
		print(path, " ", coat.surface_get_array_len(0) / 6, " guard hair cards")
	quit()


# Sample in the unposed mesh, weighting each triangle by area. The source
# deer is in centimetres with Z up. Brush both coats in the same axes.
func comb(brush: SurfaceTool, data: Array, bear: bool, bib: bool) -> void:
	var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var space := Basis.IDENTITY if bear else DEER_SPACE
	var inv := space.inverse()
	for i in range(0, indices.size(), 3):
		var ids := Vector3i(indices[i], indices[i + 1], indices[i + 2])
		var tri := Basis(space * points[ids.x], space * points[ids.y], space * points[ids.z])
		var area := 0.5 * (tri.y - tri.x).cross(tri.z - tri.x).length()
		var samples := floori(area * (4.15 if bear else 47.5) + rng.randf())
		for j in samples:
			var u := sqrt(rng.randf())
			var v := rng.randf()
			var bary := Vector3(1.0 - u, u * v, u * (1.0 - v))
			var p := tri * bary
			if bear:
				if p.y < 1.5 or p.z > 7.85 or (p.z > 6.36 and (p.y > 8.05 or absf(p.x) < 1.56)):
					continue
			elif p.y < 1.24 or p.y > 3.55 or p.z > 2.04 or (bib and p.y < 1.50):
				continue
			var normal := (space * (Basis(normals[ids.x], normals[ids.y], normals[ids.z]) * bary)).normalized()
			var color := Color(0.0, 1.0, 0.0)
			var uv := Vector2.ZERO
			if not bear:
				bind_root(brush, data, ids, bary)
				color = Color(0.0, 0.0, 0.0)
				for k in 3:
					color += data[Mesh.ARRAY_COLOR][ids[k]] * bary[k]
					if not bib:
						uv += data[Mesh.ARRAY_TEX_UV][ids[k]] * bary[k]
				if bib:
					uv = Vector2(p.z, p.y)
					color.r = 0.88
			lock(brush, inv, p, normal, color, uv, bear)


# Give the whole lock the blended skin weights at its root. This lets
# the tips follow the joint without stretching across the next bone.
func bind_root(brush: SurfaceTool, data: Array, ids: Vector3i, bary: Vector3) -> void:
	var influences := {}
	for corner in 3:
		for j in 4:
			var index := ids[corner] * 4 + j
			var b: int = data[Mesh.ARRAY_BONES][index]
			var amount: float = data[Mesh.ARRAY_WEIGHTS][index] * bary[corner]
			if amount > 0.0:
				influences[b] = influences.get(b, 0.0) + amount
	var sorted := influences.keys()
	sorted.sort_custom(func(a, b): return influences[a] > influences[b])
	var bones := PackedInt32Array([0, 0, 0, 0])
	var weights := PackedFloat32Array([0, 0, 0, 0])
	var total := 0.0
	for k in mini(4, sorted.size()):
		bones[k] = sorted[k]
		weights[k] = influences[sorted[k]]
		total += weights[k]
	for k in 4:
		weights[k] /= total
	brush.set_bones(bones)
	brush.set_weights(weights)


func lock(brush: SurfaceTool, inv: Basis, p: Vector3, n: Vector3, color: Color, uv: Vector2, bear: bool) -> void:
	var mantle := smoothstep(3.0, 6.8, p.y) if bear else smoothstep(1.4, 2.66, p.y)
	var collar := smoothstep(2.35, 5.2, p.z) if bear else smoothstep(0.78, 1.36, p.z)
	var flow := Vector3(0.22 * signf(p.x), -1, -0.12 - mantle * (1.32 - 1.1 * collar))
	var tangent := flow.slide(n).normalized()
	var side := n.cross(tangent)
	tangent = tangent.rotated(n, rng.randf_range(-0.22, 0.22))
	var scale := lerpf(0.55, 1.0, mantle) + collar * 0.23
	var length := (1.05 if bear else 0.183) * scale * rng.randf_range(0.65, 1.30)
	var width := length * rng.randf_range(0.23, 0.39 if bear else 0.34)
	var height := length * rng.randf_range(0.135, 0.32 if bear else 0.23)
	var root := p - n * length * 0.048
	var tip := p + tangent * length + height * n
	var tone := rng.randf()
	brush.set_normal((inv * n).normalized())
	brush.set_uv(uv)
	# UV2 spans one tuft. Blue holds its tint and alpha identifies the layer.
	color.b = tone
	color.a = 0.5
	brush.set_color(color)
	var left := inv * (root - side * width)
	var right := inv * (root + side * width)
	var end_left := inv * (tip - side * width * 0.64)
	var end_right := inv * (tip + side * width * 0.64)
	var corners := [left, right, end_left, end_right]
	for corner in [0, 1, 2, 2, 1, 3]:
		brush.set_uv2(Vector2(corner % 2, corner / 2))
		brush.add_vertex(corners[corner])
