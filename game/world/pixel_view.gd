extends SubViewportContainer
## Shows the low-resolution world with square pixels of one whole size on any screen.
## It picks how many screen pixels make one world pixel, then sizes the world view to fill the window.
## The controls are drawn outside this view at full resolution, so their text stays sharp.

## Rows of world pixels to aim for. The real count lands close to this.
@export var target_rows := 270

@onready var view: SubViewport = $View


func _ready() -> void:
	get_window().size_changed.connect(fit)
	fit()


func fit() -> void:
	if get_window().size.x > 0 and get_window().size.y > 0:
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
	camera.fov = 2.0 * half_angle
	camera.rotation_degrees.x = -pitch
	var sky: ShaderMaterial = $View/World/Environment.environment.sky.sky_material
	sky.set_shader_parameter("high_sky", smoothstep(16.5, 21.0, half_angle))
	view.size = dimensions
	# The UI canvas can round each axis differently at odd sizes. Undo its
	# actual stretch on both axes so a world pixel stays exactly pixel × pixel.
	scale = Vector2.ONE * pixel / get_viewport().get_stretch_transform().get_scale()


## How many screen pixels wide one world pixel is.
static func pixel_size(screen: Vector2i, rows: int) -> int:
	var reference := minf(screen.y, screen.x / 1.5)
	return maxi(1, roundi(reference / rows))


## World pixels needed to cover the screen. Rounds up, so a partial pixel at the edge is cropped, not left blank.
static func view_size(screen: Vector2i, pixel: int) -> Vector2i:
	return Vector2i(ceili(float(screen.x) / pixel), ceili(float(screen.y) / pixel))
