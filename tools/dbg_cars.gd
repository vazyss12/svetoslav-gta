extends Node

# Проверка магазина машин: дефолт = Жигули, покупка BMW, спавн-смена.
func _ready() -> void:
	# поднимаем мир как ребёнка (autoload уже доступен в обычном запуске)
	var world_ps: PackedScene = load("res://scenes/world.tscn") as PackedScene
	var world: Node = world_ps.instantiate()
	add_child(world)

	await get_tree().process_frame
	await get_tree().process_frame

	var car: Node = world.get_node("Car")
	print("ТЕКУЩАЯ МАШИНА: ", GameState.current_car, " (", GameState.owned_cars, ")")
	_print_models(car)

	# --- магазин ---
	world.coins = 500
	world._open_shop()
	print("МАГАЗИН открыт, кнопок: ", _btn_texts(world.shop_panel))

	# покупка BMW
	world._on_buy_car("bmw")
	print("ПОСЛЕ ПОКУПКИ: ", GameState.owned_cars, " coins=", world.coins)
	print("КНОПКИ: ", _btn_texts(world.shop_panel))

	# спавн BMW (старая машина должна удалиться)
	world._on_spawn_car("bmw")
	await get_tree().process_frame
	print("ПОСЛЕ СПАВНА: current=", GameState.current_car)
	_print_models(car)

	# скриншот магазина
	world._open_shop()
	await get_tree().process_frame
	var img1: Image = get_viewport().get_texture().get_image()
	img1.save_png("res://tools/shots/cars_shop.png")

	# спавн обратно в Жигули
	world._on_spawn_car("zhiguli")
	await get_tree().process_frame
	print("ОБРАТНО: current=", GameState.current_car)
	_print_models(car)
	world._close_shop()

	# скриншот мира с машиной (камера следит за машиной)
	await get_tree().process_frame
	await get_tree().process_frame
	var img2: Image = get_viewport().get_texture().get_image()
	img2.save_png("res://tools/shots/cars_world.png")

	print("DONE")
	get_tree().quit(0)

func _print_models(car: Node) -> void:
	var pivot: Node = car.get_node("ModelPivot")
	for c in pivot.get_children():
		print("  модель: ", c.name, " scale=", c.scale)

func _btn_texts(panel: Node) -> Array:
	var out: Array = []
	var stack: Array = [panel]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		if n is Button:
			out.append(n.text + ("" if not n.disabled else " [disabled]"))
		for ch in n.get_children():
			stack.append(ch)
	return out
