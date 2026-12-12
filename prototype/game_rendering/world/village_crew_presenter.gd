class_name VillageCrewPresenter
extends RefCounted
## Moves a beached ship's crew between the ship and the longhouse yard. `people` is the
## WorldVillagePeople that owns the villages, the crew table and the standing helpers.


const CREW_TOWARD_SHIP: float = 0.3
const CREW_GROUP_SIZE: int = 6
const CREW_POSES: Array[String] = ["stand", "stand", "hands_on_hips"]
const ASHORE_META := "ashore_crew"

var _spots := VillageSpotFinder.new()


## Move a ship's crew from the beached ship to its home longhouse.
func bring_crew_home(people, ship: Node3D, player_index: int) -> void:
	var crew := ship.get_node_or_null("Crew") as Node3D
	var v: Dictionary = people._villages.get(player_index, {})
	if crew == null or v.is_empty() or people._crews.has(ship.get_instance_id()):
		return
	var people_nodes: Array[Node3D] = []
	for child in crew.get_children():
		if child is Node3D and child.has_meta("height"):
			people_nodes.append(child)
	if people_nodes.is_empty():
		return
	var group := Node3D.new()
	group.name = "Crew_%d" % ship.get_instance_id()
	v.root.add_child(group)
	var rng := RandomNumberGenerator.new()
	rng.seed = ship.get_instance_id()
	var spots: Array[int] = []
	var ships: Array = ShipBeaching.taken_spots(people.world_root)
	var start := 0
	while start < people_nodes.size():
		var spot := _spots._take_spot(v, v.center.lerp(ship.global_position, CREW_TOWARD_SHIP), ships)
		if spot < 0:
			break
		spots.append(spot)
		var n := mini(CREW_GROUP_SIZE, people_nodes.size() - start)
		var ring := 1.0 + 0.15 * n
		var at: Vector3 = v.spots[spot]
		for k in n:
			var person := people_nodes[start + k]
			person.set_meta("ship_transform", person.transform)
			person.set_meta("ship_pose", person.get_meta("pose", "stand"))
			crew.remove_child(person)
			group.add_child(person)
			var a := TAU * k / n + rng.randf_range(-0.25, 0.25)
			var off := Vector2(cos(a), sin(a)) * ring * rng.randf_range(0.85, 1.1)
			people._stand(person, at + Vector3(off.x, 0.0, off.y), -off, rng, CREW_POSES)
		start += n
	crew.set_meta(ASHORE_META, true)
	people._crews[ship.get_instance_id()] = {"ship": ship, "village": player_index, "group": group, "spots": spots}
	people._clear_foliage(v, spots)


## Put a crew that is ashore back on its ship as they were placed by ShipCrewPlacer.
func send_crew_aboard(people, ship: Node3D) -> void:
	var c: Dictionary = people._crews.get(ship.get_instance_id(), {})
	if c.is_empty():
		return
	people._crews.erase(ship.get_instance_id())
	var v: Dictionary = people._villages.get(c.village, {})
	for spot in c.spots:
		if not v.is_empty():
			v.used.erase(spot)
	var crew := ship.get_node_or_null("Crew") as Node3D
	var group: Node3D = c.group
	if not is_instance_valid(group):
		return
	for person in group.get_children():
		group.remove_child(person)
		if crew == null:
			person.queue_free()
			continue
		crew.add_child(person)
		person.transform = person.get_meta("ship_transform", person.transform)
		HumanPoses.apply(person, person.get_meta("ship_pose", "stand"))
		people._set_culling(person, 0.0)
	if crew:
		crew.remove_meta(ASHORE_META)
	group.queue_free()


## The ship is gone (left the map, sunk, …): its crew ashore goes with it.
func forget_ship(people, ship: Node3D) -> void:
	var c: Dictionary = people._crews.get(ship.get_instance_id(), {})
	if c.is_empty():
		return
	people._crews.erase(ship.get_instance_id())
	var v: Dictionary = people._villages.get(c.village, {})
	for spot in c.spots:
		if not v.is_empty():
			v.used.erase(spot)
	if is_instance_valid(c.group):
		c.group.queue_free()
