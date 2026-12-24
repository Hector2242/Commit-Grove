extends RefCounted
## Grows a pair of antlers: a main beam that sweeps back, out and up, and tines that leave it and
## bend toward the sky. Every one is round, thick where it starts and pointed where it ends.
## Lengths are in the units of the deer's model, whose head is at (0, 3.9, 1.9) and looks along +z.
const SIDES := 7

## Each branch is a list of points with a radius in w. The first is the beam.
const BUCK := [
	[Vector4(0.15, 3.93, 1.90, 0.068), Vector4(0.33, 4.24, 1.80, 0.059), Vector4(0.70, 4.58, 1.56, 0.055), Vector4(1.07, 4.98, 1.34, 0.046), Vector4(1.25, 5.40, 1.24, 0.033), Vector4(1.12, 5.78, 1.26, 0.008)],
	[Vector4(0.21, 4.06, 1.88, 0.044), Vector4(0.29, 4.26, 2.10, 0.036), Vector4(0.30, 4.66, 2.28, 0.008)],
	[Vector4(0.68, 4.56, 1.58, 0.046), Vector4(0.79, 4.80, 1.78, 0.036), Vector4(0.80, 5.24, 1.90, 0.008)],
	[Vector4(1.02, 4.92, 1.37, 0.040), Vector4(1.32, 5.12, 1.12, 0.031), Vector4(1.49, 5.50, 0.98, 0.008)],
]
const ELK := [
	[Vector4(0.15, 3.93, 1.90, 0.075), Vector4(0.37, 4.28, 1.70, 0.067), Vector4(0.75, 4.68, 1.34, 0.062), Vector4(1.15, 5.18, 1.02, 0.053), Vector4(1.32, 5.72, 0.84, 0.038), Vector4(1.19, 6.22, 0.86, 0.008)],
	[Vector4(0.20, 4.04, 1.86, 0.047), Vector4(0.30, 4.18, 2.14, 0.038), Vector4(0.32, 4.60, 2.42, 0.008)],
	[Vector4(0.36, 4.27, 1.71, 0.044), Vector4(0.47, 4.42, 1.98, 0.036), Vector4(0.53, 4.86, 2.20, 0.008)],
	[Vector4(0.75, 4.68, 1.34, 0.046), Vector4(0.89, 4.92, 1.58, 0.037), Vector4(0.93, 5.38, 1.72, 0.008)],
	[Vector4(1.13, 5.16, 1.03, 0.044), Vector4(1.36, 5.44, 1.26, 0.034), Vector4(1.28, 5.92, 1.36, 0.008)],
	[Vector4(1.29, 5.60, 0.88, 0.037), Vector4(1.51, 5.82, 0.66, 0.028), Vector4(1.56, 6.20, 0.54, 0.008)],
]
static var grown := {}


static func rack(elk: bool) -> ArrayMesh:
	if not grown.has(elk):
		var points := PackedVector3Array()
		var normals := PackedVector3Array()
		var colors := PackedColorArray()
		var corners := PackedInt32Array()
		var branches: Array = trimmed(ELK, Vector3(0.80, 0.87, 0.90)) if elk else trimmed(BUCK, Vector3(0.88, 0.96, 0.96))
		for side: float in [1.0, -1.0]:
			for i in branches.size():
				branch(branches[i], side, i == 0, points, normals, colors, corners)
		var shape := []
		shape.resize(Mesh.ARRAY_MAX)
		shape[Mesh.ARRAY_VERTEX] = points
		shape[Mesh.ARRAY_NORMAL] = normals
		shape[Mesh.ARRAY_COLOR] = colors
		shape[Mesh.ARRAY_INDEX] = corners
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, shape)
		grown[elk] = mesh
	return grown[elk]


## The same branches, narrower or lower, measured from the brow.
static func trimmed(branches: Array, by: Vector3) -> Array:
	const BROW := Vector3(0.15, 3.93, 1.90)
	return branches.map(func(stops: Array) -> Array:
		return stops.map(func(stop: Vector4) -> Vector4:
			var at := BROW + (Vector3(stop.x, stop.y, stop.z) - BROW) * by
			return Vector4(at.x, at.y, at.z, stop.w)))


static func branch(stops: Array, side: float, beam: bool, points: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, corners: PackedInt32Array) -> void:
	const STEPS := 5
	var line: Array[Vector4] = []
	for i in stops.size() - 1:
		var before: Vector4 = stops[maxi(i - 1, 0)]
		var after: Vector4 = stops[mini(i + 2, stops.size() - 1)]
		for k in STEPS:
			line.append(stops[i].cubic_interpolate(stops[i + 1], before, after, float(k) / STEPS))
	line.append(stops[-1])
	var first := points.size()
	for i in line.size():
		var here := line[i]
		var way := line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]
		var axis := Vector3(way.x * side, way.y, way.z).normalized()
		var u := axis.cross(Vector3.RIGHT).normalized()
		var v := axis.cross(u)
		var along := float(i) / (line.size() - 1)
		# The burr where it leaves the skull is knobbly and dark. The tips are rubbed pale.
		var thick := here.w * (1.28 if beam and i == 0 else 1.0)
		for k in SIDES:
			var out := cos(TAU * k / SIDES) * u + sin(TAU * k / SIDES) * v
			points.append(Vector3(here.x * side, here.y, here.z) + out * thick)
			normals.append(out)
			colors.append(Color(clampf(lerpf(0.0 if beam else 0.25, 1.0, along * along), 0.0, 1.0), 0.5, 0.5, 1.0))
	for i in line.size() - 1:
		for k in SIDES:
			var a := first + i * SIDES + k
			var b := first + i * SIDES + (k + 1) % SIDES
			corners.append_array([a, b, b + SIDES, a, b + SIDES, a + SIDES] if side > 0.0 else [a, b + SIDES, b, a, a + SIDES, b + SIDES])
