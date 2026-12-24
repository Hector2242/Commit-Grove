extends SubViewport
## What the pond reflects. A second camera stands as far below the water as the real one stands
## above it, and lake.gdshader turns its picture upside down. The banks are built from single-sided
## ground, so from below it looks straight through them at the cliff, the firs and the animals.

## Things that sit on the water or are too small to show in it, such as grass.
const HIDDEN := 2
## Things only the mirror sees: a second, much smaller forest with just the firs that show in the pond.
const ONLY := 4
## The water, as world x and z, and the point it is always looked at from.
const WATER := Rect2(-13.5, -12.4, 19.8, 16.8)
const VIEWER := Vector3(0.0, 12.0, 30.65)
var eye := Camera3D.new()
var source: Camera3D
var sun: DirectionalLight3D
## The sun of the mirror image. It casts no shadows: nobody could make them out down there, and they
## would have to be drawn all over again for this picture.
var lamp := DirectionalLight3D.new()


func setup(camera: Camera3D, light: DirectionalLight3D) -> void:
	source = camera
	sun = light
	sun.layers = HIDDEN
	lamp.layers = ONLY
	lamp.shadow_enabled = false
	lamp.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(lamp)
	source.cull_mask &= ~ONLY
	add_child(eye)
	eye.cull_mask = 0xFFFFF & ~HIDDEN
	eye.current = true
	msaa_3d = Viewport.MSAA_DISABLED
	positional_shadow_atlas_size = 0
	gui_disable_input = true
	follow()


## Whether the pond can show something this tall that stands at `at`. The line from the viewer to its
## mirror image has to meet the water somewhere between its feet and its top.
static func could_show(at: Vector3, height: float, room := 0.5) -> bool:
	for k in 9:
		var up := maxf(0.0, at.y + height * k / 8.0)
		var share := VIEWER.y / (VIEWER.y + up)
		if WATER.grow(room).has_point(Vector2(at.x * share, lerpf(VIEWER.z, at.z, share))):
			return true
	return false


## Leaves an animal out of the mirror image for as long as it stands where the pond cannot show it.
static func include(body: Node3D, height: float) -> void:
	if not body.has_meta("mirrored"):
		var found := []
		for part: GeometryInstance3D in body.find_children("*", "GeometryInstance3D", true, false):
			if part.layers == 1:
				found.append(part)
		body.set_meta("mirrored", found)
		body.set_meta("in_pond", true)
	var shows := could_show(body.global_position, height, 2.2)
	if shows == body.get_meta("in_pond"):
		return
	body.set_meta("in_pond", shows)
	for part: GeometryInstance3D in body.get_meta("mirrored"):
		part.layers = 1 if shows else HIDDEN


func _process(_delta: float) -> void:
	follow()


func follow() -> void:
	var view := source.get_viewport()
	var wanted := Vector2i((Vector2((view as SubViewport).size if view is SubViewport else view.get_visible_rect().size) * 0.5).ceil())
	if size != wanted and wanted.x > 1 and wanted.y > 1:
		size = wanted
	var place := source.global_position
	eye.global_position = Vector3(place.x, -place.y, place.z)
	eye.rotation = Vector3(-source.rotation.x, source.rotation.y, 0.0)
	eye.fov = source.fov
	eye.near = source.near
	eye.far = source.far
	lamp.global_basis = sun.global_basis
	lamp.light_color = sun.light_color
	# A little less of it stands in for the shade that is missing.
	lamp.light_energy = sun.light_energy * 0.86
