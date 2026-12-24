extends SceneTree
# Какая кость даёт розовый "флаг"? Вращаем по одной кости и считаем розовые пиксели.

func _init() -> void:
	root.size = Vector2i(1280, 720)

	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.64, 0.72)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.5, 0.55)
	we.environment = env
	root.add_child(we)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, -25, 0)
	light.light_energy = 1.2
	root.add_child(light)

	var p = preload("res://scripts/player_character.gd").new()
	root.add_child(p)
	p.apply_skin("default")

	var cam := Camera3D.new()
	cam.current = true
	root.add_child(cam)

	for i in 8:
		await process_frame
	p.visible = true
	for i in 40:
		p._animate_skeleton(0.016, false, false)
		await process_frame

	cam.global_position = Vector3(2.2, 0.9, 0)
	cam.look_at(Vector3(0, 0.7, 0))

	var skel: Skeleton3D = p._skeleton
	var bidx: Dictionary = p._bone_idx
	var tests := [
		["none", []],
		["L_UpperArm", ["LeftUpperArm"]],
		["L_ForeArm", ["LeftForeArm"]],
		["L_UpLeg", ["LeftUpLeg"]],
		["Spine_Chest", ["Spine", "Chest"]],
		["both_arms", ["LeftUpperArm", "RightUpperArm"]],
	]
	for t in tests:
		# сброс всех поз в покой
		for i in skel.get_bone_count():
			skel.set_bone_pose_rotation(i, Quaternion.IDENTITY)
		for i in 40:
			p._animate_skeleton(0.016, false, false)
			await process_frame
		for bn in t[1]:
			var idx: int = bidx[bn]
			skel.set_bone_pose_rotation(idx, Quaternion(Vector3.RIGHT, 0.6))
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := cam.get_viewport().get_texture().get_image()
		var pink := 0
		for y in range(0, img.get_height(), 4):
			for x in range(0, img.get_width(), 4):
				var c := img.get_pixel(x, y)
				if c.r > 0.66 and c.r > (c.g + 0.14) and c.r > (c.b + 0.14):
					pink += 1
		print("POSE ", t[0], " pink=", pink)
		img.save_png(ProjectSettings.globalize_path("res://tools/shots/bone_%s.png" % t[0]))
	print("DONE")
	quit(0)
