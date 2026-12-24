extends SceneTree
# Тест системы топлива (headless).
# Запуск: Godot --headless --path <проект> -s res://tools/test_fuel.gd

var fails := 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		print("TEST OK: ", msg)
	else:
		fails += 1
		print("TEST FAIL: ", msg)

func _init() -> void:
	# Ждём первый кадр: автозагрузки (GameState) регистрируются после _init,
	# иначе world.gd не скомпилируется при запуске через -s
	for i in 3:
		await process_frame
	var packed := load("res://scenes/world.tscn") as PackedScene
	if packed == null:
		print("TEST FAIL: world.tscn not found")
		print("RESULT: FAIL")
		quit(1)
		return
	var world = packed.instantiate()
	root.add_child(world)
	for i in 10:
		await process_frame

	var car = world.car

	# --- стартовое состояние ---
	_check(car.fuel == 20, "стартовое топливо = 20 (got %s)" % car.fuel)
	_check(world.gas_pos == Vector3.ZERO, "заправка в центре карты (got %s)" % world.gas_pos)
	_check(world.gas_panel != null, "панель заправки создана")
	_check(world.fuel_label != null, "HUD топлива создан")
	_check(world.fuel_label.text == "Fuel: 20/20", "HUD показывает 20/20 (got %s)" % world.fuel_label.text)
	var has_sign := false
	for c in world.get_children():
		if c is Label3D and (c as Label3D).text == "FUEL":
			has_sign = true
	_check(has_sign, "вывеска FUEL на месте")
	var has_marker := false
	for c in world.get_children():
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			if mi.mesh is CylinderMesh and absf((mi.mesh as CylinderMesh).top_radius - 2.0) < 0.01:
				has_marker = true
	_check(has_marker, "зелёный маркер-круг на островке")
	_check(absf(car.FUEL_PER_METERS - 50.0) < 0.01, "1 единица топлива = 50 м (got %s)" % car.FUEL_PER_METERS)

	# --- пробег вдоль главной дороги: каждый кадр прыжок на ±5 м (z 20↔25) ---
	# Шаг 5 м < 6 м (порог «телепорта»), расход идёт по фактическому пробегу.
	# 12 кадров × 5 м = 60 м → -1 единица (1 единица = 50 м)
	for i in 12:
		car.global_position = Vector3(car.global_position.x, car.global_position.y, 20.0 + 5.0 * float((i + 1) % 2))
		await physics_frame
	await physics_frame
	_check(car.fuel == 19, "60 м пробега = -1 топливо (got %s)" % car.fuel)

	# ещё 50 м (итого 110 м) → ещё -1
	for i in 10:
		car.global_position = Vector3(car.global_position.x, car.global_position.y, 20.0 + 5.0 * float((i + 1) % 2))
		await physics_frame
	await physics_frame
	_check(car.fuel == 18, "110 м суммарно = -2 топлива (got %s)" % car.fuel)

	# --- расход останавливается на 0 ---
	car.fuel = 1
	for i in 12:
		car.global_position = Vector3(car.global_position.x, car.global_position.y, 20.0 + 5.0 * float((i + 1) % 2))
		await physics_frame
	await physics_frame
	_check(car.fuel == 0, "топливо не уходит в минус (got %s)" % car.fuel)

	# --- refuel клэмпится к MAX_FUEL ---
	var added: int = car.refuel(100)
	_check(car.fuel == 20 and added == 20, "refuel(100) → +20 (got fuel=%s added=%s)" % [car.fuel, added])

	# --- экономика: 1 топливо = 2 монеты ---
	car.fuel = 10
	world.coins = 50
	world._refuel_car(5)
	_check(car.fuel == 15 and world.coins == 40, "+5 топлива за 10 монет (got fuel=%s coins=%s)" % [car.fuel, world.coins])

	car.fuel = 10
	world.coins = 3
	world._refuel_car(5)
	_check(car.fuel == 11 and world.coins == 1, "монет не хватает → заправка на 1 (got fuel=%s coins=%s)" % [car.fuel, world.coins])

	car.fuel = 19
	world.coins = 50
	world._refuel_car(20)
	_check(car.fuel == 20 and world.coins == 48, "полный бак не переполняется (got fuel=%s coins=%s)" % [car.fuel, world.coins])

	# --- пустой бак: подсказка и эвакуация к заправке ---
	car.fuel = 0
	world.in_car = true
	world._update_interact_ui()
	_check(world.interact_button.text == "Tow to gas (E)", "подсказка при пустом баке (got %s)" % world.interact_button.text)

	world._on_interact_pressed()
	_check(world.in_car == false, "после эвакуации игрок вышел из машины")
	_check(world.gas_panel.visible, "открыта панель заправки")
	var tow_target: Vector3 = world.gas_pos + Vector3(0, 0.5, 6.5)
	_check(car.global_position.distance_to(tow_target) < 0.5, "машина у заправки (got %s)" % car.global_position)
	_check(world.fuel_label.text == "Fuel: 0/20", "HUD обновился после эвакуации (got %s)" % world.fuel_label.text)

	# регрессия бага: физика не должна откатить телепорт машины
	for i in 10:
		await physics_frame
	_check(car.global_position.distance_to(tow_target) < 0.5,
		"машина осталась у заправки через 10 кадров (got %s)" % car.global_position)
	_check(world.player.global_position.distance_to(world.gas_pos) < 12.0,
		"игрок тоже у заправки (got %s)" % world.player.global_position)

	# --- закрыли панель, заправились, сели обратно в машину ---
	world._close_gas()
	_check(not world.gas_panel.visible, "панель закрылась")
	car.fuel = 15
	world.player.global_position = car.global_position + Vector3(0, 0, 2.7)
	world._on_interact_pressed()
	_check(world.in_car, "сели в машину у заправки")
	world._update_interact_ui()
	_check(world.interact_button.text == "Exit car (E)", "подсказка при исправной машине (got %s)" % world.interact_button.text)

	print("RESULT: ", "ALL OK" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)
