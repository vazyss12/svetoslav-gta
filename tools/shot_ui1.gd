extends Node

# Скриншоты улучшенных окон: главное меню + магазин в игре.
func _ready() -> void:
	# --- главное меню ---
	var menu_ps: PackedScene = load("res://scenes/menu_main.tscn") as PackedScene
	var menu: Control = menu_ps.instantiate()
	add_child(menu)
	await get_tree().process_frame
	await get_tree().process_frame
	var img1: Image = get_viewport().get_texture().get_image()
	img1.save_png("res://tools/shots/ui_menu.png")
	print("SHOT ui_menu")
	menu.queue_free()

	# --- магазин в игре ---
	var world_ps: PackedScene = load("res://scenes/world.tscn") as PackedScene
	var world: Node = world_ps.instantiate()
	add_child(world)
	await get_tree().process_frame
	await get_tree().process_frame
	world.coins = 500
	world._open_shop()
	await get_tree().process_frame
	var img2: Image = get_viewport().get_texture().get_image()
	img2.save_png("res://tools/shots/ui_shop.png")
	print("SHOT ui_shop")

	# --- вид от первого лица ---
	world._close_shop()
	world._toggle_first_person()
	await get_tree().process_frame
	await get_tree().process_frame
	var img3: Image = get_viewport().get_texture().get_image()
	img3.save_png("res://tools/shots/ui_fp.png")
	print("SHOT ui_fp")

	print("DONE")
	get_tree().quit(0)
