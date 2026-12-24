extends SceneTree
# Проверка телепорта машины (RigidBody3D) и игрока при эвакуации.
# Запуск: Godot --headless --path <проект> -s res://tools/test_teleport.gd

func _init() -> void:
	# Ждём первый кадр: автозагрузки (GameState) регистрируются после _init
	for i in 3:
		await process_frame
	var world = load("res://scenes/world.tscn").instantiate()
	root.add_child(world)
	for i in 30:
		await process_frame
	var car = world.car

	print("A start      car=", car.global_position, " rot=", car.rotation,
		" in_car=", world.in_car, " freeze=", car.freeze)

	# 1) Простая установка позиции (как в скриншот-скрипте)
	car.global_position = Vector3(7.5, 0.5, 7.5)
	car.rotation = Vector3.ZERO
	print("B set       car=", car.global_position)
	for i in 30:
		await process_frame
	print("C after30   car=", car.global_position, " rot=", car.rotation)

	# 2) Установка после выхода/посадки в машину
	world._exit_car()
	for i in 5:
		await process_frame
	world._enter_car()
	car.global_position = Vector3(-7.5, 0.5, -7.5)
	car.rotation = Vector3.ZERO
	print("D set2      car=", car.global_position, " player=", world.player.global_position)
	for i in 30:
		await process_frame
	print("E after30-2 car=", car.global_position, " rot=", car.rotation)

	# 3) Настоящая эвакуация к заправке издалека
	world._tow_to_gas()
	print("F tow       car=", car.global_position,
		" player=", world.player.global_position, " in_car=", world.in_car)
	for i in 30:
		await process_frame
	print("G tow+30    car=", car.global_position,
		" player=", world.player.global_position,
		" gas_dist=", car.global_position.distance_to(world.gas_pos))
	quit(0)
