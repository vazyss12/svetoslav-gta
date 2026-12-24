extends SceneTree
# Скриншоты заправки в центре карты (оконный режим, НЕ headless).
# Запуск: Godot --path <проект> -s res://tools/shot_gas.gd
# Скриншоты: res://tools/shots/gas_station*.png, gas_panel.png
# Камера ставится вручную прямо перед захватом (мировая камера перезаписывает
# свой расчёт каждый кадр, поэтому выставляем позицию в idle-фазе перед рендером).

func _init() -> void:
	var dir := ProjectSettings.globalize_path("res://tools/shots")
	DirAccess.make_dir_recursive_absolute(dir)
	root.size = Vector2i(1280, 720)

	# Ждём первый кадр: автозагрузки (GameState) регистрируются после _init
	for i in 3:
		await process_frame

	var packed := load("res://scenes/world.tscn") as PackedScene
	var world = packed.instantiate()
	root.add_child(world)
	for i in 30:
		await process_frame

	# Машина на позиции эвакуации у заправки (как после "Tow to gas")
	world.car.global_position = Vector3(0, 0.5, 6.5)
	world.car.rotation = Vector3(0, -PI / 2.0, 0)
	world.car.linear_velocity = Vector3.ZERO
	world.car.angular_velocity = Vector3.ZERO
	world.car.reset_fuel_tracking()
	for i in 10:
		await process_frame

	# Игрок пешком у заправки (подсказка "Refuel car (E)")
	world._exit_car()
	world.player.global_position = Vector3(2.0, 0.15, 4.5)
	for i in 10:
		await process_frame

	# --- 1) Общий вид: островок, машина, игрок ---
	await _shot_at(world, Vector3(-6.5, 5.4, 13.5), Vector3(0, 1.3, 1.5), "gas_station")

	# --- 2) Крупный план колонок и островка ---
	await _shot_at(world, Vector3(4.5, 3.2, 8.5), Vector3(0, 1.2, 0.5), "gas_station_close")

	# --- 3) Панель заправки ---
	world._open_gas()
	for i in 5:
		await process_frame
	await _shot_at(world, Vector3(-6.5, 5.4, 13.5), Vector3(0, 1.3, 1.5), "gas_panel")
	quit(0)

func _shot_at(world, cam_pos: Vector3, cam_target: Vector3, shot_name: String) -> void:
	world.camera.global_position = cam_pos
	world.camera.look_at(cam_target, Vector3.UP)
	await RenderingServer.frame_post_draw
	var img: Image = world.camera.get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://tools/shots/%s.png" % shot_name))
	print("SHOT ", shot_name)
