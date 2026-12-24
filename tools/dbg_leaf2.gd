extends SceneTree
# Лист: треугольники, чей экранный центроид попадает в зону листа.
# Поза прыжка — теми же вызовами _animate_skeleton, что и в скриншотах.
# Запуск: Godot --path <проект> -s res://tools/dbg_leaf2.gd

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

	for i in 40:
		p._animate_skeleton(0.016, false, false)
	for i in 10:
		p._animate_skeleton(0.016, true, true)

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
	var xforms: Array[Transform3D] = []
	xforms.resize(nb)
	for b in nb:
		xforms[b] = sk.get_bone_global_pose(b) * sk.get_bone_global_rest(b).inverse()
	var xf_model: Transform3D = mi.global_transform

	# экранные позиции всех вершин
	var scr: Array[Vector2] = []
	scr.resize(n)
	for i in n:
		var acc := Vector3.ZERO
		for s in 4:
			var w := wts[i * 4 + s]
			if w <= 0.0:
				continue
			var b := bones[i * 4 + s]
			if b >= 0 and b < nb:
				acc += xforms[b] * verts[i] * w
		scr[i] = cam.unproject_position(xf_model * acc)

	# треугольники с центроидом в зоне листа
	var hits := 0
	for t in idxs.size() / 3:
		var a := idxs[t * 3]
		var b1 := idxs[t * 3 + 1]
		var c := idxs[t * 3 + 2]
		var cen := (scr[a] + scr[b1] + scr[c]) / 3.0
		if cen.x < CX0 or cen.x > CX1 or cen.y < CY0 or cen.y > CY1:
			continue
		hits += 1
		print("tri %d центр=(%.0f,%.0f)" % [t, cen.x, cen.y])
		for v in [a, b1, c]:
			var wl := ""
			for s in 4:
				var b2 := bones[v * 4 + s]
				var w2 := wts[v * 4 + s]
				if w2 > 0.001:
					wl += "%s=%.2f " % [sk.get_bone_name(b2), w2]
			print("   v%d экран=(%.0f,%.0f) веса: %s" % [v, scr[v].x, scr[v].y, wl])
	print("ТРЕУГОЛЬНИКОВ В ЗОНЕ ЛИСТА: ", hits)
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
