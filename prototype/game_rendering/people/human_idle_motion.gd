class_name HumanIdleMotion
extends Node
## Each generated person owns its idle animation, including after reparenting ashore.
## CrewAnimator owns the skeleton only during active rowing.

const S = preload("res://game_rendering/people/human_skeleton_builder.gd")
const FULL_RATE_DISTANCE := 35.0
const MAX_DISTANCE := 140.0
var _time: float = 0.0
var _frame: int = 0
var _person: Node3D
var _skeleton: Skeleton3D
var _seed: float = 0.0
var _initialized := false


func _ready() -> void:
	_person = get_parent() as Node3D
	_skeleton = _person.get_node("Skeleton") as Skeleton3D
	if not _initialized:
		var identity: int = int(_person.get_meta("person_seed", hash(String(_person.get_path()))))
		_seed = float(posmod(identity, 997)) / 997.0
		_frame = posmod(identity, 3)
		_initialized = true


func _process(delta: float) -> void:
	_time += delta
	_frame += 1
	if not _person.is_visible_in_tree() or is_rowing(_person):
		return
	var camera := get_viewport().get_camera_3d()
	if camera:
		var distance := camera.global_position.distance_to(_person.global_position)
		if distance > MAX_DISTANCE or (distance > FULL_RATE_DISTANCE and _frame % 3 != 0):
			return
	var pose: String = _person.get_meta("pose", "stand")
	if pose.begins_with("row"):
		return
	apply_motion(_skeleton, pose, _time, _seed)


static func is_rowing(person: Node3D) -> bool:
	var parent := person.get_parent()
	return person.has_meta("rower") and parent != null and bool(parent.get_meta("rowing", false))


## Absolute rotations relative to the current base pose: no cumulative drift, no root motion.
static func apply_motion(sk: Skeleton3D, pose: String, time: float, phase_seed: float) -> void:
	var base := HumanPoses.rotations(pose)
	var t := time + phase_seed * 40.0
	var breath := sin(t * TAU / (3.4 + phase_seed)) * 0.025
	var look := sin(t * 0.23 + phase_seed * 6.0) * 0.35 + sin(t * 0.61 + phase_seed * 3.0) * 0.12
	var nod := sin(t * 0.41 + phase_seed * 4.0) * 0.06
	var sway := sin(t * 0.9 + phase_seed * 5.0) * 0.045
	var gesture := pow(maxf(0.0, sin(t * 0.32 + phase_seed * TAU)), 8.0)
	sk.set_bone_pose_rotation(S.CHEST, base[S.CHEST] * Quaternion(Vector3.RIGHT, breath))
	sk.set_bone_pose_rotation(S.HEAD, base[S.HEAD] * Quaternion(Vector3.UP, look) * Quaternion(Vector3.RIGHT, nod))
	sk.set_bone_pose_rotation(S.UPPER_ARM_L, base[S.UPPER_ARM_L] * Quaternion(Vector3.RIGHT, sway))
	sk.set_bone_pose_rotation(S.UPPER_ARM_R, base[S.UPPER_ARM_R] * Quaternion(Vector3.RIGHT, -sway * 0.8))
	var arm_motion := gesture * 0.15
	if pose == "steer" or pose == "sit_elbows_on_knees" or pose == "hands_on_hips":
		arm_motion = 0.0
	sk.set_bone_pose_rotation(S.LOWER_ARM_L, base[S.LOWER_ARM_L] * Quaternion(Vector3.RIGHT, -arm_motion))
	sk.set_bone_pose_rotation(S.LOWER_ARM_R, base[S.LOWER_ARM_R] * Quaternion(Vector3.RIGHT, arm_motion * 0.3))
