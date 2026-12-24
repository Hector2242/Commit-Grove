extends MultiMeshInstance3D
## Reeds and cattails where the bank is too steep for anybody to come down and drink.
## Stands are given as a compass bearing from the middle of the pond, in degrees, and a share of clumps.
const MIDDLE := Vector2(-1.4, -1.8)
const STANDS := [[334.0, 374.0, 26], [181.0, 199.0, 9], [212.0, 224.0, 7]]


func plant(terrain: Node) -> void:
	name = "Reeds"
	var rng := RandomNumberGenerator.new()
	rng.seed = 912
	var stands: Array[Transform3D] = []
	for stand: Array in STANDS:
		for i in int(stand[2]):
			var bearing := deg_to_rad(lerpf(stand[0], stand[1], (i + rng.randf()) / float(stand[2])))
			var out := Vector2.from_angle(bearing)
			var reach := 1.0
			while reach < 16.0 and terrain.height_at(MIDDLE.x + out.x * reach, MIDDLE.y + out.y * reach) < 0.0:
				reach += 0.05
			var spot := MIDDLE + out * (reach + rng.randf_range(-0.55, 0.22))
			var ground: float = terrain.height_at(spot.x, spot.y)
			if ground < -0.75 or ground > 0.6:
				continue
			var size := rng.randf_range(0.78, 1.22)
			stands.append(Transform3D(Basis(Vector3.UP, rng.randf_range(-0.9, 0.9)).scaled(Vector3(size, size * rng.randf_range(0.85, 1.15), size)), Vector3(spot.x, maxf(ground, -0.45), spot.y)))
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	# Without instance colors the compatibility renderer also drops the mesh's own.
	multimesh.use_colors = true
	multimesh.mesh = clump(rng)
	multimesh.instance_count = stands.size()
	for i in stands.size():
		multimesh.set_instance_transform(i, stands[i])
		multimesh.set_instance_color(i, Color.WHITE)
		multimesh.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf()))
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://world/plants/reed.gdshader")
	material_override = paint
	extra_cull_margin = 0.8


## Seven long blades and two cattails from one foot.
func clump(rng: RandomNumberGenerator) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 7:
		var own := rng.randf()
		var foot := Vector3(rng.randf_range(-0.22, 0.22), 0.0, rng.randf_range(-0.14, 0.14))
		var tall := rng.randf_range(0.95, 1.55)
		var bow := Vector3(rng.randf_range(-0.34, 0.34), 0.0, rng.randf_range(-0.10, 0.16))
		var wide := Vector3(rng.randf_range(0.022, 0.032), 0.0, 0.0)
		var green := Color("3f7a35").lerp(Color("8fae49"), rng.randf())
		var last_left := foot - wide
		var last_right := foot + wide
		for k in range(1, 5):
			var share := k / 4.0
			var middle := foot + Vector3.UP * tall * (share - 0.12 * share * share * bow.length() * 3.0) + bow * share * share
			var half := wide * (1.0 - share * share)
			var near := share - 0.25
			for corner: Array in [[last_left, near], [last_right, near], [middle + half, share], [last_left, near], [middle + half, share], [middle - half, share]]:
				surface.set_uv(Vector2(own, corner[1]))
				surface.set_color(green.lerp(Color("c9bd72"), smoothstep(0.55, 1.0, float(corner[1])) * 0.6))
				surface.add_vertex(corner[0])
			last_left = middle - half
			last_right = middle + half
	for i in 2:
		var own := rng.randf()
		var foot := Vector3(rng.randf_range(-0.16, 0.16), 0.0, rng.randf_range(-0.08, 0.08))
		var tall := rng.randf_range(1.15, 1.60)
		var top := foot + Vector3(rng.randf_range(-0.10, 0.10), tall, 0.0)
		stalk(surface, foot, top, 0.011, 0.008, Color("7f9a45"), own, 0.0, 1.0)
		stalk(surface, top.lerp(foot, 0.21), top.lerp(foot, 0.055), 0.036, 0.033, Color("5f3a22"), own, 0.79, 0.945)
	return surface.commit()


func stalk(surface: SurfaceTool, a: Vector3, b: Vector3, r: float, tip: float, paint: Color, own: float, from: float, to: float) -> void:
	for k in 5:
		var one := Vector3(cos(TAU * k / 5.0), 0.0, sin(TAU * k / 5.0))
		var two := Vector3(cos(TAU * (k + 1) / 5.0), 0.0, sin(TAU * (k + 1) / 5.0))
		for corner: Array in [[a + one * r, from], [a + two * r, from], [b + two * tip, to], [a + one * r, from], [b + two * tip, to], [b + one * tip, to],
				[b + one * tip, to], [b + two * tip, to], [b + Vector3.UP * tip, to]]:
			surface.set_uv(Vector2(own, corner[1]))
			surface.set_color(paint.lightened(0.16 * maxf(0.0, one.x)))
			surface.add_vertex(corner[0])
