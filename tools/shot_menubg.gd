extends Node

# Снимает фон для меню: мир без HUD, кинематографичный ракурс на машину.
func _ready() -> void:
	var world_ps: PackedScene = load("res://scenes/world.tscn") as PackedScene
	var world: Node = world_ps.instantiate()
	add_child(world)

	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame

	# прячем весь интерфейс
	world.ui_layer.visible = false
	var mc = world.get_node_or_null("MobileControls")
	if mc != null:
		mc.visible = false

	# останавливаем следящую камеру и ставим свой ракурс
	world.set_physics_process(false)
	var cam: Camera3D = world.get_node("Camera3D")
	var car: Node3D = world.get_node("Car")
	cam.current = true
	cam.fov = 42.0
	var cp: Vector3 = car.global_position
	# 3/4 спереди снизу — машина справа, слева место под кнопки
	cam.global_position = cp + Vector3(5.5, 1.0, -6.5)
	cam.look_at(cp + Vector3(-1.2, 0.7, 0), Vector3.UP)

	await get_tree().process_frame
	await get_tree().process_frame

	var img: Image = get_viewport().get_texture().get_image()
	img.save_png("res://assets/menu_bg.png")
	print("BG SAVED ", img.get_size())
	get_tree().quit(0)
