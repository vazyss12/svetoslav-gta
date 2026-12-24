extends SceneTree
# Инспекция модели: структура узлов, поверхности меша, рост, материалы.
# Запуск: Godot --headless --path <проект> -s res://tools/inspect_bogdan.gd

const IN_PATH := "res://assets/bogdan.glb"

func _init() -> void:
	var ps := load(IN_PATH) as PackedScene
	if ps == null:
		print("INSPECT FAIL: не удалось загрузить ", IN_PATH)
		quit(1)
		return
	var inst := ps.instantiate()
	root.add_child(inst)
	print("INSPECT: корень=", inst.name, " тип=", inst.get_class())
	_dump(inst, 0)

	# общий AABB и рост
	var aabb := _collect_aabb(inst)
	print("INSPECT: AABB pos=", aabb.position, " size=", aabb.size)
	print("INSPECT: рост=", snappedf(aabb.size.y, 0.001), " центр XZ=", Vector2(aabb.get_center().x, aabb.get_center().z))

	# поверхности мешей
	var stack: Array[Node] = [inst]
	while stack.size() > 0:
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var mesh := mi.mesh
			print("MESH: ", mi.name, " surfaces=", 0 if mesh == null else mesh.get_surface_count(),
				" mat_override=", mi.material_override != null)
			if mesh != null:
				for s in mesh.get_surface_count():
					var arrays := mesh.surface_get_arrays(s)
					var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
					var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
					var mat := mesh.surface_get_material(s)
					print("  surf ", s, ": verts=", verts.size(),
						" bones=", bones.size(),
						" mat=", mat.name if mat else "null",
						" colors=", (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).size())
		for child in cur.get_children():
			stack.append(child)
	quit(0)

func _dump(n: Node, depth: int) -> void:
	var pad = ""
	for i in depth:
		pad += "  "
	var extra := ""
	if n is Node3D:
		extra = " pos=%s rot=%s scale=%s" % [(n as Node3D).position, (n as Node3D).rotation, (n as Node3D).scale]
	print(pad, n.name, " [", n.get_class(), "]", extra)
	for c in n.get_children():
		_dump(c, depth + 1)

func _collect_aabb(root_node: Node3D) -> AABB:
	var found := false
	var result := AABB()
	var stack: Array[Node] = [root_node]
	while stack.size() > 0:
		var current: Node = stack.pop_back()
		if current is MeshInstance3D:
			var mi := current as MeshInstance3D
			var aabb := mi.get_aabb()
			var xf: Transform3D = root_node.global_transform.affine_inverse() * mi.global_transform
			for i in range(8):
				var corner := Vector3(
					aabb.position.x + aabb.size.x * float(i & 1),
					aabb.position.y + aabb.size.y * float((i >> 1) & 1),
					aabb.position.z + aabb.size.z * float((i >> 2) & 1)
				)
				var p: Vector3 = xf * corner
				if not found:
					result = AABB(p, Vector3.ZERO)
					found = true
				else:
					result = result.expand(p)
		for child in current.get_children():
			stack.append(child)
	return result
