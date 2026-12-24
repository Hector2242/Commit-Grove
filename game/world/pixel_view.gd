extends SubViewportContainer
## Shows the low-resolution world with square pixels of one whole size on any screen.
## It picks how many screen pixels make one world pixel, then sizes the world view to fill the window.
## The controls are drawn outside this view at full resolution, so their text stays sharp.

## Rows of world pixels to aim for. The real count lands close to this.
@export var target_rows := 360
var display_size := Vector2i.ZERO

@onready var view: SubViewport = $View


func _ready() -> void:
	# Desktop tiles use explicit monitor bounds, independent of window resizes.
	if display_size == Vector2i.ZERO:
		get_window().size_changed.connect(fit)
	var grade := ShaderMaterial.new()
	grade.shader = preload("res://world/grade.gdshader")
	material = grade
	fit()


## Lays the last picture over the view and lets it melt away. Waves and grass start a new pattern
## when their clock starts over, and nobody should see that happen.
func dissolve() -> void:
	melt(self, view, material)


## The same for any other tile that shows this view.
static func melt(tile: Control, shown: SubViewport, look: Material) -> void:
	if DisplayServer.get_name() == "headless" or not tile.is_visible_in_tree():
		return
	var last := TextureRect.new()
	last.texture = ImageTexture.create_from_image(shown.get_texture().get_image())
	last.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	last.mouse_filter = Control.MOUSE_FILTER_IGNORE
	last.material = look.duplicate()
	tile.add_child(last)
	if tile is TextureRect:
		last.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		last.size = tile.size
	var fading := tile.create_tween()
	fading.tween_method(func(share: float) -> void: last.material.set_shader_parameter("fade", share), 1.0, 0.0, 2.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fading.tween_callback(last.queue_free)


func fit() -> void:
	if display_size != Vector2i.ZERO:
		fit_to(display_size)
	elif get_window().size.x > 0 and get_window().size.y > 0:
		fit_to(get_window().size)


## Sizes the world view as if the window were `screen` pixels large.
func fit_to(screen: Vector2i) -> void:
	var pixel := pixel_size(screen, target_rows)
	var dimensions := view_size(screen, pixel)
	# Widescreens reveal the adjoining woods. On narrow displays widen the
	# vertical lens and raise the horizon to fit both banks and the cliff.
	var aspect := float(dimensions.x) / dimensions.y
	var half_angle := clampf(rad_to_deg(atan(0.443 / aspect)), 16.5, 75.0)
	var pitch := minf(17.5 - 0.62 * (half_angle - 16.5), 42.0 - half_angle)
	var camera: Camera3D = $View/World/Camera
	# Tilt slightly toward the ridge without changing the design grid or sprite sizes.
	var rise := 3.94 * (1.0 - smoothstep(16.5, 26.5, half_angle))
	camera.fov = 2.0 * half_angle
	camera.rotation_degrees.x = -pitch + rise
	var sky: ShaderMaterial = $View/World/Environment.environment.sky.sky_material
	sky.set_shader_parameter("high_sky", smoothstep(16.5, 21.0, half_angle))
	view.size = dimensions
	# The UI canvas can round each axis differently at odd sizes. Undo its
	# actual stretch on both axes so a world pixel stays exactly pixel × pixel.
	scale = Vector2.ONE * pixel / get_viewport().get_stretch_transform().get_scale()


## Project the same design grid as a 270-row, 33 degree camera. This also
## follows the wider vertical lens on portrait displays.
static func detail_scale(camera: Camera3D) -> float:
	var height := camera.get_viewport().get_visible_rect().size.y
	return height / 270.0 * tan(deg_to_rad(16.5)) / tan(deg_to_rad(camera.fov * 0.5))


## How many screen pixels wide one world pixel is.
static func pixel_size(screen: Vector2i, rows: int) -> int:
	if rows <= 0:
		return 1 # Native resolution.
	var reference := minf(screen.y, screen.x / 1.5)
	return maxi(1, roundi(reference / rows))


## World pixels needed to cover the screen. Rounds up, so a partial pixel at the edge is cropped, not left blank.
static func view_size(screen: Vector2i, pixel: int) -> Vector2i:
	return Vector2i(ceili(float(screen.x) / pixel), ceili(float(screen.y) / pixel))
