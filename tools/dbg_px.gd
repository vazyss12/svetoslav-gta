extends SceneTree
# Попиксельное сравнение: где на wl_tex тёмный «лист», что за цвет там на wl_jump.
# Запуск: Godot --headless --path <проект> -s res://tools/dbg_px.gd

func _init() -> void:
	var tex := Image.load_from_file(ProjectSettings.globalize_path("res://tools/shots/wl_tex.png"))
	var jump := Image.load_from_file(ProjectSettings.globalize_path("res://tools/shots/wl_jump.png"))
	if tex == null or jump == null:
		print("FAIL: png")
		quit(1)
		return
	print("размеры: tex=", tex.get_size(), " jump=", jump.get_size())

	# зона «листа»: между поясом (слева) и рукой (справа), уровень талии.
	# Ищем тёмные пиксели (лист чёрный) в центральной области кадра.
	var found := 0
	var colored := 0
	var samples := {}
	for y in range(280, 360):
		for x in range(540, 680):
			if x >= tex.get_width() or y >= tex.get_height():
				continue
			var c := tex.get_pixel(x, y)
			var lum := 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
			if lum > 0.25:
				continue   # не тёмный — пропускаем
			found += 1
			var cj := jump.get_pixel(x, y)
			var key := "%d,%d,%d" % [int(cj.r * 5), int(cj.g * 5), int(cj.b * 5)]
			samples[key] = int(samples.get(key, 0)) + 1
			if colored < 15:
				colored += 1
				print("  px(", x, ",", y, ") tex=", c, " -> jump=", cj)
	print("тёмных пикселей в зоне листа: ", found)
	var keys := samples.keys()
	keys.sort()
	for key in keys:
		print("  цвет на jump: ", key, " x", samples[key])
	quit(0)
