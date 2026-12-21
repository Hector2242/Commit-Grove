extends SceneTree
## Run with tools/record_clip.ps1. Each hold ends on an actual rendered frame.
## The same script runs on the baseline and on the new project.
const Practice := preload("res://practice.gd")
const FPS := 30
const CLIPS := {
	"compare": {"day": 58, "holds": [2, 5, 5]},
	"single": {"day": 4, "holds": [1, 5]},
	"late": {"day": 184, "holds": [1, 5, 3]},
	"wildlife": {"day": 200, "holds": [42]},
}


# Let the main scene restore the first day quietly, without a catch-up animation.
class ClipStore extends "res://save_store.gd":
	var start_day: int

	func restore() -> Grove:
		var initial := Grove.new()
		Practice.advance(initial, start_day)
		return initial


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not CLIPS.has(args[0]) or args.size() != (2 if args[0] == "wildlife" else 1):
		push_error("Expected compare, single, late or wildlife.")
		quit(1)
		return
	var clip: Dictionary = CLIPS[args[0]]
	seed(6271)
	var lab = load("res://main.tscn").instantiate()
	if args[0] == "wildlife":
		lab.visitors.session_seed = 0
	var store := ClipStore.new("user://clip-%d" % Time.get_ticks_usec())
	store.start_day = clip.day
	lab.store = store
	root.add_child(lab)
	lab.set_process_unhandled_key_input(false)
	for child in lab.get_children():
		if child != lab.landscape and (child is Control or child is CanvasLayer):
			child.hide()
	# Movie Maker always uses the project's base size. For the full HD
	# wildlife clip, record the native pixel viewport and scale at encoding.
	var native := args[0] == "wildlife"
	if native:
		lab.landscape.fit_to(Vector2i(1920, 1080))
	else:
		lab.landscape.fit()
	# Discard one second for the viewport and shaders to settle, on both builds.
	for frame in FPS:
		await RenderingServer.frame_post_draw
	for index in clip.holds.size():
		if index > 0:
			lab.advance(1)
		if lab.grove.active_days() != clip.day + index:
			push_error("Clip did not advance to the requested day.")
			quit(1)
			return
		print("CLIP day=%d tree=%s hold=%ds" % [lab.grove.active_days(), lab.grove.species, clip.holds[index]])
		for frame in clip.holds[index] * FPS:
			await RenderingServer.frame_post_draw
			if native:
				var image: Image = lab.landscape.view.get_texture().get_image()
				if image.save_png(args[1].path_join("frame%06d.png" % frame)) != OK:
					push_error("Could not save frame %d." % frame)
					quit(1)
					return
	for index in 2:
		if FileAccess.file_exists(store.slot(index)):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(store.slot(index)))
	print("CLIP complete")
	quit()
