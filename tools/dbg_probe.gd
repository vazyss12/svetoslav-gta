extends SceneTree
# Пробник: почему поза не применяется. Печатает _skeleton/_bone_idx
# и повороты костей после idle/jump циклов, по кадрам.
# Оконный режим: Godot --path <проект> -s res://tools/dbg_probe.gd

func _init() -> void:
	var p = preload("res://scripts/player_character.gd").new()
	root.add_child(p)
	p.apply_skin("bogdan")

	for f in 12:
		await process_frame
		print("кадр ", f, ": _skeleton=", p._skeleton != null,
			" костей_в_map=", p._bone_idx.size(),
			" model_ok=", p._model != null and is_instance_valid(p._model))

	print("--- idle 40 ---")
	for i in 40:
		p._animate_skeleton(0.016, false, false)
		await process_frame
	_print_bones(p, "после idle")

	print("--- jump 10 ---")
	for i in 10:
		p._animate_skeleton(0.016, false, true)
		await process_frame
	_print_bones(p, "после jump")

	print("--- jump ещё 10 ---")
	for i in 10:
		p._animate_skeleton(0.016, false, true)
		await process_frame
	_print_bones(p, "после jump2")

	quit(0)

func _print_bones(p, tag: String) -> void:
	var sk = p._skeleton
	if sk == null:
		print(tag, ": СКЕЛЕТА НЕТ")
		return
	var line := tag + ": "
	for bn in ["LeftUpperArm", "RightUpperArm", "LeftUpLeg", "RightUpLeg", "Spine"]:
		if p._bone_idx.has(bn):
			var i: int = p._bone_idx[bn]
			line += bn + "=" + "%.3f" % sk.get_bone_pose_rotation(i).get_euler().x + "  "
		else:
			line += bn + "=НЕТ  "
	print(line)
	print("  _bone_target=", p._bone_target)
