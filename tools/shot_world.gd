extends Node
# Скриншоты карты города: улица, перекрёсток, фасады, вид сверху.
# Запуск: Godot --path D:\my-3d-game res://tools/shot_world.tscn

const OUT_DIR := "D:/my-3d-game/shots"

var views: Array[Dictionary] = [
	{"name": "street", "pos": Vector3(4.0, 2.0, 46.0), "look": Vector3(0.0, 3.0, 0.0)},
	{"name": "cross", "pos": Vector3(26.0, 9.0, 26.0), "look": Vector3(0.0, 1.0, 0.0)},
	{"name": "aerial", "pos": Vector3(60.0, 45.0, 80.0), "look": Vector3(0.0, 0.0, 0.0)},
	{"name": "road", "pos": Vector3(-40.0, 2.5, 6.0), "look": Vector3(-75.0, 2.0, 6.0)},
	{"name": "sidewalk", "pos": Vector3(-14.0, 1.8, 30.0), "look": Vector3(-30.0, 2.5, 30.0)},
	{"name": "zebra", "pos": Vector3(2.5, 2.2, 22.0), "look": Vector3(0.0, 0.6, 6.0)},
	{"name": "cross2", "pos": Vector3(16.0, 14.0, 16.0), "look": Vector3(0.0, 0.0, 0.0)},
]

var world = null

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	world = load("res://scenes/world.tscn").instantiate()
	add_child(world)
	await get_tree().process_frame
	await get_tree().process_frame

	# виды фасадов: камера на дороге перед домом
	for i in range(2):
		var v := _front_view(i)
		if not v.is_empty():
			views.append(v)

	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.fov = 70.0

	for v in views:
		cam.global_position = v["pos"]
		cam.look_at(v["look"])
		_hide_ui(get_tree().root)
		await get_tree().process_frame
		await get_tree().process_frame
		_hide_ui(get_tree().root)
		await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		var path := "%s/%s.png" % [OUT_DIR, v["name"]]
		img.save_png(path)
		print("SAVED ", path)

	# через 6 секунд машины трафика проедут ~40 м — снимаем, где они оказались
	await get_tree().create_timer(6.0).timeout
	_hide_ui(get_tree().root)
	cam.global_position = Vector3(40.0, 34.0, 55.0)
	cam.look_at(Vector3(0.0, 0.0, 0.0))
	await get_tree().process_frame
	await get_tree().process_frame
	_hide_ui(get_tree().root)
	await get_tree().process_frame
	var img2 := get_viewport().get_texture().get_image()
	img2.save_png(OUT_DIR + "/traffic.png")
	print("SAVED ", OUT_DIR + "/traffic.png")

	# контролы для телефона: джойстик пешком и в машине
	var mc: Node = world.get_node_or_null("MobileControls")
	if mc != null:
		cam.global_position = Vector3(4.0, 2.0, 46.0)
		cam.look_at(Vector3(0.0, 3.0, 0.0))
		mc.call("set_on_foot", true)
		mc.visible = true
		await get_tree().process_frame
		await get_tree().process_frame
		var img3 := get_viewport().get_texture().get_image()
		img3.save_png(OUT_DIR + "/controls_walk.png")
		print("SAVED ", OUT_DIR + "/controls_walk.png")
		mc.call("set_on_foot", false)
		await get_tree().process_frame
		var img4 := get_viewport().get_texture().get_image()
		img4.save_png(OUT_DIR + "/controls_car.png")
		print("SAVED ", OUT_DIR + "/controls_car.png")

	get_tree().quit()

# Камера на дороге перед n-м по близости к центру домом, смотрит на фасад
func _front_view(n: int) -> Dictionary:
	var rects: Array = world.get("building_rects")
	var roads: Array = world.get("road_rects")
	var cands: Array = []
	for r in rects:
		var c: Vector2 = r.get_center()
		var d := c.length()
		if d < 22.0 or d > 60.0:
			continue
		cands.append([d, r])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	if cands.size() <= n:
		return {}
	var r: Rect2 = cands[n][1]
	var c: Vector2 = r.get_center()
	# направление к ближайшей дороге (как в world.gd)
	var f := Vector2(0, 1)
	var bd := INF
	for rr in roads:
		var px := clampf(c.x, rr.position.x, rr.position.x + rr.size.x)
		var pz := clampf(c.y, rr.position.y, rr.position.y + rr.size.y)
		var dd := Vector2(c.x - px, c.y - pz).length()
		if dd < bd:
			bd = dd
			f = Vector2(px - c.x, pz - c.y).normalized() if dd > 0.01 else Vector2(0, 1)
	var half: float
	if absf(f.x) > 0.5:
		half = r.size.x * 0.5
	else:
		half = r.size.y * 0.5
	return {
		"name": "front%d" % n,
		"pos": Vector3(c.x + f.x * (half + 9.0), 3.0, c.y + f.y * (half + 9.0)),
		"look": Vector3(c.x + f.x * half, 2.2, c.y + f.y * half),
	}

func _hide_ui(node: Node) -> void:
	for c in node.get_children():
		if c is CanvasLayer:
			c.visible = false
		_hide_ui(c)
