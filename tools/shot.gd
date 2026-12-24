extends SceneTree
# Takes the environment menu's pictures: assets/previews/<map number>.jpg. Needs a display, so not --headless.
# Run: godot --resolution 1920x1080 -s tools/shot.gd

const VIEWS := {  # camera position, what it looks at, field of view
	beach = [Vector3(-15, 2.2, -10), Vector3(5.5, 2.7, -25), 34.0],
	backyard = [Vector3(4, 2.4, 8), Vector3(-18.5, 2.9, -8), 36.0],
	gym = [Vector3(-13, 3.4, 9), Vector3(11, 3.6, -12), 42.0],
	training = [Vector3(3.3, 2.1, 4.3), Vector3(0, 0.1, 0), 42.0],
}


func _initialize() -> void:
	RenderingServer.render_loop_enabled = false
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	while game.home.loading.visible:
		await process_frame
	game.process_mode = Node.PROCESS_MODE_DISABLED
	root.canvas_cull_mask = 0  # no menus
	for p in game.players:
		p.vis.visible = false
		p.visible = false
	game.ball.visible = false
	game.ball.shadow.visible = false
	game.get_node("Aim").visible = false
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	DirAccess.make_dir_recursive_absolute("res://assets/previews")
	for m in range(-2, game.Art.MAPS.size()):
		game.set_map(m)
		var view: Array = VIEWS[game.Art.MAPS[m].place if m >= 0 else "training"]
		cam.look_at_from_position(view[0], view[1])
		cam.fov = view[2]
		RenderingServer.render_loop_enabled = true
		for f in 4:
			await process_frame
		RenderingServer.render_loop_enabled = false
		var picture := root.get_texture().get_image()
		picture.resize(960, 540, Image.INTERPOLATE_LANCZOS)
		picture.save_jpg("res://assets/previews/%d.jpg" % m, 0.92)
	quit()
