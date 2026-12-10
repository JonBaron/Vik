class_name CrewAnimator
extends Node
## Brings a ship's crew to life. While the ship rows, the rowers pull in one shared stroke
## (catch -> drive -> finish -> recovery) and every oar follows its rower's hands; while it
## sails or lies still they rest in their relaxed seated poses. Everyone breathes and looks
## around a little. Lives as a child of the ship's "Crew" node; ShipCrewPlacer.set_rowing
## switches the state.

const S = preload("res://game_rendering/people/human_skeleton_builder.gd")

const STROKE_PERIOD: float = 2.6
## Share of the stroke spent pulling (blade in the water); the rest is the recovery.
const DRIVE_SHARE: float = 0.42
const GRIP_SAMPLES: int = 32
## Closer than this the crew is animated every frame, farther only every third frame.
const FULL_RATE_DISTANCE: float = 90.0
const MAX_DISTANCE: float = 450.0

var _time: float = 0.0
var _frame: int = 0
var _people: Array[Dictionary] = []
var _child_count: int = -1
var _rowing: bool = false
var _stroke := []


func _ready() -> void:
	_time = randf() * STROKE_PERIOD
	_frame = randi() % 3
	_stroke = [HumanPoses.rotations("row_catch"), HumanPoses.rotations("row_finish"),
		HumanPoses.rotations("row_recover")]


## Roster replacements can preserve the child count while invalidating cached nodes.
func refresh() -> void:
	_people.clear()
	_child_count = -1


func _process(delta: float) -> void:
	var crew := get_parent() as Node3D
	if crew == null or not crew.is_visible_in_tree():
		return
	_time += delta
	_frame += 1
	var cam := get_viewport().get_camera_3d()
	if cam:
		var dist := cam.global_position.distance_to(crew.global_position)
		if dist > MAX_DISTANCE or (dist > FULL_RATE_DISTANCE and _frame % 3 != 0):
			return
	if crew.get_child_count() != _child_count or _has_invalid_people():
		_collect(crew)
	var rowing: bool = crew.get_meta("rowing", false)
	if rowing != _rowing:
		_rowing = rowing
		for e in _people:
			e.base = HumanPoses.rotations(e.node.get_meta("pose", "stand"))
	var phase := fposmod(_time / STROKE_PERIOD, 1.0)
	var stroke: Array[Quaternion] = []
	if _rowing:
		stroke = stroke_rotations(phase)
	for e in _people:
		if _rowing and e.rower:
			HumanPoses.apply_rotations(e.sk, stroke)
			_aim_oar(e, phase)
		else:
			_idle(e)


## Bone rotations at a point (0..1) of the stroke: an eased pull from catch to finish, then a
## curved recovery back to the catch with row_recover as its control pose.
func stroke_rotations(phase: float) -> Array[Quaternion]:
	var out: Array[Quaternion] = []
	out.resize(S.BONE_NAMES.size())
	var catch_r: Array[Quaternion] = _stroke[0]
	var finish_r: Array[Quaternion] = _stroke[1]
	var recover_r: Array[Quaternion] = _stroke[2]
	if phase < DRIVE_SHARE:
		var f := smoothstep(0.0, 1.0, phase / DRIVE_SHARE)
		for i in out.size():
			out[i] = catch_r[i].slerp(finish_r[i], f)
	else:
		var f := smoothstep(0.0, 1.0, (phase - DRIVE_SHARE) / (1.0 - DRIVE_SHARE))
		for i in out.size():
			out[i] = finish_r[i].slerp(recover_r[i], f).slerp(recover_r[i].slerp(catch_r[i], f), f)
	return out


func _has_invalid_people() -> bool:
	for e in _people:
		if not is_instance_valid(e.node) or not is_instance_valid(e.sk) or e.node.get_parent() != get_parent():
			return true
	return false


func _collect(crew: Node3D) -> void:
	_people.clear()
	_child_count = crew.get_child_count()
	var oars := crew.get_parent().get_node_or_null("Oars") as Node3D
	for c in crew.get_children():
		if not c is Node3D or not c.visible:
			continue
		var sk := c.get_node_or_null("Skeleton") as Skeleton3D
		if sk == null:
			continue
		var e := {
			"node": c, "sk": sk, "rower": c.has_meta("rower"), "oar": null, "grips": PackedVector3Array(),
			"seed": float(absi(hash(String(c.name))) % 997) / 997.0,
			"base": HumanPoses.rotations(c.get_meta("pose", "stand")),
		}
		if e.rower and oars:
			var parts := String(c.name).split("_")
			var idx := int(parts[2]) * 2 + (0 if parts[1] == "S" else 1)
			if idx < oars.get_child_count():
				e.oar = oars.get_child(idx)
		_people.append(e)


## Small additive motion on top of the person's pose: breathing, looking around, arm sway.
func _idle(e: Dictionary) -> void:
	var sk: Skeleton3D = e.sk
	var base: Array[Quaternion] = e.base
	var sd: float = e.seed
	var t := _time + sd * 40.0
	var breath := sin(t * TAU / (3.4 + sd)) * 0.025
	sk.set_bone_pose_rotation(S.CHEST, base[S.CHEST] * Quaternion(Vector3.RIGHT, breath))
	var look := sin(t * 0.23 + sd * 6.0) * 0.35 + sin(t * 0.61 + sd * 3.0) * 0.12
	var nod := sin(t * 0.41 + sd * 4.0) * 0.06
	sk.set_bone_pose_rotation(S.HEAD, base[S.HEAD] * Quaternion(Vector3.UP, look) * Quaternion(Vector3.RIGHT, nod))
	var sway := sin(t * 0.9 + sd * 5.0) * 0.035
	sk.set_bone_pose_rotation(S.UPPER_ARM_L, base[S.UPPER_ARM_L] * Quaternion(Vector3.RIGHT, sway))
	sk.set_bone_pose_rotation(S.UPPER_ARM_R, base[S.UPPER_ARM_R] * Quaternion(Vector3.RIGHT, -sway * 0.8))


func _aim_oar(e: Dictionary, phase: float) -> void:
	var oar: Node3D = e.oar
	if oar == null or not oar.is_visible_in_tree():
		return
	if e.grips.is_empty():
		e.grips = _grip_samples(e)
	var grips: PackedVector3Array = e.grips
	var x := phase * GRIP_SAMPLES
	var i := int(x) % GRIP_SAMPLES
	var grip := grips[i].lerp(grips[(i + 1) % GRIP_SAMPLES], x - floorf(x))
	var z := (oar.position - grip).normalized()
	var side := Vector3.UP.cross(z).normalized()
	oar.basis = Basis(side, z.cross(side), z)


## The rower's hand midpoint through the stroke, in the space of the oars' parent.
func _grip_samples(e: Dictionary) -> PackedVector3Array:
	var person: Node3D = e.node
	var sk: Skeleton3D = e.sk
	var oar: Node3D = e.oar
	var to_oars: Transform3D = (oar.get_parent() as Node3D).global_transform.affine_inverse() * person.global_transform * sk.transform
	var out := PackedVector3Array()
	for k in GRIP_SAMPLES:
		HumanPoses.apply_rotations(sk, stroke_rotations(float(k) / GRIP_SAMPLES))
		sk.force_update_all_bone_transforms()
		var mid := (sk.get_bone_global_pose(S.HAND_L).origin + sk.get_bone_global_pose(S.HAND_R).origin) * 0.5
		out.append(to_oars * mid)
	return out
