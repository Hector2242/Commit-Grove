extends SceneTree
## Renders the main scene at fixed practice days into PNG files, using a throwaway save.
## tools/capture.ps1 runs this for you. To run it by hand from the project root:
##   godot --path game --script res://tools/capture.gd -- <out_dir> <day:Species,...> [hold_seconds] [rows] [show|hide]
## List the days in increasing order, because practice days only move forward.
## Each state saves world_<rows>_<state>.png, the world as a 1920x1080 screen shows it,
## and window_<state>.png, the whole window. The controls are hidden unless the last argument is "show".
const Grove := preload("res://grove.gd")
const SaveStore := preload("res://save_store.gd")
const PixelView := preload("res://world/pixel_view.gd")
const SCREEN := Vector2i(1920, 1080)
## The clock value for every shot, so the animated water looks the same in each capture.
const FROZEN_TIME := 12.0
## Milliseconds the world view took to render, one entry per frame since the last shot.
var render_cpu_ms: Array[float] = []
var render_gpu_ms: Array[float] = []
var world_view: RID


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir := args[0]
	var hold := float(args[2]) if args.size() > 2 else 0.0
	var rows := int(args[3]) if args.size() > 3 else 270
	var show_controls := args.size() > 4 and args[4] != "hide"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var lab = load("res://main.tscn").instantiate()
	lab.store = SaveStore.new("user://capture-%d" % Time.get_ticks_usec())
	root.add_child(lab)
	lab.set_process_unhandled_key_input(false)
	lab.landscape.target_rows = rows
	lab.panel.visible = show_controls
	world_view = lab.landscape.view.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(world_view, true)
	lab.world.paused = true
	lab.world.time = FROZEN_TIME
	for state in args[1].split(","):
		var parts := state.split(":")
		show_state(lab, int(parts[0]), parts[1])
		var shot := "day%03d_%s" % [int(parts[0]), parts[1].to_lower()]
		lab.landscape.fit_to(SCREEN)
		await wait_frames(10)
		render_cpu_ms.clear()
		render_gpu_ms.clear()
		await wait_frames(20)
		var image: Image = lab.landscape.view.get_texture().get_image()
		var pixel := PixelView.pixel_size(SCREEN, rows)
		image.resize(image.get_width() * pixel, image.get_height() * pixel, Image.INTERPOLATE_NEAREST)
		image.save_png("%s/world_%d_%s.png" % [out_dir, rows, shot])
		print("SHOT %s rows=%d %s" % [shot, rows, render_stats()])
		lab.landscape.fit()
		if args.size() > 4 and args[4] == "journal":
			lab.panel.open_journal()
		elif args.size() > 4 and args[4] == "source":
			lab.panel.open_source()
		await wait_frames(10)
		root.get_texture().get_image().save_png("%s/window_%s.png" % [out_dir, shot])
	if hold > 0.0:
		lab.landscape.fit_to(SCREEN)
		lab.world.paused = false
		print("HOLD")
		await create_timer(hold).timeout
	for i in 2:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(lab.store.slot(i)))
	quit()


func show_state(lab, day: int, species: String) -> void:
	var index := Grove.SPECIES.find(species)
	lab.picker.select(index)
	lab.change_species(index)
	if day > lab.grove.active_days():
		lab.advance(day - lab.grove.active_days())


func wait_frames(count: int) -> void:
	for i in count:
		await process_frame
		render_cpu_ms.append(RenderingServer.viewport_get_measured_render_time_cpu(world_view))
		render_gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(world_view))
	await RenderingServer.frame_post_draw


func render_stats() -> String:
	return "draw_calls=%d objects=%d primitives=%d nodes=%d world_cpu_ms=%.3f world_gpu_ms=%.3f static_mb=%.1f video_mb=%.1f" % [
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		average(render_cpu_ms), average(render_gpu_ms),
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0]


func average(values: Array[float]) -> float:
	var total := 0.0
	for value in values:
		total += value
	return total / maxf(1.0, values.size())
