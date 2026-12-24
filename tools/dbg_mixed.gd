extends SceneTree
# Вершины со смешанными весами: семейство "рука" (5-10) >0.25 И
# семейство "туловище/ноги" (0-4,11-16) >0.25 — именно они растягиваются.

func _init() -> void:
	var sc: PackedScene = load("res://assets/man_rigged.scn")
	var inst := sc.instantiate()
	root.add_child(inst)
	await process_frame

	var skel := _find_skeleton(inst)
	var mi := _find_mesh(inst)
	var arr: Array = (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]

	var mixed := 0
	var samples: Array = []
	var xmin := 9.9; var xmax := -9.9; var ymin := 9.9; var ymax := -9.9
	for vi in verts.size():
		var arm_w := 0.0
		var torso_w := 0.0
		for k in 4:
			var bi := bones[vi * 4 + k]
			var w := wts[vi * 4 + k]
			if bi >= 5 and bi <= 10:
				arm_w += w
			elif bi <= 4 or bi >= 11:
				torso_w += w
		if arm_w > 0.3 and torso_w > 0.1:
			mixed += 1
			var v := verts[vi]
			xmin = minf(xmin, v.x); xmax = maxf(xmax, v.x)
			ymin = minf(ymin, v.y); ymax = maxf(ymax, v.y)
			if samples.size() < 20:
				var ws: Array = []
				for k in 4:
					if wts[vi * 4 + k] > 0.01:
						ws.append([skel.get_bone_name(bones[vi * 4 + k]), snappedf(wts[vi * 4 + k], 0.01)])
				samples.append([snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001), ws])
	print("MIXED: ", mixed, " из ", verts.size())
	if mixed > 0:
		print("MIXED: bbox x=", snappedf(xmin, 0.001), "..", snappedf(xmax, 0.001),
			" y=", snappedf(ymin, 0.001), "..", snappedf(ymax, 0.001))
	for s in samples:
		print("  v=(", s[0], ",", s[1], ",", s[2], ") ", s[3])
	quit(0)

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null

func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _find_skeleton(c)
		if r != null:
			return r
	return null
