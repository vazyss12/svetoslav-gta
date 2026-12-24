extends SceneTree
# Кто такие вершины у (±0.19, 0.716, 0.04): кисть (нормаль +x — ладонь к бедру)
# или бедро (нормаль -x — наружу)? Печатаем нормали, веса, UV.

func _init() -> void:
	var ps := load("res://assets/man.glb") as PackedScene
	var inst := ps.instantiate()
	root.add_child(inst)
	var mi := _find_mesh(inst)
	var arr: Array = (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]

	var probes := [
		["проблемная зона L", Vector3(-0.19, 0.716, 0.043)],
		["проблемная зона R", Vector3(0.19, 0.716, 0.043)],
		["кисть L (эталон)", Vector3(-0.25, 0.75, 0.02)],
		["бедро L снаружи (эталон)", Vector3(-0.16, 0.6, 0.0)],
		["предплечье L (эталон)", Vector3(-0.24, 1.0, 0.0)],
	]
	for pr in probes:
		var center: Vector3 = pr[1]
		var line: String = pr[0] + " " + str(center) + ":"
		var cnt := 0
		var nsum := Vector3.ZERO
		var umin := Vector2(9, 9)
		var umax := Vector2(-9, -9)
		for vi in verts.size():
			if verts[vi].distance_to(center) < 0.02:
				cnt += 1
				nsum += norms[vi]
				umin = Vector2(minf(umin.x, uvs[vi].x), minf(umin.y, uvs[vi].y))
				umax = Vector2(maxf(umax.x, uvs[vi].x), maxf(umax.y, uvs[vi].y))
		if cnt > 0:
			nsum = nsum / cnt
			line += " n=" + str(nsum.normalized()) + " uv=" + str(umin) + ".." + str(umax) + " v=" + str(cnt)
		else:
			line += " (нет вершин)"
		print(line)
	quit(0)

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null
