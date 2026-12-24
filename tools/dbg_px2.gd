extends SceneTree
# Точная выборка пикселей «листа»: тёмные пиксели на wl_tex в зоне у пояса
# → их цвет на wl_jump (вклад ноги) и w_jump (вклад руки).
# Запуск: Godot --headless --path <проект> -s res://tools/dbg_px2.gd

func _init() -> void:
	var base := ProjectSettings.globalize_path("res://tools/shots/")
	var tex := Image.load_from_file(base + "wl_tex.png")
	var leg := Image.load_from_file(base + "wl_jump.png")
	var arm := Image.load_from_file(base + "w_jump.png")
	if tex == null or leg == null or arm == null:
		print("FAIL: png ", tex, leg, arm)
		quit(1)
		return

	# зона листа (по wl_tex): около пояса, перед персонажем
	var x0 := 590
	var x1 := 680
	var y0 := 295
	var y1 := 365
	var n := 0
	var sum_leg := Vector3.ZERO
	var sum_arm := Vector3.ZERO
	var fam_hist := {}
	for y in range(y0, y1):
		for x in range(x0, x1):
			var c := tex.get_pixel(x, y)
			var lum := 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
			if lum > 0.30:
				continue   # не тёмный — фон/светлая кожа
			n += 1
			var cl := leg.get_pixel(x, y)
			var ca := arm.get_pixel(x, y)
			sum_leg += Vector3(cl.r, cl.g, cl.b)
			sum_arm += Vector3(ca.r, ca.g, ca.b)
			var key := "leg(%d,%d,%d) arm(%d,%d,%d)" % [
				int(cl.r * 4), int(cl.g * 4), int(cl.b * 4),
				int(ca.r * 4), int(ca.g * 4), int(ca.b * 4)]
			fam_hist[key] = int(fam_hist.get(key, 0)) + 1
	print("тёмных пикселей листа: ", n)
	if n > 0:
		var sl := sum_leg / float(n)
		var sa := sum_arm / float(n)
		print("средний цвет wl_jump (вклад ноги): ", sl)
		print("средний цвет w_jump  (вклад руки): ", sa)
	var keys := fam_hist.keys()
	keys.sort()
	for key in keys:
		print("  ", key, " x", fam_hist[key])
	quit(0)
