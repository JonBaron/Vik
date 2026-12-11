class_name HumanGenerator
extends RefCounted
## Creates a procedurally modelled, posable person (Node3D "Person" with a Skeleton3D and
## one skinned, softly shaded mesh). The node's origin is on the floor between the feet, facing +Z.
## Seated poses show the figure's own "Seat", a plain chest from the soles to the seat.
## Usable anywhere in the game: ship crews, villages, buildings.

static var _material: StandardMaterial3D
static var _seat_material: StandardMaterial3D
const SEAT_SIZE := Vector2(0.34, 0.32)  ## Width (x) and depth (z) of the seat chest.
const SEAT_BACK: float = 0.06  ## The chest sits this far behind the feet, under the hips.


## Age as far as a lifecycle figure shows it (HumanBodyParams.for_lifecycle): every year while growing
## up, the same from 18 to 40, then in 5-year steps as hair greys and height drops. Figures of real
## people are rebuilt only when this changes.
static func visual_age(age: float) -> int:
	if age < 18.0:
		return int(age)
	if age < 40.0:
		return 18
	return 40 + int((age - 40.0) / 5.0) * 5


static func create_person(params: HumanBodyParams, pose := "stand") -> Node3D:
	var j := HumanSkeletonBuilder.compute(params)
	var person := Node3D.new()
	person.name = "Person"
	var sk := HumanSkeletonBuilder.build(j)
	person.add_child(sk)
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = HumanMeshBuilder.build(params, j)
	body.material_override = _shared_material()
	sk.add_child(body)
	body.skeleton = NodePath("..")
	body.skin = sk.create_skin_from_rest_transforms()
	var H: float = j["H"]
	var thigh := 0.05 * H * lerpf(0.9, 1.2, params.build)
	person.set_meta("height", H)
	person.set_meta("sit_drop", j["hip_joint_y"] - j["knee_y"])
	person.set_meta("seat_height", j["knee_y"] - thigh * 0.9)
	person.add_child(_seat(person.get_meta("seat_height")))
	HumanPoses.apply(person, pose)
	var idle := HumanIdleMotion.new()
	idle.name = "IdleMotion"
	person.add_child(idle)
	return person


static func random_person(rng: RandomNumberGenerator, kind: String, pose := "stand") -> Node3D:
	return create_person(HumanBodyParams.random(rng, kind), pose)


static func _seat(height: float) -> MeshInstance3D:
	var seat := MeshInstance3D.new()
	seat.name = "Seat"
	var box := BoxMesh.new()
	box.size = Vector3(SEAT_SIZE.x, height, SEAT_SIZE.y)
	seat.mesh = box
	seat.position = Vector3(0.0, height * 0.5, -SEAT_BACK)
	if _seat_material == null:
		_seat_material = StandardMaterial3D.new()
		_seat_material.albedo_color = Color("#6b4a30")
		_seat_material.roughness = 0.9
	seat.material_override = _seat_material
	seat.visible = false
	return seat


static func _shared_material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.roughness = 0.9
		_material.metallic_specular = 0.2
	return _material


## Existing random_person and create_person APIs remain unchanged.
static func lifecycle_person(person_seed: int, age: float, sex: String, traits: Dictionary = {}, household_seed: int = 0, pose := "stand") -> Node3D:
	var params := HumanBodyParams.for_lifecycle(person_seed, age, sex, traits, household_seed)
	var node := create_person(params, pose)
	node.set_meta("person_seed", person_seed)
	node.set_meta("age", age)
	return node
