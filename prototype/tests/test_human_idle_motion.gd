extends "res://tests/test_suite.gd"

func _run_tests() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var person := HumanGenerator.random_person(rng, "crew", "sit_lean_back")
	var crew := Node3D.new()
	add_child(crew)
	crew.add_child(person)
	var idle := person.get_node_or_null("IdleMotion") as HumanIdleMotion
	check(idle != null, "Generated people have idle animation")
	var sk := person.get_node("Skeleton") as Skeleton3D
	var head := HumanSkeletonBuilder.HEAD
	var original_transform := person.transform
	var original_hips := sk.get_bone_pose_rotation(HumanSkeletonBuilder.HIPS)
	var original_leg := sk.get_bone_pose_rotation(HumanSkeletonBuilder.UPPER_LEG_L)
	HumanIdleMotion.apply_motion(sk, "sit_lean_back", 1.0, 0.2)
	var first := sk.get_bone_pose_rotation(head)
	HumanIdleMotion.apply_motion(sk, "sit_lean_back", 6.0, 0.2)
	check(not first.is_equal_approx(sk.get_bone_pose_rotation(head)), "Head moves over time")
	HumanIdleMotion.apply_motion(sk, "sit_lean_back", 1.0, 0.2)
	check(first.is_equal_approx(sk.get_bone_pose_rotation(head)), "No accumulated rotation drift")
	check_eq(person.transform, original_transform, "Idle has no root motion")
	check(original_hips.is_equal_approx(sk.get_bone_pose_rotation(HumanSkeletonBuilder.HIPS)), "Hips stay seated")
	check(original_leg.is_equal_approx(sk.get_bone_pose_rotation(HumanSkeletonBuilder.UPPER_LEG_L)), "Legs stay planted")
	check((person.get_node("Seat") as Node3D).visible, "Chest stays visible")
	person.set_meta("rower", true)
	crew.set_meta("rowing", true)
	check(HumanIdleMotion.is_rowing(person), "Active rowers belong to stroke animator")
	crew.set_meta("rowing", false)
	check(not HumanIdleMotion.is_rowing(person), "Resting rowers use idle motion")
	crew.set_meta("rowing", true)
	person.reparent(self)
	HumanPoses.apply(person, "stand")
	check(not HumanIdleMotion.is_rowing(person), "Ashore crew animates independently")
	check(not (person.get_node("Seat") as Node3D).visible, "Standing hides chest")
	person.free()
	crew.free()
