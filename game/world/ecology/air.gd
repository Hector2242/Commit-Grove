extends Node3D
## Everything the air carries: rain and where it lands, snow, mist, sunbeams, pollen, seeds and
## falling leaves. Each kind is one draw call, and the graphics card moves it on every frame from
## the shared world clock. Nothing here loops: see dice.gdshaderinc.
const DROPS := 2600
const FLAKES := 2200
const CHAFF := 560

var layers := {}
var rain: ShaderMaterial
var splashes: ShaderMaterial
var curtains: ShaderMaterial
var rehearsal := {}
var snow: ShaderMaterial
var pollen: ShaderMaterial
var seeds: ShaderMaterial
var leaves: ShaderMaterial
var chaff: ShaderMaterial
var spray: ShaderMaterial
var mist: ShaderMaterial
var rainbow: ShaderMaterial


func setup(terrain: Node) -> void:
	rain = add("Rain", preload("res://world/ecology/rain.gdshader"), DROPS)
	splashes = add("RainSplashes", preload("res://world/ecology/rain.gdshader"), DROPS)
	splashes.set_shader_parameter("landed", true)
	curtains = add("RainVeils", preload("res://world/ecology/veil.gdshader"), 3)
	snow = add("Snow", preload("res://world/ecology/snow.gdshader"), FLAKES)
	pollen = add("Pollen", preload("res://world/ecology/drift.gdshader"), 150)
	seeds = add("Seeds", preload("res://world/ecology/drift.gdshader"), 16)
	seeds.set_shader_parameter("kind", 1)
	leaves = add("Leaves", preload("res://world/ecology/drift.gdshader"), 90)
	leaves.set_shader_parameter("kind", 2)
	chaff = add("Chaff", preload("res://world/ecology/drift.gdshader"), CHAFF)
	chaff.set_shader_parameter("kind", 3)
	spray = add("Spray", preload("res://world/ecology/mist.gdshader"), 30)
	mist = add("Mist", preload("res://world/ecology/mist.gdshader"), 16)
	mist.set_shader_parameter("sheets", true)
	var bow := MeshInstance3D.new()
	bow.name = "Rainbow"
	var pane := QuadMesh.new()
	pane.size = Vector2(6.4, 6.4)
	bow.mesh = pane
	rainbow = ShaderMaterial.new()
	rainbow.shader = preload("res://world/water/rainbow.gdshader")
	rainbow.render_priority = 3
	bow.material_override = rainbow
	bow.position = Vector3(-8.35, 0.1, -10.9)
	bow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bow.layers = preload("res://world/water/mirror.gd").HIDDEN
	add_child(bow)
	layers["Rainbow"] = bow
	for material: ShaderMaterial in [rain, splashes, pollen, seeds, leaves, chaff]:
		material.set_shader_parameter("ground_height", terrain.height_texture)
		material.set_shader_parameter("ground_area", terrain.area_vector())
	add_shafts()


func add(kind: String, shader: Shader, count: int) -> ShaderMaterial:
	var square := QuadMesh.new()
	var field := MultiMesh.new()
	field.transform_format = MultiMesh.TRANSFORM_3D
	field.mesh = square
	field.instance_count = count
	for i in count:
		field.set_instance_transform(i, Transform3D.IDENTITY)
	var paint := ShaderMaterial.new()
	paint.shader = shader
	paint.render_priority = 3
	var layer := MultiMeshInstance3D.new()
	layer.name = kind
	layer.multimesh = field
	layer.material_override = paint
	layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layer.custom_aabb = AABB(Vector3(-60.0, -2.0, -60.0), Vector3(120.0, 40.0, 100.0))
	layer.layers = preload("res://world/water/mirror.gd").HIDDEN
	add_child(layer)
	layers[kind] = layer
	return paint


## Beams stand in the clearing between the firs and over the pond, each at its own depth.
func add_shafts() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var field := MultiMesh.new()
	field.transform_format = MultiMesh.TRANSFORM_3D
	field.use_custom_data = true
	field.mesh = QuadMesh.new()
	field.instance_count = 11
	for i in field.instance_count:
		var foot := Vector3(lerpf(-7.0, 17.0, (i + rng.randf() * 0.7) / field.instance_count), -0.5, rng.randf_range(-19.0, -4.5))
		field.set_instance_transform(i, Transform3D(Basis(), foot))
		field.set_instance_custom_data(i, Color(rng.randf(), rng.randf_range(0.8, 2.5), rng.randf_range(13.0, 17.0)))
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://world/sky/shafts.gdshader")
	paint.render_priority = 2
	var layer := MultiMeshInstance3D.new()
	layer.name = "Shafts"
	layer.multimesh = field
	layer.material_override = paint
	layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layer.custom_aabb = AABB(Vector3(-60.0, -2.0, -60.0), Vector3(120.0, 40.0, 100.0))
	layer.layers = preload("res://world/water/mirror.gd").HIDDEN
	add_child(layer)
	layers["Shafts"] = layer


func show_weather(raining: float, snowing: float, gale: float, light: float, still: bool) -> void:
	for kind: String in ["Rain", "RainSplashes", "RainVeils"]:
		layers[kind].visible = raining > 0.01 and not still
	layers.Snow.visible = snowing > 0.01 and not still
	for kind: String in ["Pollen", "Seeds", "Leaves", "Chaff", "Spray", "Mist"]:
		layers[kind].visible = not still
	for material: ShaderMaterial in [rain, splashes, curtains]:
		material.set_shader_parameter("amount", raining)
		material.set_shader_parameter("gale", gale)
	snow.set_shader_parameter("amount", snowing)
	snow.set_shader_parameter("gale", gale)
	leaves.set_shader_parameter("amount", clampf(0.13 + 0.75 * gale, 0.0, 1.0) * (1.0 - 0.6 * raining) * (1.0 - snowing))
	# Wet grass lets go of nothing.
	chaff.set_shader_parameter("amount", clampf(0.72 + 0.28 * gale, 0.0, 1.0) * (1.0 - 0.85 * raining) * lerpf(0.30, 1.0, light))


## Shows everything the sky can throw at once, for the one hidden picture in which the graphics
## driver prepares it all. `on` false puts back whatever the weather really is.
func rehearse(on: bool) -> void:
	if on == not rehearsal.is_empty():
		return
	if on:
		for kind: String in layers:
			rehearsal[kind] = layers[kind].visible
			layers[kind].visible = true
	else:
		for kind: String in rehearsal:
			layers[kind].visible = rehearsal[kind]
		rehearsal.clear()


## The bow stands in the spray while the sun is high enough to reach it.
func show_rainbow(strength: float) -> void:
	layers.Rainbow.visible = strength > 0.01
	rainbow.set_shader_parameter("strength", strength)


## `damp` is 0 on a dry day and 1 at first light or just after rain.
func show_mist(damp: float) -> void:
	mist.set_shader_parameter("thickness", damp)
	layers.Mist.visible = layers.Spray.visible and damp > 0.02


## The crowns that can let leaves go, as world positions and radii.
func show_crowns(crowns: Array[Vector4], light: Vector3, dark: Vector3) -> void:
	var three := PackedVector4Array()
	for i in 3:
		three.append(crowns[i % crowns.size()] if not crowns.is_empty() else Vector4.ZERO)
	leaves.set_shader_parameter("crowns", three)
	for material: ShaderMaterial in [leaves, chaff]:
		material.set_shader_parameter("leaf_light", light)
		material.set_shader_parameter("leaf_dark", dark)
