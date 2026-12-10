class_name HumanSkeletonBuilder
extends RefCounted
## Joint layout and Skeleton3D for a HumanBodyParams body. Model space: feet on y = 0,
## facing +Z, the person's left side is +X. All bone rests have identity bases, so pose
## rotations are expressed in the parent's (rest = model) axes.

enum {
	HIPS, SPINE, CHEST, NECK, HEAD,
	UPPER_ARM_L, LOWER_ARM_L, HAND_L, UPPER_ARM_R, LOWER_ARM_R, HAND_R,
	UPPER_LEG_L, LOWER_LEG_L, FOOT_L, UPPER_LEG_R, LOWER_LEG_R, FOOT_R,
}

const BONE_NAMES: Array[String] = [
	"Hips", "Spine", "Chest", "Neck", "Head",
	"UpperArm.L", "LowerArm.L", "Hand.L", "UpperArm.R", "LowerArm.R", "Hand.R",
	"UpperLeg.L", "LowerLeg.L", "Foot.L", "UpperLeg.R", "LowerLeg.R", "Foot.R",
]
const BONE_PARENTS: Array[int] = [-1, 0, 1, 2, 3, 2, 5, 6, 2, 8, 9, 0, 11, 12, 0, 14, 15]

const ARM_REST_SPLAY_DEG: float = 8.0


## Joint positions (keyed by bone name) and body measurements used by the mesh builder.
static func compute(p: HumanBodyParams) -> Dictionary:
	var H := p.height
	var m := p.maturity
	var f := p.femininity
	var j := {}
	j["H"] = H
	var hh := H * lerpf(0.2, 0.138, pow(m, 0.8))
	j["head_h"] = hh
	j["chin_y"] = H - hh
	j["neck_base_y"] = H - hh - H * lerpf(0.022, 0.038, m)
	j["shoulder_y"] = j["neck_base_y"] - H * 0.014
	j["hip_joint_y"] = H * lerpf(0.4, 0.487, m) * (1.0 - 0.012 * f)
	j["ankle_y"] = H * 0.045
	j["knee_y"] = j["ankle_y"] + (j["hip_joint_y"] - j["ankle_y"]) * 0.48
	j["hips_y"] = j["hip_joint_y"] + H * 0.035
	j["spine_y"] = j["hips_y"] + (j["shoulder_y"] - j["hips_y"]) * 0.3
	j["chest_y"] = j["hips_y"] + (j["shoulder_y"] - j["hips_y"]) * 0.62
	j["head_z"] = H * 0.008

	j["Hips"] = Vector3(0, j["hips_y"], 0)
	j["Spine"] = Vector3(0, j["spine_y"], 0)
	j["Chest"] = Vector3(0, j["chest_y"], 0)
	j["Neck"] = Vector3(0, j["neck_base_y"], -H * 0.006)
	j["Head"] = Vector3(0, j["chin_y"] + hh * 0.12, 0)

	var shoulder_x := H * lerpf(0.112, 0.099, f) * lerpf(0.92, 1.0, m)
	var upper_arm := H * 0.172 * lerpf(0.93, 1.0, m)
	var fore_arm := H * 0.15 * lerpf(0.93, 1.0, m)
	j["hand_len"] = H * 0.104 * lerpf(0.95, 1.0, m)
	var hip_x := H * 0.05 * (1.0 + 0.1 * f)
	var splay := deg_to_rad(ARM_REST_SPLAY_DEG)
	for side in [1.0, -1.0]:
		var sfx := ".L" if side > 0.0 else ".R"
		var dir := Vector3(side * sin(splay), -cos(splay), 0.0)
		var shoulder := Vector3(side * shoulder_x, j["shoulder_y"] - H * 0.02, -H * 0.004)
		var elbow := shoulder + dir * upper_arm
		var wrist := elbow + dir * fore_arm
		j["UpperArm" + sfx] = shoulder
		j["LowerArm" + sfx] = elbow
		j["Hand" + sfx] = wrist
		j["arm_dir" + sfx] = dir
		j["UpperLeg" + sfx] = Vector3(side * hip_x, j["hip_joint_y"], 0)
		j["LowerLeg" + sfx] = Vector3(side * hip_x * 0.95, j["knee_y"], 0)
		j["Foot" + sfx] = Vector3(side * hip_x * 0.9, j["ankle_y"], -H * 0.004)
	return j


static func build(j: Dictionary) -> Skeleton3D:
	var sk := Skeleton3D.new()
	sk.name = "Skeleton"
	for bone_name in BONE_NAMES:
		sk.add_bone(bone_name)
	for i in BONE_NAMES.size():
		var parent := BONE_PARENTS[i]
		var pos: Vector3 = j[BONE_NAMES[i]]
		if parent >= 0:
			sk.set_bone_parent(i, parent)
			pos -= j[BONE_NAMES[parent]]
		sk.set_bone_rest(i, Transform3D(Basis(), pos))
	sk.reset_bone_poses()
	return sk
