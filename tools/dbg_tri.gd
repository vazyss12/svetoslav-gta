extends SceneTree
# Растянутые треугольники НЕСКОЛЬКИМИ позами (прыжок, шаг, максимальный размах).
# Показывает, какие пары семейств костей растягиваются (нога↔нога, рука↔торс...).

func _init() -> void:
	var p = preload("res://scripts/player_character.gd").new()
	root.add_child(p)
	p.apply_skin("default")
	for i in 8:
		await process_frame
	p.visible = true

	var cam := Camera3D.new()
	cam.current = true
	root.add_child(cam)
	cam.global_position = Vector3(2.2, 0.9, 0)
	cam.look_at(Vector3(0, 0.7, 0))
	await process_frame

	var skel: Skeleton3D = p._skeleton
	var mi := _find_mesh(p)
	var arr: Array = (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var tri_count := idx.size() / 3

	var G: Array = []
	var Rest: Array = []
	for i in skel.get_bone_count():
		G.append(skel.get_bone_global_pose(i))
		var par := skel.get_bone_parent(i)
		var lr: Transform3D = skel.get_bone_rest(i)
		if par >= 0:
			Rest.append((Rest[par] as Transform3D) * lr)
		else:
			Rest.append(lr)

	var tri_max := PackedFloat32Array()
	tri_max.resize(tri_count)

	# набор поз: [описание, {имя_кости: углы_рад}]
	var poses := [
		["покой", {}],
		["прыжок", {}],
		["шаг", {}],
		["макс.размах ног", {"LeftUpLeg": [0.7, 0, 0], "RightUpLeg": [-0.7, 0, 0],
			"LeftLeg": [-0.5, 0, 0], "RightLeg": [-0.5, 0, 0]}],
		["макс.размах рук", {"LeftUpperArm": [0, 0, 0.8], "RightUpperArm": [0, 0, -0.8],
			"LeftForeArm": [0, -0.7, 0], "RightForeArm": [0, 0.7, 0]}],
		["руки+ноги", {"LeftUpperArm": [0, 0, 0.8], "RightUpperArm": [0, 0, -0.8],
			"LeftUpLeg": [0.7, 0, 0], "RightUpLeg": [-0.7, 0, 0]}],
	]
	var pose_names := ["покой", "прыжок", "шаг"]
	for pi in poses.size():
		var pname: String = poses[pi][0]
		var spec: Dictionary = poses[pi][1]
		if pname == "покой":
			for i in 40:
				p._animate_skeleton(0.016, false, false)
		elif pname == "прыжок":
			for i in 30:
				p._animate_skeleton(0.016, false, true)
		elif pname == "шаг":
			p._swing = 1.0
			p._walk_phase = PI / 2.0
			p._animate_skeleton(0.016, true, false)
		else:
			# сбрасываем в покой, потом ставим явные углы
			for i in 5:
				p._animate_skeleton(0.016, false, false)
			for bn in spec:
				var bi := skel.find_bone(bn)
				if bi < 0:
					continue
				var e: Array = spec[bn]
				# поворот вокруг оси на угол
				var axis := Vector3(e[0], e[1], e[2])
				var ang := axis.length()
				if ang > 0.0001:
					skel.set_bone_pose_rotation(bi, Quaternion(axis.normalized(), ang))
		for i in 3:
			await process_frame
		# скиннинг в текущей позе
		for i in skel.get_bone_count():
			G[i] = skel.get_bone_global_pose(i)
		var skinned := PackedVector3Array()
		skinned.resize(verts.size())
		for vi in verts.size():
			var v := verts[vi]
			var wp := Vector3.ZERO
			for k in 4:
				var w := wts[vi * 4 + k]
				if w <= 0.0:
					continue
				var bi2 := bones[vi * 4 + k]
				var g: Transform3D = G[bi2]
				var r0: Transform3D = Rest[bi2]
				wp += w * (g.origin + g.basis * (v - r0.origin))
			skinned[vi] = wp
		var nlong := 0
		for t in tri_count:
			var a := idx[t * 3]
			var b := idx[t * 3 + 1]
			var c := idx[t * 3 + 2]
			var e2 := maxf((skinned[a] - skinned[b]).length(),
				maxf((skinned[b] - skinned[c]).length(), (skinned[c] - skinned[a]).length()))
			if e2 > tri_max[t]:
				tri_max[t] = e2
			if e2 > 0.12:
				nlong += 1
		print("POSE[", pname, "]: растянутых=", nlong)

	# классификация по парам семейств
	var pair_hist := {}
	var bbox := {}
	var worst: Array = []
	var long_count := 0
	for t in tri_count:
		if tri_max[t] <= 0.12:
			continue
		long_count += 1
		worst.append([tri_max[t], idx[t * 3], idx[t * 3 + 1], idx[t * 3 + 2]])
		var fam := {}
		for j in range(3):
			var vi2: int = worst[worst.size() - 1][j + 1]
			var top_bi := bones[vi2 * 4]
			var top_w := wts[vi2 * 4]
			for k in range(1, 4):
				if wts[vi2 * 4 + k] > top_w:
					top_w = wts[vi2 * 4 + k]
					top_bi = bones[vi2 * 4 + k]
			fam[_fam(top_bi)] = true
		var keys: Array = fam.keys()
		keys.sort()
		var pk := "+".join(keys)
		pair_hist[pk] = pair_hist.get(pk, 0) + 1
		if not bbox.has(pk):
			bbox[pk] = [Vector3(1e9, 1e9, 1e9), Vector3(-1e9, -1e9, -1e9)]
		var bb: Array = bbox[pk]
		for j in range(3):
			var rv: Vector3 = verts[worst[worst.size() - 1][j + 1]]
			bb[0] = (bb[0] as Vector3).min(rv)
			bb[1] = (bb[1] as Vector3).max(rv)
		bbox[pk] = bb
	worst.sort_custom(func(x, y): return x[0] > y[0])
	print("TRI: растянутых(>0.12м) за все позы = ", long_count, " из ", tri_count)
	for pk2 in pair_hist:
		var bb2: Array = bbox[pk2]
		print("TRI: ", pk2, " = ", pair_hist[pk2],
			" bbox x=", snappedf((bb2[0] as Vector3).x, 0.01), "..", snappedf((bb2[1] as Vector3).x, 0.01),
			" y=", snappedf((bb2[0] as Vector3).y, 0.01), "..", snappedf((bb2[1] as Vector3).y, 0.01),
			" z=", snappedf((bb2[0] as Vector3).z, 0.01), "..", snappedf((bb2[1] as Vector3).z, 0.01))
	# худшие рёбра, где все три вершины — ноги
	var leg_only: Array = []
	for w3 in worst:
		var fs := {}
		for j in range(1, 4):
			var vi3: int = w3[j]
			var tb := bones[vi3 * 4]
			var tw := wts[vi3 * 4]
			for k in range(1, 4):
				if wts[vi3 * 4 + k] > tw:
					tw = wts[vi3 * 4 + k]
					tb = bones[vi3 * 4 + k]
			fs[_fam(tb)] = true
		if fs.size() == 1 and fs.has("Lleg") or (fs.size() == 1 and fs.has("Rleg")):
			leg_only.append(w3)
	print("TRI: худшие рёбра только-ноги = ", leg_only.size())
	for i in min(8, leg_only.size()):
		var w: Array = leg_only[i]
		var line := "  LEG edge=" + str(snappedf(w[0], 0.001)) + " :"
		for j in range(1, 4):
			var vi: int = w[j]
			var top_bi := bones[vi * 4]
			var top_w := wts[vi * 4]
			for k in range(1, 4):
				if wts[vi * 4 + k] > top_w:
					top_w = wts[vi * 4 + k]
					top_bi = bones[vi * 4 + k]
			line += " [" + str(skel.get_bone_name(top_bi)) + "@" + str(snappedf(top_w, 0.2)) \
				+ " rest=" + str(verts[vi]) + "]"
		print(line)
	for i in min(10, worst.size()):
		var w: Array = worst[i]
		var line := "  edge=" + str(snappedf(w[0], 0.001)) + " :"
		for j in range(1, 4):
			var vi: int = w[j]
			var top_bi := bones[vi * 4]
			var top_w := wts[vi * 4]
			for k in range(1, 4):
				if wts[vi * 4 + k] > top_w:
					top_w = wts[vi * 4 + k]
					top_bi = bones[vi * 4 + k]
			line += " [" + str(skel.get_bone_name(top_bi)) + "@" + str(snappedf(top_w, 0.2)) \
				+ " rest=" + str(verts[vi]) + "]"
		print(line)
	quit(0)

func _fam(bi: int) -> String:
	if bi <= 4:
		return "torso"
	if bi <= 7:
		return "Larm"
	if bi <= 10:
		return "Rarm"
	if bi <= 13:
		return "Lleg"
	return "Rleg"

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null
