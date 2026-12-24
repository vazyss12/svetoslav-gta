extends SceneTree
# Диагностика man_rigged.scn: число костей скелета, max индекс в ARRAY_BONES,
# путь skeleton у MeshInstance, вызов get_aabb (триггерит bs > sbs).

func _init() -> void:
	var sc: PackedScene = load("res://assets/man_rigged.scn")
	if sc == null:
		print("DBG FAIL: load null")
		quit(1)
		return
	var inst := sc.instantiate()
	root.add_child(inst)
	await process_frame
	await process_frame

	var skel := _find_skeleton(inst)
	var mi := _find_mesh(inst)
	if skel == null or mi == null:
		print("DBG FAIL: skel=", skel, " mi=", mi)
		quit(1)
		return
	print("DBG skeleton bones=", skel.get_bone_count(), " name=", skel.name)
	print("DBG mi.skeleton path=", mi.skeleton, " resolved=", mi.get_node_or_null(mi.skeleton))

	var arr: Array = (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var mx := -1
	var mn := 999999
	for b in bones:
		if b > mx: mx = b
		if b < mn: mn = b
	print("DBG ARRAY_BONES min=", mn, " max=", mx, " (bs предположительно=", mx + 1, ")")

	var used := {}
	for b in bones:
		used[b] = true
	print("DBG уникальных индексов=", used.size(), " ключи=", used.keys())

	print("DBG mesh.get_aabb=", (mi.mesh as ArrayMesh).get_aabb())
	print("DBG вызываем mi.get_aabb()...")
	print("DBG mi.get_aabb=", mi.get_aabb())

	# сколько костей реально "видит" рендер: пробуем получить количество через Skin
	if mi.skin != null:
		print("DBG skin bind_count=", mi.skin.get_bind_count())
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
