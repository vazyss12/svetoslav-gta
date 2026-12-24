extends SceneTree
# Патч man_rigged.scn: в ARRAY_BONES есть -1 (проявляется как 65535) для слотов
# с нулевым весом. Заменяем на 0, чтобы меш не читал мимо буфера костей.
# Запуск: Godot --windowed --path <проект> -s res://tools/fix_bones.gd

const PATH := "res://assets/man_rigged.scn"

func _init() -> void:
	var sc: PackedScene = load(PATH)
	if sc == null:
		print("FB FAIL: load null")
		quit(1)
		return
	var inst := sc.instantiate()
	root.add_child(inst)
	await process_frame

	var mi := _find_mesh(inst)
	if mi == null or not (mi.mesh is ArrayMesh):
		print("FB FAIL: mesh not found")
		quit(1)
		return

	var am := mi.mesh as ArrayMesh
	var arrays: Array = am.surface_get_arrays(0)
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var fixed := 0
	var bad_w := 0
	for i in bones.size():
		if bones[i] < 0 or bones[i] > 16:
			if wts[i] != 0.0:
				bad_w += 1
				wts[i] = 0.0
			bones[i] = 0
			fixed += 1
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = wts
	print("FB: исправлено слотов=", fixed, " из ", bones.size(), " (с ненулевым весом: ", bad_w, ")")

	var nm := ArrayMesh.new()
	for s in am.get_surface_count():
		var sa: Array = am.surface_get_arrays(s)
		if s == 0:
			sa[Mesh.ARRAY_BONES] = bones
			sa[Mesh.ARRAY_WEIGHTS] = wts
		nm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sa)
		var m := am.surface_get_material(s)
		if m != null:
			nm.surface_set_material(s, m)
	mi.mesh = nm

	var packed := PackedScene.new()
	var err := packed.pack(inst)
	if err != OK:
		print("FB FAIL: pack err=", err)
		quit(1)
		return
	err = ResourceSaver.save(packed, PATH)
	if err != OK:
		print("FB FAIL: save err=", err)
		quit(1)
		return

	# перепроверка (CACHE_MODE_REPLACE — иначе вернётся кэш старого ресурса)
	var re := (ResourceLoader.load(PATH, "", ResourceLoader.CACHE_MODE_REPLACE) as PackedScene).instantiate()
	root.add_child(re)
	await process_frame
	var mi2 := _find_mesh(re)
	var b2: PackedInt32Array = (mi2.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_BONES]
	var mx := -1
	for b in b2:
		if b > mx: mx = b
	print("FB ", "OK" if mx <= 16 else "FAIL", ": max индекс=", mx)
	quit(0 if mx <= 16 else 1)

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null
