extends SceneTree
## Opens the main scene, waits, saves a PNG and quits. Needs a window (no --headless).
## Run: godot --path . -s tools/screenshot.gd -- /absolute/path/shot.png [seconds] [command...]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://shot.png"
	var wait := float(args[1]) if args.size() > 1 else 2.0
	change_scene_to_file("res://scenes/main.tscn")
	await create_timer(wait).timeout
	var terminal := current_scene.get_node_or_null("Terminal") as TerminalScreen
	if terminal and args.size() > 2:
		for cmd in args.slice(2):
			terminal.execute(cmd)
		await process_frame
		await process_frame
	root.get_texture().get_image().save_png(out)
	quit()
