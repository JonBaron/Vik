class_name HumanPoses
extends RefCounted
## Static poses for HumanGenerator people, as bone rotations in degrees:
## x = flex (negative swings a limb forward, positive bends the knee / leans the spine
## forward), y = twist about the bone, z = abduction (positive moves a left limb outward).
## Keys without .L/.R apply to both sides, mirrored. Later animations can blend between these.

const POSES: Dictionary = {
	"stand": {
		"UpperArm": Vector3(-3, 0, -2), "LowerArm": Vector3(-12, 0, 0), "Head": Vector3(3, 0, 0),
	},
	"walk": {
		"UpperLeg.L": Vector3(-24, 0, 0), "LowerLeg.L": Vector3(10, 0, 0), "Foot.L": Vector3(-6, 0, 0),
		"UpperLeg.R": Vector3(16, 0, 0), "LowerLeg.R": Vector3(32, 0, 0), "Foot.R": Vector3(10, 0, 0),
		"UpperArm.L": Vector3(18, 0, -2), "LowerArm.L": Vector3(-12, 0, 0),
		"UpperArm.R": Vector3(-22, 0, 2), "LowerArm.R": Vector3(-30, 0, 0),
		"Hips": Vector3(0, -6, 0), "Chest": Vector3(2, 8, 0), "Head": Vector3(2, 0, 0),
	},
	"hands_on_hips": {
		"UpperArm": Vector3(5, -90, 45), "LowerArm": Vector3(-110, 0, 0), "Head": Vector3(-2, 0, 0),
		"UpperLeg": Vector3(0, 0, 4),
	},
	"point": {
		"UpperArm.L": Vector3(5, -90, 45), "LowerArm.L": Vector3(-110, 0, 0),
		"UpperArm.R": Vector3(-86, 0, -6), "LowerArm.R": Vector3(-4, 0, 0),
		"Chest": Vector3(0, -8, 0), "Head": Vector3(0, -10, 0),
	},
	"wave": {
		"UpperArm.L": Vector3(-3, 0, -2), "LowerArm.L": Vector3(-12, 0, 0),
		"UpperArm.R": Vector3(0, 0, -150), "LowerArm.R": Vector3(-30, 0, 0),
		"Head": Vector3(-4, -8, 0),
	},
	"steer": {
		"UpperArm.L": Vector3(-3, 0, -2), "LowerArm.L": Vector3(-12, 0, 0),
		"UpperArm.R": Vector3(-25, 0, -38), "LowerArm.R": Vector3(-55, 0, 0),
		"Chest": Vector3(0, -6, 0), "Head": Vector3(0, 10, 0),
		"UpperLeg": Vector3(0, 0, 5),
	},
	"sit": {
		"UpperLeg": Vector3(-88, 0, 5), "LowerLeg": Vector3(86, 0, -3),
		"Spine": Vector3(6, 0, 0), "Chest": Vector3(4, 0, 0), "Head": Vector3(6, 0, 0),
		"UpperArm": Vector3(-28, 0, -4), "LowerArm": Vector3(-50, 0, 0),
	},
	"row": {
		"UpperLeg": Vector3(-78, 0, 8), "LowerLeg": Vector3(62, 0, -4), "Foot": Vector3(-10, 0, 0),
		"Spine": Vector3(-12, 0, 0), "Chest": Vector3(-4, 0, 0), "Head": Vector3(14, 0, 0),
		"UpperArm": Vector3(-62, 0, -12), "LowerArm": Vector3(-26, 0, 0),
	},
}
## Seated poses lower the skeleton so the feet reach the floor; the person sits on
## something of height get_meta("seat_height").
const SEATED: Array[String] = ["sit", "row"]


static func names() -> Array:
	return POSES.keys()


static func apply(person: Node3D, pose: String) -> void:
	var sk := person.get_node("Skeleton") as Skeleton3D
	for i in sk.get_bone_count():
		sk.set_bone_pose_rotation(i, Quaternion.IDENTITY)
	var data: Dictionary = POSES.get(pose, POSES["stand"])
	for key: String in data:
		if not (key.ends_with(".L") or key.ends_with(".R")):
			var e: Vector3 = data[key]
			if sk.find_bone(key + ".L") >= 0:
				_set_bone(sk, key + ".L", e)
				_set_bone(sk, key + ".R", Vector3(e.x, -e.y, -e.z))
			else:
				_set_bone(sk, key, e)
	for key: String in data:
		if key.ends_with(".L") or key.ends_with(".R"):
			_set_bone(sk, key, data[key])
	sk.position.y = -float(person.get_meta("sit_drop", 0.0)) if pose in SEATED else 0.0
	person.set_meta("pose", pose)


static func _set_bone(sk: Skeleton3D, bone: String, deg: Vector3) -> void:
	var idx := sk.find_bone(bone)
	if idx < 0:
		return
	var q := Quaternion(Vector3.RIGHT, deg_to_rad(deg.x)) \
		* Quaternion(Vector3.BACK, deg_to_rad(deg.z)) \
		* Quaternion(Vector3.UP, deg_to_rad(deg.y))
	sk.set_bone_pose_rotation(idx, q)
