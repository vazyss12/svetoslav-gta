extends SceneTree
# Смешанные рука+нога вершины: покой-экран, UV, цвет albedo-текстуры.
# Определяет, штаны это (тёмные) или кожа пальцев (светлые).
# Запуск: Godot --path <проект> -s res://tools/dbg_leaf4.gd

func _init() -> void:
	var p = preload("res://scripts/player_character.gd").new()
	root.add_child(p)
	p.apply_skin("bogdan")
	for i in 8:
		await process_frame

	var cam := Camera3D.new()
	cam.current = true
	root.add_child(cam)
	cam.global_position = Vector3(2.2, 0.9, 0)
	cam.look_at(Vector3(0, 0.7, 0))
	await process_frame

	var sk: Skeleton3D = p._skeleton
	var mi := _find_mesh(p._model)
	var am := mi.mesh as ArrayMesh
	var arrays: Array = am.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var n := verts.size()
	var xf_model: Transform3D = mi.global_transform

	# текстура (грузим с диска: в рантайме она сжатая)
	var tex: Image = Image.load_from_file(
		ProjectSettings.globalize_path("res://assets/bogdan_0.png"))
	print("текстура=", tex != null,
		" размер=", tex.get_size() if tex != null else Vector2i.ZERO)

	var skin_cnt := 0
	var dark_cnt := 0
	var other_cnt := 0
	for i in n:
		var fh := false
		var fl := false
		for s in 4:
			if wts[i * 4 + s] <= 0.0:
				continue
			var bn := bones[i * 4 + s]
			if bn >= 5 and bn <= 10:
				fh = true
			elif bn >= 11:
				fl = true
		if not (fh and fl):
			continue
		var sp: Vector2 = cam.unproject_position(xf_model * verts[i])
		var col := Color(-1, -1, -1)
		if tex != null and not uvs.is_empty():
			var uv: Vector2 = uvs[i]
			var tx := int(uv.x * tex.get_width())
			var ty := int((1.0 - uv.y) * tex.get_height())
			tx = clampi(tx, 0, tex.get_width() - 1)
			ty = clampi(ty, 0, tex.get_height() - 1)
			col = tex.get_pixel(tx, ty)
		var lum := 0.299 * col.r + 0.587 * col.g + 0.114 * col.b
		var kind := "ПРОЧЕЕ"
		if lum >= 0.0 and lum < 0.25:
			kind = "ТЁМНОЕ(штаны)"
			dark_cnt += 1
		elif lum >= 0.35:
			kind = "СВЕТЛОЕ(кожа)"
			skin_cnt += 1
		else:
			other_cnt += 1
		# печатаем только «смешанные» с покой-экраном в зоне руки
		if sp.x > 555 and sp.x < 615 and sp.y > 290 and sp.y < 380:
			print("v%d экран=(%.0f,%.0f) uv=(%.3f,%.3f) rgb=(%.2f,%.2f,%.2f) %s" %
				[i, sp.x, sp.y, uvs[i].x if not uvs.is_empty() else 0.0,
				uvs[i].y if not uvs.is_empty() else 0.0, col.r, col.g, col.b, kind])
	print("ИТОГО смешанных: тёмных=", dark_cnt, " светлых=", skin_cnt,
		" прочих=", other_cnt)
	print("DONE")
	quit(0)

func _find_mesh(root: Node) -> MeshInstance3D:
	var stack: Array[Node] = [root]
	while stack.size() > 0:
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			return cur
		for c in cur.get_children():
			stack.append(c)
	return null
