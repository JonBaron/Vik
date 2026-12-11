class_name ShipCrewPlacer
extends RefCounted
## Places crew on an already-generated ship. Uses ship design/curve data for positions;
## people are created by HumanGenerator (game-wide people system). Everyone stands with the
## soles on the deck; rowers sit on their own chest (the figure's "Seat") facing the stern and
## switch between resting and rowing with set_rowing().

const ROWER_REACH: float = 0.35  ## Rower sits this far toward the bow from his oar pivot.


## Place the crew (ShipCrewSpec) on the ship: a rower pair at every oar station and the helmsman at
## the stern. Every figure gets a "crew_priority" (lower = manned first, oars before the helm,
## ShipCrewSpec.stations) used when a smaller real crew is shown.
static func place_crew_on_ship(ship: Node3D, design: ShipDesignParams, cd: ShipCurveData,
		chest_mat: Material = null) -> void:
	for step in crew_steps(ship, design, cd, chest_mat):
		step.call()


## place_crew_on_ship as steps of one figure each (a figure costs ~10 ms), so a ship can be built over
## several frames. The Crew node is added to the ship by the first step.
static func crew_steps(ship: Node3D, design: ShipDesignParams, cd: ShipCurveData,
		chest_mat: Material = null) -> Array[Callable]:
	var steps: Array[Callable] = []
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
	var stations := ShipAccessoryGenerator.oar_stations(design, cd)
	var pairs := mini(ShipCrewSpec.rower_pairs(rom), stations.size())

	# Styrmann (captain) at the stern, hand on the steering oar (starboard).
	steps.append(func() -> void:
		var helm := HumanGenerator.random_person(rng, "man", "steer")
		helm.name = "Styrmann"
		helm.position = Vector3(styrmann_x, deck_y, 0.0)
		helm.rotation.y = deg_to_rad(90.0)
		helm.set_meta("crew_priority", 2 * pairs)
		crew.add_child(helm)
		ship.add_child(crew))

	# Rowers on their chests, one pair per rom on the central oar stations, facing the stern.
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
		for side: float in [1.0, -1.0]:
			# bind() copies the loop values; a lambda would share them and every rower would be the last one
			steps.append(_place_rower.bind(crew, rng, chest_mat, st, side, i, rank, deck_y))

	steps.append(func() -> void:
		var animator := CrewAnimator.new()
		animator.name = "CrewAnimator"
		crew.add_child(animator))
	return steps


static func _place_rower(crew: Node3D, rng: RandomNumberGenerator, chest_mat: Material, st: Vector3,
		side: float, station: int, rank: int, deck_y: float) -> void:
	var rest_pose: String = HumanPoses.REST_POSES[rng.randi() % HumanPoses.REST_POSES.size()]
	var rower := HumanGenerator.random_person(rng, "crew", rest_pose)
	rower.name = "Rower_%s_%d" % ["S" if side > 0.0 else "P", station]  # styrbord = +Z, babord = -Z
	rower.set_meta("rest_pose", rest_pose)
	rower.position = Vector3(st.x + ROWER_REACH, deck_y, side * st.z * 0.55)
	rower.rotation.y = deg_to_rad(-90.0)
	rower.set_meta("rower", true)
	rower.set_meta("crew_priority", rank * 2 + (0 if side > 0.0 else 1))
	if chest_mat:
		(rower.get_node("Seat") as MeshInstance3D).material_override = chest_mat
	crew.add_child(rower)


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


## Keep existing seat/pose layout, but use actual people instead of anonymous figures.
## Unoccupied stations are hidden. Preserve the full geometry for a later crew change.
static func apply_family_roster(ship: Node3D, owner: Player, ids: Array[String], tick: int) -> void:
	for step in roster_steps(ship, owner, ids, tick):
		step.call()


## apply_family_roster as one step per figure; empty when the shown crew already matches. Ages count
## as HumanGenerator.visual_age, so a birthday that changes nothing visible rebuilds nobody.
static func roster_steps(ship: Node3D, owner: Player, ids: Array[String], tick: int) -> Array[Callable]:
	var steps: Array[Callable] = []
	var crew := ship.get_node_or_null("Crew") as Node3D
	if crew == null:
		return steps
	var signature := ",".join(ids)
	var records: Array[FamilyPerson] = []
	for id in ids:
		var person := FamilyCrew.find_person(owner, id)
		if person and person.is_alive():
			records.append(person)
			signature += ":%d" % HumanGenerator.visual_age(person.age_years(tick))
	if crew.get_meta("family_roster_signature", "!") == signature:
		return steps
	crew.set_meta("family_roster_signature", signature)
	var stations := crew_stations(ship)
	for i in mini(stations.size(), records.size()):
		steps.append(_replace_station.bind(crew, stations[i].name, records[i], owner, tick))
	steps.append(man_stations.bind(ship, records.size()))
	return steps


static func _replace_station(crew: Node3D, station_name: String, person: FamilyPerson, owner: Player, tick: int) -> void:
	var old := crew.get_node_or_null(NodePath(station_name)) as Node3D
	if old == null:
		return
	var pose: String = old.get_meta("pose", "stand")
	var replacement := HumanGenerator.lifecycle_person(person.seed, person.age_years(tick), person.sex, person.traits, _household_palette(owner, person.household_id), pose)
	replacement.transform = old.transform
	for key in ["rower", "rest_pose", "crew_priority"]:
		if old.has_meta(key):
			replacement.set_meta(key, old.get_meta(key))
	replacement.set_meta("person_id", person.id)
	crew.remove_child(old)
	old.queue_free()
	replacement.name = station_name
	crew.add_child(replacement)
	var seat := old.get_node_or_null("Seat") as MeshInstance3D
	if seat and seat.material_override:
		(replacement.get_node("Seat") as MeshInstance3D).material_override = seat.material_override


## Crew figures in the order they are manned (crew_priority): rowers pair by pair, then the helmsman.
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


## Man the first `count` stations and hide the rest with their oars, as a ship
## sailing with that many men looks in the game (e.g. FamilyCrew.required_count).
## A lone man (a færing) sits at the helm and sails rather than rowing one oar.
static func man_stations(ship: Node3D, count: int) -> void:
	var crew := ship.get_node_or_null("Crew")
	if crew == null:
		return
	var stations := crew_stations(ship)
	var alone := count == 1 and stations.size() > 1 and crew.get_node_or_null("Styrmann") != null
	for i in stations.size():
		stations[i].visible = stations[i].name == "Styrmann" if alone else i < count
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
