extends RefCounted
## Grows a coat on a modeled animal. Locks of hair stand all over its skin and lie along the
## way real fur falls: back along the body and down the flanks. Each lock takes the color of the
## skin under it, dark at the root and pale at the tip, so the markings carry over into the fur.


## Returns the mesh with its hair. `many` is locks per square unit of the mesh's own scale, and
## `flow` is the way the hair lies there. Skin that `spares` says yes to, such as eyes and hooves,
## stays bare. Every lock also carries its shade in UV2.x, for shaders that paint the animal
## themselves. Those need `keeps`, so the vertex colors still say which part is which.
static func coat(skin: Mesh, many: float, length: float, width: float, flow: Vector3, seed_value: int, spares := Callable(), keeps := false) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var source := skin.surface_get_arrays(0)
	var points: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = source[Mesh.ARRAY_NORMAL]
	var paints: PackedColorArray = source[Mesh.ARRAY_COLOR] if source[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	var indices := PackedInt32Array()
	if source[Mesh.ARRAY_INDEX] != null:
		indices = source[Mesh.ARRAY_INDEX]
	else:
		for i in points.size():
			indices.append(i)
	var hair := SurfaceTool.new()
	hair.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in indices:
		hair.set_normal(normals[i])
		hair.set_color(paints[i] if not paints.is_empty() else Color.WHITE)
		hair.set_uv2(Vector2.ZERO)
		hair.add_vertex(points[i])
	var owed := 0.0
	for i in range(0, indices.size(), 3):
		var a := points[indices[i]]
		var b := points[indices[i + 1]]
		var c := points[indices[i + 2]]
		var face := (b - a).cross(c - a)
		owed += face.length() * 0.5 * many
		while owed >= 1.0:
			owed -= 1.0
			var u := rng.randf()
			var v := rng.randf()
			if u + v > 1.0:
				u = 1.0 - u
				v = 1.0 - v
			var root := a + (b - a) * u + (c - a) * v
			var paint := Color.WHITE
			if not paints.is_empty():
				paint = paints[indices[i]].lerp(paints[indices[i + 1]], u).lerp(paints[indices[i + 2]], v)
			if spares.is_valid() and spares.call(root, paint):
				continue
			var up := (normals[indices[i]] + normals[indices[i + 1]] + normals[indices[i + 2]]).normalized()
			# Hair leaves the skin at a slant and bends down along it.
			var lie := (flow - up * flow.dot(up))
			lie = (lie.normalized() if lie.length() > 0.05 else up.cross(Vector3.RIGHT).normalized())
			lie = (lie + 0.36 * Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))).normalized()
			var long := length * rng.randf_range(0.65, 1.25)
			var side := lie.cross(up).normalized() * width * rng.randf_range(0.7, 1.2)
			var bend := root + lie * long * 0.48 + up * long * 0.34
			var tip := root + lie * long + up * long * 0.26 + Vector3.DOWN * long * 0.12
			var tone := rng.randf_range(0.90, 1.10)
			var dark := Color(paint.r * 0.80 * tone, paint.g * 0.78 * tone, paint.b * 0.78 * tone)
			var pale := Color(minf(1.0, paint.r * 1.12 * tone + 0.02), minf(1.0, paint.g * 1.12 * tone + 0.02), minf(1.0, paint.b * 1.10 * tone + 0.015))
			var light := (up * 0.8 + lie * 0.2).normalized()
			for corner: Array in [[root - side, dark, -0.22], [root + side, dark, -0.22], [bend + side * 0.72, paint, 0.0],
					[root - side, dark, -0.22], [bend + side * 0.72, paint, 0.0], [bend - side * 0.72, paint, 0.0],
					[bend - side * 0.72, paint, 0.0], [bend + side * 0.72, paint, 0.0], [tip, pale, 0.20]]:
				hair.set_normal(light)
				hair.set_color(paint if keeps else corner[1])
				hair.set_uv2(Vector2(float(corner[2]) + tone - 1.0, 0.0))
				hair.add_vertex(corner[0])
	hair.index()
	var result := hair.commit()
	if skin.surface_get_material(0):
		result.surface_set_material(0, skin.surface_get_material(0))
	return result


## Two coats grown on the same skin, as one mesh. The skin itself is only kept once.
static func join(first: Mesh, second: Mesh, skin: Mesh) -> ArrayMesh:
	var both := SurfaceTool.new()
	both.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bare := skin.surface_get_arrays(0)
	var skipped: int = (bare[Mesh.ARRAY_INDEX] as PackedInt32Array).size() if bare[Mesh.ARRAY_INDEX] != null else (bare[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	for part: Mesh in [first, second]:
		var data := part.surface_get_arrays(0)
		var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		for k in range(skipped if part == second else 0, indices.size()):
			var i := indices[k]
			both.set_normal(data[Mesh.ARRAY_NORMAL][i])
			both.set_color(data[Mesh.ARRAY_COLOR][i])
			both.set_uv2(data[Mesh.ARRAY_TEX_UV2][i])
			both.add_vertex(data[Mesh.ARRAY_VERTEX][i])
	both.index()
	return both.commit()


## Hair for a model with a skeleton and a painted texture. Every lock hangs on the bones of the skin
## under it and takes its color from there. `long_at` gives its length at a point, 0 for bare skin.
## The shade of a lock goes into the vertex colors: 0.5 is the skin's own.
static func pelt(skin: Mesh, many: float, width: float, flow: Vector3, seed_value: int, long_at: Callable) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var source := skin.surface_get_arrays(0)
	var points: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = source[Mesh.ARRAY_NORMAL]
	var spread: PackedVector2Array = source[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array = source[Mesh.ARRAY_BONES]
	var pulls: PackedFloat32Array = source[Mesh.ARRAY_WEIGHTS]
	var indices: PackedInt32Array = source[Mesh.ARRAY_INDEX]
	var joints := bones.size() / points.size()
	var shades := PackedColorArray()
	shades.resize(points.size())
	shades.fill(Color(0.5, 0.5, 0.5))
	var skinned := indices.size()
	var owed := 0.0
	for i in range(0, skinned, 3):
		var a := points[indices[i]]
		var b := points[indices[i + 1]]
		var c := points[indices[i + 2]]
		owed += (b - a).cross(c - a).length() * 0.5 * many
		while owed >= 1.0:
			owed -= 1.0
			var u := rng.randf()
			var v := rng.randf()
			if u + v > 1.0:
				u = 1.0 - u
				v = 1.0 - v
			var root := a + (b - a) * u + (c - a) * v
			var long: float = long_at.call(root) * rng.randf_range(0.65, 1.25)
			if long <= 0.0:
				continue
			var nearest := indices[i + (1 if u > 0.5 else (2 if v > 0.5 else 0))]
			var up := (normals[indices[i]] + normals[indices[i + 1]] + normals[indices[i + 2]]).normalized()
			var lie := flow - up * flow.dot(up)
			lie = lie.normalized() if lie.length() > 0.05 else up.cross(Vector3.RIGHT).normalized()
			lie = (lie + 0.34 * Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))).normalized()
			var side := lie.cross(up).normalized() * width * rng.randf_range(0.7, 1.2)
			var bend := root + lie * long * 0.48 + up * long * 0.34
			var tip := root + lie * long + up * long * 0.26
			var tone := rng.randf_range(-0.07, 0.07)
			var first := points.size()
			for corner: Array in [[root - side, 0.26], [root + side, 0.26], [bend + side * 0.72, 0.50], [bend - side * 0.72, 0.50], [tip, 0.80]]:
				points.append(corner[0])
				normals.append((up * 0.8 + lie * 0.2).normalized())
				spread.append(spread[indices[i]] * (1.0 - u - v) + spread[indices[i + 1]] * u + spread[indices[i + 2]] * v)
				var shade: float = corner[1] + tone
				shades.append(Color(shade, shade, shade))
				for k in joints:
					bones.append(bones[nearest * joints + k])
					pulls.append(pulls[nearest * joints + k])
			for k: int in [0, 1, 2, 0, 2, 3, 3, 2, 4]:
				indices.append(first + k)
	var grown := []
	grown.resize(Mesh.ARRAY_MAX)
	grown[Mesh.ARRAY_VERTEX] = points
	grown[Mesh.ARRAY_NORMAL] = normals
	grown[Mesh.ARRAY_TEX_UV] = spread
	grown[Mesh.ARRAY_COLOR] = shades
	grown[Mesh.ARRAY_BONES] = bones
	grown[Mesh.ARRAY_WEIGHTS] = pulls
	grown[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, grown, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if joints == 8 else 0)
	return result
