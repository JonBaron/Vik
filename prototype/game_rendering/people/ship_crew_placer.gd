class_name ShipCrewPlacer
extends RefCounted
## Places crew on an already-generated ship. Uses ship design/curve data for positions;
## people are created by HumanGenerator (game-wide people system). Rowers sit on sea
## chests facing the stern and switch between resting and rowing with set_rowing().

const ROWER_REACH: float = 0.35  ## Rower sits this far toward the bow from his oar pivot.
const BLADE_WATER_Y: float = 0.0   ## Blade centre at (or below) the waterline in ship space.
const MAX_SEAT_RAISE: float = 0.9
const DECK_POSES: Array[String] = ["stand", "stand", "hands_on_hips"]


## Place the full complement (ShipCrewSpec) on the ship: helmsman at the stern, one rower pair per
## rom on the central oar stations, men at the bow and by the mast. Every figure gets a
## "crew_priority" (lower = manned first, oars before the helm, ShipCrewSpec.stations) used when a
## smaller real crew is shown.
static func place_crew_on_ship(ship: Node3D, design: ShipDesignParams, cd: ShipCurveData,
		chest_mat: Material = null) -> void:
	var crew = Node3D.new()
	crew.name = "Crew"
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var rom := maxi(1, design.rib_count / 2)
	var deck_y := HullMeshGenerator.deck_surface_y(cd, design.beam)
	var stern_x: float = cd.stern_top.x
	var bow_x: float = cd.bow_top.x
	var ship_length := bow_x - stern_x
	var center_x := (stern_x + bow_x) * 0.5
	var styrmann_x: float = lerp(stern_x + ship_length * 0.09, center_x, 0.1)
	var bow_man_x: float = lerp(bow_x - ship_length * 0.09, center_x, 0.1)
	var stations := ShipAccessoryGenerator.oar_stations(design, cd)
	var pairs := mini(ShipCrewSpec.rower_pairs(rom), stations.size())

	for i in ShipCrewSpec.helmsmen(rom):
		# Styrmann (captain) at stern, hand on the steering oar (starboard); a second one beside him.
		var helm := HumanGenerator.random_person(rng, "man", "steer" if i == 0 else "stand")
		helm.name = "Styrmann" if i == 0 else "Styrmann_%d" % i
		helm.position = Vector3(styrmann_x + 0.6 * i, deck_y, -0.35 * i)
		helm.rotation.y = deg_to_rad(90.0)
		helm.set_meta("crew_priority", 2 * pairs if i == 0 else 3000 + i)
		crew.add_child(helm)

	if chest_mat == null:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("#6b4a30")
		mat.roughness = 0.9
		chest_mat = mat

	# Rowers on sea chests, one pair per rom on the central oar stations, facing the stern.
	# Stations keep their index so Rower_S_i / Rower_P_i still match oar pair i.
	var first := (stations.size() - pairs) / 2
	var middle := float(stations.size() - 1) * 0.5
	var order: Array[int] = []
	for i in range(first, first + pairs):
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return absf(a - middle) < absf(b - middle) or (absf(a - middle) == absf(b - middle) and a < b))
	for rank in order.size():
		var i: int = order[rank]
		var st: Vector3 = stations[i]
		for side in [1.0, -1.0]:
			var rest_pose: String = HumanPoses.REST_POSES[rng.randi() % HumanPoses.REST_POSES.size()]
			var rower := HumanGenerator.random_person(rng, "crew", rest_pose)
			rower.name = "Rower_%s_%d" % ["S" if side > 0.0 else "P", i]  # styrbord = +Z, babord = -Z
			rower.set_meta("rest_pose", rest_pose)
			rower.position = Vector3(st.x + ROWER_REACH, deck_y, side * st.z * 0.55)
			rower.rotation.y = deg_to_rad(-90.0)
			rower.set_meta("rower", true)
			rower.set_meta("crew_priority", rank * 2 + (0 if side > 0.0 else 1))
			var pivot := Vector3(st.x, st.y, side * st.z)
			var raise := _seat_raise_for_blade(rower, pivot, ShipAccessoryGenerator.oar_length_for(design))
			rower.position.y += raise
			crew.add_child(rower)
			crew.add_child(_sea_chest(rower, chest_mat, raise))

	# Bow: the first man points ahead, the next stands just aft of him.
	for i in ShipCrewSpec.bow_men(rom):
		var bow_man := HumanGenerator.random_person(rng, "man", "point" if i == 0 else "stand")
		bow_man.name = "Forut_%d" % i
		bow_man.position = Vector3(bow_man_x - 0.6 * i, deck_y, 0.3 * i * (1 if i % 2 else -1))
		bow_man.rotation.y = deg_to_rad(90.0)
		bow_man.set_meta("crew_priority", 1000 + i)
		crew.add_child(bow_man)

	# Sail handlers on the centre line around the mast (at x = 0), alternating fore and aft.
	for i in ShipCrewSpec.mast_men(rom):
		var pose: String = DECK_POSES[rng.randi() % DECK_POSES.size()]
		var hand := HumanGenerator.random_person(rng, "crew", pose)
		hand.name = "Mast_%d" % i
		var step := 0.45 + 0.5 * float(i / 2)
		hand.position = Vector3(step if i % 2 == 0 else -step, deck_y, 0.15 if i % 2 == 0 else -0.15)
		hand.rotation.y = deg_to_rad(90.0 + rng.randf_range(-35.0, 35.0))
		hand.set_meta("crew_priority", 2000 + i)
		crew.add_child(hand)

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
	_sync_oars_with_rowers(ship)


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
	var stations := crew_stations(ship)
	for i in mini(stations.size(), records.size()):
		var old := stations[i]
		var person := records[i]
		var pose: String = old.get_meta("pose", "stand")
		var replacement := HumanGenerator.lifecycle_person(person.seed, person.age_years(tick), person.sex, person.traits, _household_palette(owner, person.household_id), pose)
		replacement.transform = old.transform
		for key in ["rower", "rest_pose", "crew_priority"]:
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
	man_stations(ship, records.size())


## Crew figures in the order they are manned (crew_priority): helmsman, rowers pair by pair, bow, mast.
static func crew_stations(ship: Node3D) -> Array[Node3D]:
	var stations: Array[Node3D] = []
	var crew := ship.get_node_or_null("Crew")
	if crew == null:
		return stations
	for child in crew.get_children():
		if child is Node3D and child.has_meta("height"):
			stations.append(child)
	stations.sort_custom(func(a: Node3D, b: Node3D) -> bool: return int(a.get_meta("crew_priority", 9999)) < int(b.get_meta("crew_priority", 9999)))
	return stations


## Man the first `count` stations and hide the rest with their sea chests and oars, as a ship
## sailing with that many men looks in the game (e.g. FamilyCrew.required_count).
static func man_stations(ship: Node3D, count: int) -> void:
	var crew := ship.get_node_or_null("Crew")
	if crew == null:
		return
	var stations := crew_stations(ship)
	for i in stations.size():
		var manned := i < count
		stations[i].visible = manned
		var chest := crew.get_node_or_null(str(stations[i].name) + "_Chest") as Node3D
		if chest:
			chest.visible = manned
	_sync_oars_with_rowers(ship)
	var animator := crew.get_node_or_null("CrewAnimator") as CrewAnimator
	if animator:
		animator.refresh()


## Only oars with a visible rower are out; Oars holds a starboard/port pair per oar station.
static func _sync_oars_with_rowers(ship: Node3D) -> void:
	var oars := ship.get_node_or_null("Oars")
	var crew := ship.get_node_or_null("Crew")
	if oars == null or crew == null:
		return
	for k in oars.get_child_count():
		var rower := crew.get_node_or_null("Rower_%s_%d" % ["S" if k % 2 == 0 else "P", k / 2]) as Node3D
		(oars.get_child(k) as Node3D).visible = rower != null and rower.visible


static func _household_palette(owner: Player, household_id: String) -> int:
	if owner:
		for family in owner.families:
			if family.family_id == household_id:
				return family.looks_seed
	return household_id.hash()
