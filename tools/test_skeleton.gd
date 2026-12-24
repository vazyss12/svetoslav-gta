extends SceneTree

func _init() -> void:
	var all_ok := true
	for skin_name in ["ya", "default", "bogdan"]:
		var ok := await _test_skin(skin_name)
		if not ok:
			all_ok = false
	print("RESULT: ", "ALL OK" if all_ok else "FAIL")
	quit(0 if all_ok else 1)

func _test_skin(skin_name: String) -> bool:
	var p = preload("res://scripts/player_character.gd").new()
	root.add_child(p)
	p.apply_skin(skin_name)
	for i in 5:
		await process_frame
	var skel = p.get("_skeleton") as Skeleton3D
	var bidx = p.get("_bone_idx")
	if skel == null:
		print("TEST FAIL [", skin_name, "]: skeleton not found")
		p.queue_free()
		return false
	print("TEST [", skin_name, "]: bones=", bidx.size())
	for i in 60:
		p._walk_phase += 0.016 * 8.0
		p._swing = 1.0
		p._animate_skeleton(0.016, true, false)
	var iu = bidx["LeftUpLeg"]
	var ir = bidx["RightUpLeg"]
	var ia = bidx["LeftUpperArm"]
	print("  WALK: L.UpLeg=", skel.get_bone_pose_rotation(iu), " R.UpLeg=", skel.get_bone_pose_rotation(ir), " L.Arm=", skel.get_bone_pose_rotation(ia))
	for i in 60:
		p._animate_skeleton(0.016, false, false)
	print("  IDLE: L.UpLeg=", skel.get_bone_pose_rotation(iu))
	for i in 30:
		p._animate_skeleton(0.016, false, true)
	print("  JUMP: L.UpLeg=", skel.get_bone_pose_rotation(iu))
	var ok = skel.get_bone_pose_rotation(iu) != Quaternion.IDENTITY
	print("TEST [", skin_name, "]: ", "OK" if ok else "FAIL")
	p.queue_free()
	return ok
