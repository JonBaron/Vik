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
	# Rowing stroke keys (CrewAnimator cycles catch -> finish -> recover -> catch).
	"row_catch": {
		"UpperLeg": Vector3(-86, 0, 8), "LowerLeg": Vector3(78, 0, -4), "Foot": Vector3(-14, 0, 0),
		"Spine": Vector3(18, 0, 0), "Chest": Vector3(6, 0, 0), "Head": Vector3(-14, 0, 0),
		"UpperArm": Vector3(-122, 0, -10), "LowerArm": Vector3(-2, 0, 0),
	},
	"row_finish": {
		"UpperLeg": Vector3(-72, 0, 8), "LowerLeg": Vector3(50, 0, -4), "Foot": Vector3(-6, 0, 0),
		"Spine": Vector3(-16, 0, 0), "Chest": Vector3(-4, 0, 0), "Head": Vector3(14, 0, 0),
		"UpperArm": Vector3(-14, 0, -30), "LowerArm": Vector3(-112, 0, 0),
	},
	"row_recover": {
		"UpperLeg": Vector3(-79, 0, 8), "LowerLeg": Vector3(64, 0, -4), "Foot": Vector3(-10, 0, 0),
		"Spine": Vector3(-2, 0, 0), "Chest": Vector3(0, 0, 0), "Head": Vector3(8, 0, 0),
		"UpperArm": Vector3(-18, 0, -12), "LowerArm": Vector3(-58, 0, 0),
	},
	# Relaxed seated poses for rowers while the ship sails or lies still.
	"sit_lean_back": {
		"UpperLeg": Vector3(-78, 0, 9), "LowerLeg": Vector3(52, 0, -3), "Foot": Vector3(-8, 0, 0),
		"Spine": Vector3(-12, 0, 0), "Chest": Vector3(-6, 0, 0), "Head": Vector3(8, 0, 0),
		"UpperArm": Vector3(-12, 0, -4), "LowerArm": Vector3(-48, 0, 0),
	},
	"sit_elbows_on_knees": {
		"UpperLeg": Vector3(-90, 0, 10), "LowerLeg": Vector3(84, 0, -3),
		"Spine": Vector3(24, 0, 0), "Chest": Vector3(12, 0, 0), "Head": Vector3(-22, 0, 0),
		"UpperArm": Vector3(-58, 0, -4), "LowerArm": Vector3(-78, 0, 0),
	},
	"sit_turned": {
		"UpperLeg.L": Vector3(-88, 0, 5), "LowerLeg.L": Vector3(86, 0, -3),
		"UpperLeg.R": Vector3(-80, 0, -8), "LowerLeg.R": Vector3(64, 0, 3),
		"Spine": Vector3(2, 18, 0), "Chest": Vector3(0, 14, 0), "Head": Vector3(4, 26, 0),
		"UpperArm.L": Vector3(-30, 0, -6), "LowerArm.L": Vector3(-46, 0, 0),
		"UpperArm.R": Vector3(-8, 0, 4), "LowerArm.R": Vector3(-20, 0, 0),
	},
}
## Seated poses a rower may rest in while the oars are in.
const REST_POSES: Array[String] = ["sit", "sit_lean_back", "sit_elbows_on_knees", "sit_turned"]
## Seated poses lower the skeleton so the feet reach the floor; the person sits on its own
## "Seat" chest (HumanGenerator), get_meta("seat_height") tall, shown only in these poses.
const SEATED: Array[String] = [
	"sit", "row", "row_catch", "row_finish", "row_recover", "sit_lean_back", "sit_elbows_on_knees", "sit_turned",
]


static func names() -> Array:
	return POSES.keys()


static func apply(person: Node3D, pose: String) -> void:
	var sk := person.get_node("Skeleton") as Skeleton3D
	apply_rotations(sk, rotations(pose))
	sk.position.y = -float(person.get_meta("sit_drop", 0.0)) if pose in SEATED else 0.0
	var seat := person.get_node_or_null("Seat") as Node3D
	if seat:
		seat.visible = pose in SEATED
	person.set_meta("pose", pose)


static var _rotation_cache: Dictionary = {}


## Bone rotations of a pose, indexed like HumanSkeletonBuilder.BONE_NAMES (shared, do not modify).
static func rotations(pose: String) -> Array[Quaternion]:
	if not POSES.has(pose):
		pose = "stand"
	if _rotation_cache.has(pose):
		return _rotation_cache[pose]
	var out: Array[Quaternion] = []
	out.resize(HumanSkeletonBuilder.BONE_NAMES.size())
	out.fill(Quaternion.IDENTITY)
	var data: Dictionary = POSES[pose]
	for key: String in data:
		if not (key.ends_with(".L") or key.ends_with(".R")):
			var e: Vector3 = data[key]
			if HumanSkeletonBuilder.BONE_NAMES.has(key + ".L"):
				_put(out, key + ".L", e)
				_put(out, key + ".R", Vector3(e.x, -e.y, -e.z))
			else:
				_put(out, key, e)
	for key: String in data:
		if key.ends_with(".L") or key.ends_with(".R"):
			_put(out, key, data[key])
	_rotation_cache[pose] = out
	return out


static func apply_rotations(sk: Skeleton3D, rots: Array[Quaternion]) -> void:
	for i in rots.size():
		sk.set_bone_pose_rotation(i, rots[i])


static func _put(out: Array[Quaternion], bone: String, deg: Vector3) -> void:
	var idx := HumanSkeletonBuilder.BONE_NAMES.find(bone)
	if idx < 0:
		return
	out[idx] = Quaternion(Vector3.RIGHT, deg_to_rad(deg.x)) \
		* Quaternion(Vector3.BACK, deg_to_rad(deg.z)) \
		* Quaternion(Vector3.UP, deg_to_rad(deg.y))
