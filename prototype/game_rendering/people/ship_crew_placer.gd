class_name ShipCrewPlacer
extends RefCounted
## Places crew on an already-generated ship. Uses ship design/curve data for positions;
## people are created by HumanGenerator (game-wide people system). Rowers sit on sea
## chests facing the stern and switch between resting and rowing with set_rowing().

const ROWER_REACH: float = 0.35  ## Rower sits this far toward the bow from his oar pivot.
const BLADE_WATER_Y: float = 0.0   ## Blade centre at (or below) the waterline in ship space.
const MAX_SEAT_RAISE: float = 0.08
const DECK_POSES: Array[String] = ["stand", "stand", "hands_on_hips"]


## Place crew on ship: creates a "Crew" node and adds people at computed positions.
static func place_crew_on_ship(ship: Node3D, design: ShipDesignParams, cd: ShipCurveData,
		chest_mat: Material = null) -> void:
	var crew = Node3D.new()
	crew.name = "Crew"
	var rng := RandomNumberGenerator.new()
	rng.randomize()

	var deck_y := HullMeshGenerator.deck_surface_y(cd, design.beam)

	var dims = ShipDesignParams.calculate_dimensions(design.rib_count)
	var deck_crew: int = dims["deck_crew"]

	var stern_x = cd.stern_top.x
	var bow_x = cd.bow_top.x
	var ship_length = bow_x - stern_x
	var rower_center_x = (stern_x + bow_x) * 0.5
	# Compress crew placement 10% more toward mast (span = 90% of previous 90%)
	var compress = 0.9 * 0.9  # 0.81
	var rower_span = ship_length * 0.8 * compress
	var rower_start_x = rower_center_x - rower_span * 0.5
	var rower_end_x = rower_center_x + rower_span * 0.5
	# Styrmann and jarl 10% toward mast from previous positions
	var styrmann_x = lerp(stern_x + ship_length * 0.09, rower_center_x, 0.1)
	var jarl_x = lerp(bow_x - ship_length * 0.09, rower_center_x, 0.1)

	# Styrmann (captain) at stern, hand on the steering oar (starboard)
	var styrmann := HumanGenerator.random_person(rng, "man", "steer")
	styrmann.name = "Styrmann"
	styrmann.position = Vector3(styrmann_x, deck_y, 0)
	styrmann.rotation.y = deg_to_rad(90.0)
	crew.add_child(styrmann)

	# Additional officers only on larger hulls.
	for i in range(1, int(dims.helmsmen)):
		var helper := HumanGenerator.random_person(rng, "man", "stand")
		helper.name = "HelmCrew_%d" % i
		helper.position = Vector3(styrmann_x + 0.65, deck_y, -0.25)
		helper.rotation.y = deg_to_rad(90.0)
		crew.add_child(helper)
	for i in range(int(dims.bow_crew)):
		var lookout := HumanGenerator.random_person(rng, "man", "point" if i == 0 else "stand")
		lookout.name = "BowCrew_%d" % i
		lookout.position = Vector3(jarl_x - float(i) * 0.65, deck_y, 0.0)
		lookout.rotation.y = deg_to_rad(90.0)
		crew.add_child(lookout)

	if chest_mat == null:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("#6b4a30")
		mat.roughness = 0.9
		chest_mat = mat

	# Rowers on sea chests, one pair per oar station, facing the stern
	var stations := ShipAccessoryGenerator.oar_stations(design, cd)
	for i in stations.size():
		var st: Vector3 = stations[i]
		for side in [1.0, -1.0]:
			var rest_pose: String = HumanPoses.REST_POSES[rng.randi() % HumanPoses.REST_POSES.size()]
			var rower := HumanGenerator.random_person(rng, "crew", rest_pose)
			rower.name = "Rower_%s_%d" % ["S" if side > 0.0 else "P", i]  # styrbord = +Z, babord = -Z
			rower.set_meta("rest_pose", rest_pose)
			rower.position = Vector3(st.x + ROWER_REACH, deck_y, side * st.z * 0.55)
			rower.rotation.y = deg_to_rad(-90.0)
			rower.set_meta("rower", true)
			var pivot := Vector3(st.x, st.y, side * st.z)
			var raise := _seat_raise_for_blade(rower, pivot, ShipAccessoryGenerator.oar_length_for(design))
			rower.position.y += raise
			crew.add_child(rower)
			crew.add_child(_sea_chest(rower, chest_mat, raise))

	# Deck crew (center, uses compressed rower range)
	if deck_crew > 0:
		var crew_start_x = lerp(rower_center_x, rower_start_x, 0.6)
		var crew_end_x = lerp(rower_center_x, rower_end_x, 0.6)
		var rows = ceil(float(deck_crew) / 2.0)
		var per_row = 2

		var crew_idx = 0
		for row_i in range(int(rows)):
			var row_t = float(row_i + 0.5) / float(rows) if rows > 1 else 0.5
			var row_x = lerp(crew_start_x, crew_end_x, row_t)

			for col_i in range(per_row):
				if crew_idx >= deck_crew:
					break
				var z_offset = (col_i - 0.5) * 0.6
				var pose: String = DECK_POSES[rng.randi() % DECK_POSES.size()]
				var deck_fig := HumanGenerator.random_person(rng, "crew", pose)
				deck_fig.name = "DeckCrew_%d" % crew_idx
				deck_fig.position = Vector3(row_x, deck_y, z_offset)
				deck_fig.rotation.y = deg_to_rad(90.0 + rng.randf_range(-35.0, 35.0))
				crew.add_child(deck_fig)
				crew_idx += 1

	var animator := CrewAnimator.new()
	animator.name = "CrewAnimator"
	crew.add_child(animator)
	ship.add_child(crew)


## Points every oar's handle at its rower's hands in the rowing pose. Oars are children of
## "Oars" in pairs per station (starboard, port), matching Rower_S_i / Rower_P_i.
static func aim_oars_at_rowers(ship: Node3D, oar_length: float, oar_mat: StandardMaterial3D) -> void:
	var oars := ship.get_node_or_null("Oars")
	var crew := ship.get_node_or_null("Crew")
	if oars == null or crew == null:
		return
	var list := oars.get_children()
	for k in list.size():
		var rower := crew.get_node_or_null("Rower_%s_%d" % ["S" if k % 2 == 0 else "P", k / 2]) as Node3D
		if rower == null:
			continue
		var grip: Vector3 = (oars as Node3D).transform.affine_inverse() * ((crew as Node3D).transform * _row_grip(rower))
		ShipAccessoryGenerator.aim_oar(list[k] as Node3D, grip, oar_length, oar_mat)


## Midpoint between the wrists in the rowing pose, in the rower's parent space.
static func _row_grip(person: Node3D) -> Vector3:
	var previous: String = person.get_meta("pose", "sit")
	HumanPoses.apply(person, "row")
	var sk := person.get_node("Skeleton") as Skeleton3D
	sk.force_update_all_bone_transforms()
	var sum := Vector3.ZERO
	for bone in ["Hand.L", "Hand.R"]:
		sum += sk.get_bone_global_pose(sk.find_bone(bone)).origin
	HumanPoses.apply(person, previous)
	return person.transform * (sk.transform * (sum * 0.5))


## Rowers pull the oars when they are out (CrewAnimator runs the stroke), otherwise rest in
## their own relaxed seated pose.
static func set_rowing(ship: Node3D, rowing: bool) -> void:
	var crew := ship.get_node_or_null("Crew")
	if crew == null or crew.get_meta("rowing", false) == rowing:
		return
	crew.set_meta("rowing", rowing)
	for person in crew.get_children():
		if person.has_meta("rower"):
			HumanPoses.apply(person, "row" if rowing else person.get_meta("rest_pose", "sit"))


## How much to raise a rower (on a taller chest) so the oar line from his hands through the
## oarlock puts the blade in the water; the sheer rises toward the ends, the deck does not.
static func _seat_raise_for_blade(rower: Node3D, pivot: Vector3, oar_length: float) -> float:
	var grip := _row_grip(rower)
	var raise := 0.0
	while raise < MAX_SEAT_RAISE:
		var g := grip + Vector3(0.0, raise, 0.0)
		var inboard := pivot.distance_to(g) + ShipAccessoryGenerator.OAR_HANDLE_PAST_GRIP
		var blade := pivot + (pivot - g).normalized() * (oar_length - inboard - 0.25)
		if blade.y <= BLADE_WATER_Y:
			break
		raise += 0.02
	return raise


static func _sea_chest(rower: Node3D, mat: Material, raise: float = 0.0) -> MeshInstance3D:
	var h: float = maxf(0.10, float(rower.get_meta("seat_height")) + raise)
	var chest := MeshInstance3D.new()
	chest.name = rower.name + "_Chest"
	var box := BoxMesh.new()
	box.size = Vector3(0.32, h, 0.34)
	chest.mesh = box
	chest.material_override = mat
	# Behind the seated rower's hips (rower faces -X, so behind is +X)
	chest.position = rower.position + Vector3(0.06, h * 0.5 - raise, 0.0)
	# The chest bottom must be on the deck, never at the elevated seat origin.
	return chest


## Keep existing seat/pose layout, but use actual people instead of anonymous figures.
## Unoccupied stations are hidden. Preserve the full geometry for a later crew change.
static func apply_family_roster(ship: Node3D, owner: Player, ids: Array[String], tick: int) -> void:
	var crew := ship.get_node_or_null("Crew") as Node3D
	if crew == null:
		return
	var signature := ",".join(ids)
	var records: Array[FamilyPerson] = []
	for id in ids:
		var person := FamilyCrew.find_person(owner, id)
		if person and person.is_alive():
			records.append(person)
			signature += ":%d" % int(person.age_years(tick))
	if crew.get_meta("family_roster_signature", "!") == signature:
		return
	crew.set_meta("family_roster_signature", signature)
	var stations: Array[Node3D] = []
	for child in crew.get_children():
		if child is Node3D and child.has_meta("height"):
			stations.append(child)
	# Prioritize helm then rowing stations; decorative officers and extra deck crew last.
	stations.sort_custom(func(a, b): return _crew_priority(a) < _crew_priority(b))
	for i in stations.size():
		var old := stations[i]
		if i >= records.size():
			old.hide()
			var empty_chest := crew.get_node_or_null(str(old.name) + "_Chest") as Node3D
			if empty_chest:
				empty_chest.hide()
			continue
		var person := records[i]
		var pose: String = old.get_meta("pose", "stand")
		var replacement := HumanGenerator.lifecycle_person(person.seed, person.age_years(tick), person.sex, person.traits, _household_palette(owner, person.household_id), pose)
		replacement.transform = old.transform
		for key in ["rower", "rest_pose"]:
			if old.has_meta(key):
				replacement.set_meta(key, old.get_meta(key))
		replacement.set_meta("person_id", person.id)
		var station_name := old.name
		crew.remove_child(old)
		old.queue_free()
		replacement.name = station_name
		crew.add_child(replacement)
		var chest := crew.get_node_or_null(str(station_name) + "_Chest") as MeshInstance3D
		if chest and chest.mesh is BoxMesh:
			var box := chest.mesh as BoxMesh
			var bottom := chest.position.y - box.size.y * 0.5
			box.size.y = maxf(0.1, replacement.position.y - bottom + float(replacement.get_meta("seat_height")))
			chest.position.y = bottom + box.size.y * 0.5
			chest.show()
	var animator := crew.get_node_or_null("CrewAnimator") as CrewAnimator
	if animator:
		animator.refresh()

static func _crew_priority(node: Node3D) -> String:
	if node.name == "Styrmann":
		return "0"
	if node.has_meta("rower"):
		return "1" + str(node.name)
	return "2" + str(node.name)


static func _household_palette(owner: Player, household_id: String) -> int:
	if owner:
		for family in owner.families:
			if family.family_id == household_id:
				return family.looks_seed
	return household_id.hash()
