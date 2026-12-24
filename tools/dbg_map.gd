extends SceneTree
# ASCII-карта тёмных пикселей wl_tex (зона пояса+листа): '#' тёмный, '.' светлый.
# Запуск: Godot --headless --path <проект> -s res://tools/dbg_map.gd

func _init() -> void:
	var tex := Image.load_from_file(ProjectSettings.globalize_path("res://tools/shots/wl_tex.png"))
	if tex == null:
		print("FAIL png")
		quit(1)
		return
	# область: персонаж целиком, с запасом
	var x0 := 480
	var x1 := 700
	var y0 := 180
	var y1 := 480
	var step := 4
	print("карта тёмных пикселей wl_tex (шаг ", step, "px), x=", x0, "..", x1, " y=", y0, "..", y1)
	var hdr := "      "
	for x in range(x0, x1, step):
		hdr += str((x / 10) % 10)
	print(hdr)
	for y in range(y0, y1, step):
		var row := "%5d " % y
		for x in range(x0, x1, step):
			var lum_sum := 0.0
			var cnt := 0
			for dy in range(step):
				for dx in range(step):
					var c := tex.get_pixel(x + dx, y + dy)
					lum_sum += 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
					cnt += 1
			var lum := lum_sum / cnt
			row += "#" if lum < 0.30 else ("+" if lum < 0.55 else ".")
		print(row)
	quit(0)
