class_name HumanGenerator
extends RefCounted
## Creates a procedurally modelled, posable person (Node3D "Person" with a Skeleton3D and
## one skinned, softly shaded mesh). The node's origin is on the floor between the feet, facing +Z.
## Usable anywhere in the game: ship crews, villages, buildings.

static var _material: StandardMaterial3D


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
	HumanPoses.apply(person, pose)
	return person


static func random_person(rng: RandomNumberGenerator, kind: String, pose := "stand") -> Node3D:
	return create_person(HumanBodyParams.random(rng, kind), pose)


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
