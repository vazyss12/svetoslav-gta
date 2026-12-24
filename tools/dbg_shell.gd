extends SceneTree
# В шаре r=0.02 вокруг проблемной точки — несколько оболочек (кисть у бедра).
# Группируем вершины по нормали: ладонь (+x, смотрит на бедро) vs бедро
# (-x, наружу). Печатаем веса для каждой группы.

func _init() -> void:
	var ps := load("res://assets/man_rigged.scn") as PackedScene
	var inst := ps.instantiate()
	root.add_child(inst)
	await process_frame
	var skel := _find_skel(inst)
	var mi := _find_mesh(inst)
	var arr: Array = (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]

	var center := Vector3(-0.19, 0.716, 0.043)
	var groups := {
		"ладонь/кисть (n.x>0.5)": [],
		"бедро/джинсы (n.x<-0.5)": [],
		"вниз (n.y<-0.5)": [],
		"прочее": [],
	}
	var uvg := {}
	for vi in verts.size():
		if verts[vi].distance_to(center) > 0.02:
			continue
		var n := norms[vi]
		var key := "прочее"
		if n.x > 0.5:
			key = "ладонь/кисть (n.x>0.5)"
		elif n.x < -0.5:
			key = "бедро/джинсы (n.x<-0.5)"
		elif n.y < -0.5:
			key = "вниз (n.y<-0.5)"
		(groups[key] as Array).append(vi)
		if not uvg.has(key):
			uvg[key] = [Vector2(9, 9), Vector2(-9, -9)]
		var u: Vector2 = uvg[key]
		uvg[key] = [Vector2(minf(u.x, uvs[vi].x), minf(u.y, uvs[vi].y)),
			Vector2(maxf(u.x, uvs[vi].x), maxf(u.y, uvs[vi].y))]
	for key in groups:
		var g: Array = groups[key]
		var line := str(key) + ": v=" + str(g.size())
		if g.size() > 0:
			var uvb: Array = uvg[key]
			line += " uv=" + str(uvb[0]) + ".." + str(uvb[1])
			# типичная позиция
			var c := Vector3.ZERO
			for vi in g:
				c += verts[vi]
			line += " pos=" + str(c / g.size())
			# гистограмма верхней кости
			var hist := {}
			for vi in g:
				var top_bi := bones[vi * 4]
				var top_w := wts[vi * 4]
				for k in range(1, 4):
					if wts[vi * 4 + k] > top_w:
						top_w = wts[vi * 4 + k]
						top_bi = bones[vi * 4 + k]
				var bn: String = skel.get_bone_name(top_bi)
				hist[bn] = hist.get(bn, 0) + 1
			line += " кости=" + str(hist)
		print(line)
	quit(0)

func _find_skel(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _find_skel(c)
		if r != null:
			return r
	return null

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null
