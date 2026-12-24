extends SceneTree
# Лист: для треугольников в зоне листа печатаем ЭКРАННЫЕ позиции
# в покое (авторские) и в прыжке. Покажет, откуда «лист» растёт:
# с пальцев или с бедра.
# Запуск: Godot --path <проект> -s res://tools/dbg_leaf3.gd

const CX0 := 632.0
const CX1 := 668.0
const CY0 := 313.0
const CY1 := 338.0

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
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var idxs: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var n := verts.size()
	var nb := sk.get_bone_count()
	var xf_model: Transform3D = mi.global_transform

	# позиции в ПОКОЕ (скиннинг = rest, xforms = единичные)
	var rest_scr: Array[Vector2] = []
	rest_scr.resize(n)
	for i in n:
		rest_scr[i] = cam.unproject_position(xf_model * verts[i])

	# позиции в ПРЫЖКЕ
	for i in 40:
		p._animate_skeleton(0.016, false, false)
	for i in 10:
		p._animate_skeleton(0.016, true, true)
	var xforms: Array[Transform3D] = []
	xforms.resize(nb)
	for b in nb:
		xforms[b] = sk.get_bone_global_pose(b) * sk.get_bone_global_rest(b).inverse()
	var jump_scr: Array[Vector2] = []
	jump_scr.resize(n)
	for i in n:
		var acc := Vector3.ZERO
		for s in 4:
			var w := wts[i * 4 + s]
			if w <= 0.0:
				continue
			var b := bones[i * 4 + s]
			if b >= 0 and b < nb:
				acc += xforms[b] * verts[i] * w
		jump_scr[i] = cam.unproject_position(xf_model * acc)

	# треугольники с центроидом листа в прыжке
	var shown := 0
	for t in idxs.size() / 3:
		var a := idxs[t * 3]
		var b1 := idxs[t * 3 + 1]
		var c := idxs[t * 3 + 2]
		var cen := (jump_scr[a] + jump_scr[b1] + jump_scr[c]) / 3.0
		if cen.x < CX0 or cen.x > CX1 or cen.y < CY0 or cen.y > CY1:
			continue
		# интересны только «смешанные» (рука+нога) треугольники листа
		var mixed := false
		for v in [a, b1, c]:
			var fh := false
			var fl := false
			for s in 4:
				if wts[v * 4 + s] <= 0.0:
					continue
				var bn := bones[v * 4 + s]
				if bn <= 10 and bn >= 5:
					fh = true
				elif bn >= 11:
					fl = true
			if fh and fl:
				mixed = true
		if not mixed:
			continue
		shown += 1
		print("tri %d покой=(%.0f,%.0f)/(%.0f,%.0f)/(%.0f,%.0f) прыжок=(%.0f,%.0f)" % [
			t, rest_scr[a].x, rest_scr[a].y, rest_scr[b1].x, rest_scr[b1].y,
			rest_scr[c].x, rest_scr[c].y, cen.x, cen.y])
	print("СМЕШАННЫХ ТРЕУГОЛЬНИКОВ В ЗОНЕ ЛИСТА: ", shown)

	# общая картина: где в ПОКОЕ лежат все смешанные рука+нога вершины
	var rx0 := 1e9; var rx1 := -1e9; var ry0 := 1e9; var ry1 := -1e9
	var cnt := 0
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
		if fh and fl:
			cnt += 1
			rx0 = minf(rx0, rest_scr[i].x); rx1 = maxf(rx1, rest_scr[i].x)
			ry0 = minf(ry0, rest_scr[i].y); ry1 = maxf(ry1, rest_scr[i].y)
	print("СМЕШАННЫХ ВЕРШИН всего: ", cnt, " в покое bbox x=", rx0, "..", rx1, " y=", ry0, "..", ry1)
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
