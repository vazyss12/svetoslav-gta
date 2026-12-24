extends Node
# Тест виртуального джойстика: шлёт touch-события и проверяет действия.
# Запуск: Godot --headless --path D:\my-3d-game res://tools/dbg_touch.tscn

var fails := 0

func _check(label: String, ok: bool) -> void:
	if not ok:
		fails += 1
	print("CHECK ", label, " -> ", "OK" if ok else "FAIL")

func _press(pos: Vector2) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = 0
	ev.pressed = true
	ev.position = pos
	Input.parse_input_event(ev)

func _drag(pos: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = 0
	ev.position = pos
	ev.relative = Vector2.ZERO
	Input.parse_input_event(ev)

func _release() -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = 0
	ev.pressed = false
	ev.position = Vector2.ZERO
	Input.parse_input_event(ev)

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _ready() -> void:
	var world = load("res://scenes/world.tscn").instantiate()
	add_child(world)
	await _frames(3)

	var mc: Node = world.get_node("MobileControls")
	var base: Control = mc.get("stick_base")
	_check("stick_base создан", base != null)
	if base == null:
		get_tree().quit()
		return
	var center: Vector2 = base.global_position + base.size * 0.5
	print("STICK center=", center, " size=", base.size)

	# палец влево от центра -> move_left
	_press(center + Vector2(-60.0, 0.0))
	await _frames(2)
	_check("влево: move_left нажато", Input.is_action_pressed("move_left"))
	_check("влево: сила ~0.6+", Input.get_action_strength("move_left") > 0.55)
	_check("влево: move_right отпущено", not Input.is_action_pressed("move_right"))
	_check("влево: move_forward отпущено", not Input.is_action_pressed("move_forward"))

	# свайп вверх -> move_forward
	_drag(center + Vector2(0.0, -60.0))
	await _frames(2)
	_check("вверх: move_forward нажато", Input.is_action_pressed("move_forward"))
	_check("вверх: move_left отпущено", not Input.is_action_pressed("move_left"))

	# в центр (мёртвая зона) -> всё отпущено
	_drag(center)
	await _frames(2)
	_check("центр: всё отпущено",
		not Input.is_action_pressed("move_forward")
		and not Input.is_action_pressed("move_left")
		and not Input.is_action_pressed("move_right")
		and not Input.is_action_pressed("move_back"))

	# отпускание
	_drag(center + Vector2(60.0, 60.0))
	await _frames(1)
	_check("диагональ: move_back+move_right",
		Input.is_action_pressed("move_back") and Input.is_action_pressed("move_right"))
	_release()
	await _frames(2)
	_check("отпускание: всё отпущено",
		not Input.is_action_pressed("move_back") and not Input.is_action_pressed("move_right"))

	# касание далеко от джойстика не должно его захватывать
	_press(Vector2(center.x + 200.0, center.y - 200.0))
	await _frames(1)
	_check("чужое касание не захватывает стик",
		not Input.is_action_pressed("move_right") and not Input.is_action_pressed("move_back"))
	_release()
	await _frames(1)

	# второй палец (индекс 1) не должен держать стик
	_press(center + Vector2(-60.0, 0.0))
	await _frames(1)
	var ev1 := InputEventScreenTouch.new()
	ev1.index = 1
	ev1.pressed = false
	ev1.position = Vector2.ZERO
	Input.parse_input_event(ev1)
	await _frames(1)
	_check("отпускание вторым пальцем не влияет", Input.is_action_pressed("move_left"))
	_release()
	await _frames(1)

	print("TOUCH_FAILS=", fails)
	get_tree().quit()
