extends SceneTree
## Same moving day-186 Oak, 480x270, only the world visible. No input or writes.
const Practice := preload("res://practice.gd")
const SAMPLES := 120


class SampleStore extends "res://save_store.gd":
	func restore() -> Grove:
		var data := Grove.new()
		data.species = "Oak"
		Practice.advance(data, 186)
		return data


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var lab = load("res://main.tscn").instantiate()
	lab.store = SampleStore.new("user://bench-%d" % Time.get_ticks_usec())
	root.add_child(lab)
	lab.set_process_unhandled_key_input(false)
	lab.panel.hide()
	lab.landscape.fit_to(Vector2i(1920, 1080))
	var view: RID = lab.landscape.view.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	for i in 45:
		await RenderingServer.frame_post_draw
	var cpu := []
	var gpu := []
	var calls := []
	var start := Time.get_ticks_usec()
	for i in SAMPLES:
		await RenderingServer.frame_post_draw
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(view))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(view))
		calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var wall := (Time.get_ticks_usec() - start) / 1000.0 / SAMPLES
	cpu.sort()
	gpu.sort()
	calls.sort()
	print("BENCH n=%d wall_ms=%.2f median_cpu_ms=%.3f median_gpu_ms=%.3f draws=%d static_mb=%.1f video_mb=%.1f" % [
		SAMPLES, wall, cpu[SAMPLES / 2], gpu[SAMPLES / 2], calls[SAMPLES / 2],
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	quit()
