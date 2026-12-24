extends Node
# Проверка: пересекаются ли дороги с домами, и где стоят машины трафика.
# Запуск: Godot --headless --path D:\my-3d-game res://tools/dbg_overlap.tscn

func _ready() -> void:
	var world = load("res://scenes/world.tscn").instantiate()
	add_child(world)
	await get_tree().process_frame

	var roads: Array = world.get("road_rects")
	var builds: Array = world.get("building_rects")
	print("roads=", roads.size(), " buildings=", builds.size())

	var bad := 0
	for b in builds:
		for r in roads:
			if b.intersects(r):
				bad += 1
				print("OVERLAP building ", b, " with road ", r)
				break
	print("OVERLAPS=", bad)

	# где стоят маркеры дорог
	for n in ["Road_Main_NS", "Road_Main_EW", "Road_West_NS", "Road_East_NS", "Road_North_EW", "Road_South_EW"]:
		var m: Node3D = world.get_node_or_null("CityPoints/" + n)
		if m:
			print("MARKER ", n, " at ", m.global_position)

	# маршруты трафика: все точки (начало, середина, конец) должны быть на дороге
	var tcs: Array = world.get("traffic_cars")
	var bad_route := 0
	for c in tcs:
		var a: Vector3 = c["a"]
		var b: Vector3 = c["b"]
		var mid := a.lerp(b, 0.5)
		for p3 in [a, mid, b]:
			var p := Vector2(p3.x, p3.z)
			var on := false
			for r in roads:
				if r.grow(-1.2).has_point(p):
					on = true
					break
			if not on:
				bad_route += 1
				print("OFFROAD route point ", p)
	print("TRAFFIC_ROUTES_OFFROAD=", bad_route, " of ", tcs.size() * 3)

	# где физически стоят машины прямо сейчас (через 6 секунд движения)
	await get_tree().create_timer(6.0).timeout
	var car: Node3D = world.get_node_or_null("Car")
	if car:
		var cp := Vector2(car.global_position.x, car.global_position.z)
		var on := false
		for r in roads:
			if r.has_point(cp):
				on = true
				break
		print("PLAYER_CAR at ", cp, " on_road=", on)
	var off := 0
	for c in tcs:
		var n: Node3D = c["node"]
		var p := Vector2(n.global_position.x, n.global_position.z)
		var onr := false
		for r in roads:
			if r.has_point(p):
				onr = true
				break
		if not onr:
			off += 1
			print("TRAFFIC_CAR_OFFROAD at ", p)
	print("TRAFFIC_CARS_OFFROAD=", off, "/", tcs.size())

	# не заехали ли дома на магазин, сервис и заправку
	for n in ["ShopPoint", "ServicePoint"]:
		var mk: Node3D = world.get_node_or_null(n)
		if mk:
			var mp := Vector2(mk.global_position.x, mk.global_position.z)
			for b in builds:
				if b.grow(3.0).has_point(mp):
					print("BLOCKED_POINT ", n, " by building ", b)
	var gp: Vector3 = world.get("gas_pos")
	if gp != Vector3.ZERO:
		var g2 := Vector2(gp.x, gp.z)
		for b in builds:
			if b.grow(3.0).has_point(g2):
				print("BLOCKED_POINT GasStation by building ", b)
	print("POINT_CHECK_DONE")

	get_tree().quit()
