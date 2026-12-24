extends SceneTree
# Привязка меша к скелету: mi.skeleton, mi.skin, все Skeleton3D в дереве,
# совпадает ли скелет рендера с p._skeleton.
# Оконный режим: Godot --path <проект> -s res://tools/dbg_bind.gd

func _init() -> void:
	var p = preload("res://scripts/player_character.gd").new()
	root.add_child(p)
	p.apply_skin("bogdan")
	for i in 8:
		await process_frame

	var mi := _find_mesh(p._model)
	print("mi.skeleton=", mi.skeleton)
	var resolved := mi.get_node_or_null(mi.skeleton)
	print("resolved=", resolved, " is_skel=", resolved is Skeleton3D,
		" == p._skeleton: ", resolved == p._skeleton)
	print("mi.skin==null? ", mi.skin == null, " bind_count=",
		mi.skin.get_bind_count() if mi.skin else -1)
	print("p._skeleton=", p._skeleton, " костей=", p._skeleton.get_bone_count() if p._skeleton else -1)
	if resolved is Skeleton3D:
		print("resolved костей=", (resolved as Skeleton3D).get_bone_count())

	# все скелеты в дереве персонажа
	var stack: Array[Node] = [p]
	var cnt := 0
	while stack.size() > 0:
		var cur: Node = stack.pop_back()
		if cur is Skeleton3D:
			cnt += 1
			print("  скелет в дереве: ", cur.get_path(), " костей=",
				(cur as Skeleton3D).get_bone_count())
		for c in cur.get_children():
			stack.append(c)
	print("всего скелетов: ", cnt)

	# кости в меше
	var arrays: Array = (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var mx := 0
	for b in bones:
		mx = max(mx, b)
	print("max bone index в меше: ", mx, " (весов ненулевых: ",
		arrays[Mesh.ARRAY_WEIGHTS].count(1.0), ")")

	# применяем прыжок и смотрим, деформируется ли меш (AABB до/после)
	var aabb1 := mi.get_aabb()
	for i in 10:
		p._animate_skeleton(0.016, false, true)
		await process_frame
	var aabb2 := mi.get_aabb()
	print("AABB до прыжка: ", aabb1)
	print("AABB после прыжка: ", aabb2)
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
