class_name WorldVillagePeople
extends RefCounted
## The people of each settlement, standing around its longhouse: every family (women and children
## are always home) and the crews of ships lying on land by the longhouse. Crew members are moved
## off their ship while it is ashore and back aboard when it pushes off, so they keep their looks.
## Each of the farm's 3x3 tiles holds one workplace (SettlementWorkView) with a sign: a working
## family sends one grown-up there and the rest stay in the yard; idle families stand outside the
## 3x3 tiles.

## Fallback longhouse footprint half extents (world x, z) when the model has no meshes.
const HOUSE_HALF := Vector2(13.0, 10.0)
## Rings of standing spots, this far out from the house wall.
const RINGS: Array[float] = [5.0, 9.0, 13.0, 17.0, 21.0, 25.0]
## Families settle on the first rings in a seeded order, so they spread around the house.
const FAMILY_RINGS: int = 2
## Crews gather this far from the house toward their ship.
const CREW_TOWARD_SHIP: float = 0.3
const SPOT_SPACING: float = 5.0
## Spots must be this high above the water and no steeper than this (rise over run).
const MIN_DRY_HEIGHT: float = 0.6
const MAX_SLOPE: float = 0.4
## Trees and bushes are cleared this far around a used spot.
const SPOT_CLEAR_RADIUS: float = 2.6
## Standing spots keep this far from the farmstead's other buildings.
const BUILDING_CLEARANCE: float = 1.5
const CREW_GROUP_SIZE: int = 6
## Nobody is placed this close to the middle of a ship lying on land.
const BEACHED_SHIP_CLEARANCE: float = 12.0
## People are not drawn beyond this distance from the camera.
const VISIBILITY_RANGE: float = 450.0

const ADULT_POSES: Array[String] = ["stand", "stand", "stand", "hands_on_hips"]
const CHILD_POSES: Array[String] = ["stand"]
const TODDLER_POSES: Array[String] = ["stand"]
const ELDER_POSES: Array[String] = ["stand", "hands_on_hips"]
const CREW_POSES: Array[String] = ["stand", "stand", "hands_on_hips"]
const WORK_POSES: Array[String] = ["stand", "stand", "hands_on_hips"]

## Idle families stand on rings this far outside the farm's 3x3 tiles.
const IDLE_RINGS: Array[float] = [6.0, 11.0, 16.0]
## Workers stand this far in front of their building's footprint, toward the yard.
const WORK_FRONT: float = 4.0
## Spots this close to a workplace are kept for its workers.
const WORKPLACE_CLEARANCE: float = 4.5
const SIGN_ABOVE_RIDGE: float = 3.0
## Signs show only while the camera is this close to the farm (zoomed in on it).
const SIGN_SHOW_DISTANCE: float = 70.0
const SIGN_IDLE_COLOR := Color(0.75, 0.75, 0.72, 0.75)

const ASHORE_META := "ashore_crew"
## Time per frame for building queued families (one person is always built).
const PENDING_BUDGET_USEC: int = 4000

var world_root: Node3D
var terrain: TerrainRenderer
## player index -> { root: Node3D, center: Vector3, spots: Array[Vector3], used: Dictionary spot idx -> true,
## families: Dictionary family seed -> { node, spot, idle }, workplaces: Dictionary workplace id -> Vector3,
## signs: Dictionary workplace id -> Label3D, house_sign: Label3D, sign_root: Node3D }. Spots on rings from RINGS.size()
## up lie outside the farm's 3x3 tiles.
var _villages: Dictionary = {}
## ship instance id -> { ship: Node3D, village: int, group: Node3D, spots: Array[int] }
var _crews: Dictionary = {}
## Families waiting to be (re)built: [village_index, looks_seed], oldest first.
var _pending: Array = []
var _pending_keys: Dictionary = {}
## Family being built step by step (_begin_family), or empty.
var _job: Dictionary = {}


func setup(p_world_root: Node3D, p_terrain: TerrainRenderer) -> void:
	world_root = p_world_root
	terrain = p_terrain


## Rebuild every village (after the settlement markers). Crews ashore go back aboard first.
func rebuild(world_grid: WorldGrid) -> void:
	for key in _crews.keys():
		var c: Dictionary = _crews[key]
		if is_instance_valid(c.ship):
			send_crew_aboard(c.ship)
	_crews.clear()
	for v in _villages.values():
		if is_instance_valid(v.root):
			# Detach first. queue_free waits until the frame ends, and a new village with the same
			# name would otherwise be renamed while the old one still holds it.
			if v.root.get_parent():
				v.root.get_parent().remove_child(v.root)
			v.root.queue_free()
	_villages.clear()
	_pending.clear()
	_pending_keys.clear()
	_job = {}
	if not world_grid or not terrain:
		return
	var tile_size: float = world_grid.TILE_SIZE
	for i in range(GameSession.players.size()):
		var tile: Vector2i = world_grid.get_settlement_tile(i)
		if tile.x < 0 or tile.y < 0:
			continue
		var cx := (tile.x + 0.5) * tile_size
		var cz := (tile.y + 0.5) * tile_size
		var center := Vector3(cx, terrain.get_terrain_surface_height_at(cx, cz), cz)
		var root := Node3D.new()
		root.name = "Village_%d" % i
		root.set_meta("exploration_settlement_index", i)
		world_root.add_child(root)
		var house := _house_footprint(i, center)
		var buildings := _farmstead_rects(i)
		var spots := _find_spots(house, buildings, i)
		_add_outside_spots(spots, Vector2(cx, cz), tile_size, house, buildings, i)
		var v := {
			"root": root,
			"center": center,
			"spots": spots.spots,
			"ring_of": spots.ring_of,
			"used": {},
			"families": {},
		}
		_villages[i] = v
		_place_workplaces(v, Vector2(cx, cz), i)
	refresh_families()
	flush()


## Bring every village's families in step with its player's population (families come and go).
## Families whose figures must change are queued and built by process_pending() one person per frame,
## so a turn does not freeze the game (#91); their old figures stay until the new ones are built.
func refresh_families() -> void:
	for i in _villages:
		var v: Dictionary = _villages[i]
		var player := _player_at(i)
		var families: Array[Family] = player.get_families() if player else ([] as Array[Family])
		var keep := {}
		for f in families:
			keep[f.looks_seed] = true
		for key in v.families.keys():
			if not keep.has(key):
				var entry: Dictionary = v.families[key]
				v.used.erase(entry.spot)
				if is_instance_valid(entry.node):
					entry.node.queue_free()
				v.families.erase(key)
		for f in families:
			var signature := _family_signature(f)
			var idle := f.slot_id.is_empty()
			if v.families.has(f.looks_seed):
				var entry: Dictionary = v.families[f.looks_seed]
				if entry.get("signature", "") == signature:
					continue
				if entry.idle != idle:
					v.used.erase(entry.spot)
					entry.spot = _take_family_spot(v, f.looks_seed, idle)
					entry.idle = idle
				if entry.spot < 0:
					if is_instance_valid(entry.node):
						entry.node.queue_free()
					v.families.erase(f.looks_seed)
					continue
				entry.signature = signature
				_queue(i, f.looks_seed)
				continue
			var spot := _take_family_spot(v, f.looks_seed, idle)
			if spot < 0:
				continue
			v.families[f.looks_seed] = {"node": null, "spot": spot, "signature": signature, "idle": idle}
			_queue(i, f.looks_seed)
		_refresh_signs(v, player)


## Build queued families, one person at a time, until `budget_usec` is spent (at least one step per
## call). A family's new figures replace the old ones only when all are built. Returns how many
## families are still waiting, including one half built.
func process_pending(budget_usec: int = PENDING_BUDGET_USEC) -> int:
	var start := Time.get_ticks_usec()
	while true:
		if _job.is_empty():
			if _pending.is_empty():
				break
			var next: Array = _pending.pop_front()
			_pending_keys.erase(next)
			_job = _start_job(int(next[0]), int(next[1]))
			if _job.is_empty():
				continue
		if _step_job(_job):
			_finish_job(_job)
			_job = {}
		if Time.get_ticks_usec() - start >= budget_usec:
			break
	return _pending.size() + (0 if _job.is_empty() else 1)


## Build everything queued now (loading, tests).
func flush() -> void:
	process_pending(1 << 62)


func _queue(village_index: int, looks_seed: int) -> void:
	var job := [village_index, looks_seed]
	if _pending_keys.has(job):
		return
	_pending_keys[job] = true
	_pending.append(job)


func _start_job(village_index: int, looks_seed: int) -> Dictionary:
	var v: Dictionary = _villages.get(village_index, {})
	if v.is_empty() or not v.families.has(looks_seed):
		return {}
	var player := _player_at(village_index)
	if player == null:
		return {}
	for f in player.get_families():
		if f.looks_seed == looks_seed:
			return _begin_family(v, f, int(v.families[looks_seed].spot))
	return {}


func _finish_job(job: Dictionary) -> void:
	var v: Dictionary = job.v
	var f: Family = job.f
	var node: Node3D = job.node
	if not v.families.has(f.looks_seed) or not is_instance_valid(v.root):
		node.queue_free()
		return
	var entry: Dictionary = v.families[f.looks_seed]
	var old_node: Node3D = entry.node
	if is_instance_valid(old_node):
		old_node.get_parent().remove_child(old_node)
		old_node.queue_free()
	node.name = "Family_%d" % f.looks_seed
	node.visible = true
	entry.node = node
	_clear_foliage(v, [job.spot])


## Each workplace is the yard in front of its building (WorldSettlementMarkers tags them "workplace"),
## with a sign over the roof; the longhouse sign also carries the high seat.
func _place_workplaces(v: Dictionary, mid: Vector2, village_index: int) -> void:
	v.workplaces = {}
	v.work_spots = {}
	v.work_nodes = {}
	v.signs = {}
	v.sign_root = Node3D.new()
	v.sign_root.name = "Signs"
	v.sign_root.visible = false
	v.root.add_child(v.sign_root)
	for b in _workplace_buildings(village_index):
		var id: String = b.get_meta("workplace")
		var pos := Vector2(b.global_position.x, b.global_position.z)
		var dir := mid - pos
		if dir.length() < 3.0:
			var door := b.global_transform.basis.z
			dir = Vector2(door.x, door.z)
		dir = dir.normalized()
		var reach := _half_extent(b, dir) + WORK_FRONT
		var at2 := pos + dir * reach
		var at := Vector3(at2.x, terrain.get_terrain_surface_height_at(at2.x, at2.y), at2.y)
		var work_local: PackedVector3Array = b.get_meta("work_positions", PackedVector3Array())
		if not work_local.is_empty():
			var sum := Vector3.ZERO
			for spot in work_local:
				sum += b.global_transform * spot
			var midp := sum / float(work_local.size())
			at = Vector3(midp.x, terrain.get_terrain_surface_height_at(midp.x, midp.z), midp.z)
			v.work_spots[id] = work_local
			v.work_nodes[id] = b
		v.workplaces[id] = at
		var spots: Array[Vector3] = v.spots
		for i in spots.size():
			if Vector2(spots[i].x - at.x, spots[i].z - at.z).length() < WORKPLACE_CLEARANCE:
				v.used[i] = true
		terrain.clear_foliage_zone(at2, at2, SPOT_CLEAR_RADIUS + 1.0)
		var top := b.global_position + Vector3.UP * (float(b.get_meta("ridge_height", 5.0)) + SIGN_ABOVE_RIDGE)
		if id == SettlementWorkView.LONGHOUSE_WORKPLACE:
			v.house_sign = _make_sign("HouseSign")
			v.house_sign.position = top
			v.sign_root.add_child(v.house_sign)
			continue
		var sign := _make_sign("Workplace_%s" % id)
		sign.position = top
		v.sign_root.add_child(sign)
		v.signs[id] = sign


## The farm's buildings that hold a workplace (scenery, longhouse and naust markers).
func _workplace_buildings(village_index: int) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var candidates: Array[Node] = []
	for child in world_root.get_children():
		candidates.append(child)
		if String(child.name) == "Farmstead_%d" % village_index:
			candidates.append_array(child.get_children())
	for node in candidates:
		if node is Node3D and node.has_meta("workplace") and node.get_meta("settlement_index", -1) == village_index:
			out.append(node)
	return out


## Half the building's footprint (walls and roof) along world direction `dir`.
func _half_extent(b: Node3D, dir: Vector2) -> float:
	var fp: Vector2 = b.get_meta("footprint", Vector2(6.0, 5.0))
	var ax := b.global_transform.basis.x
	var az := b.global_transform.basis.z
	return absf(dir.dot(Vector2(ax.x, ax.z).normalized())) * fp.x * 0.5 \
		+ absf(dir.dot(Vector2(az.x, az.z).normalized())) * fp.y * 0.5


func _make_sign(sign_name: String) -> Label3D:
	var label := Label3D.new()
	label.name = sign_name
	label.font_size = 128
	label.outline_size = 56
	label.pixel_size = 0.01
	label.outline_modulate = Color(0.08, 0.06, 0.04)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.no_depth_test = true
	label.render_priority = 100
	label.outline_render_priority = 99
	return label


func _refresh_signs(v: Dictionary, player: Player) -> void:
	var active: Dictionary = player.active_langhus_slots if player else {}
	var resources: Dictionary = player.resources if player else {}
	var longhouse_work := {}
	for row in SettlementWorkView.rows(active, resources):
		if row.id == SettlementWorkView.LONGHOUSE_WORKPLACE:
			longhouse_work = row
		var sign: Label3D = v.signs.get(row.id)
		if not is_instance_valid(sign):
			continue
		sign.text = SettlementWorkView.sign_text(row)
		sign.modulate = Color.WHITE if row.workers > 0 else SIGN_IDLE_COLOR
	if is_instance_valid(v.get("house_sign")):
		var chieftain: String = player.display_name if player else "?"
		v.house_sign.text = SettlementWorkView.house_text(chieftain, player.langhus_population if player else 0, active) \
			+ "\n" + SettlementWorkView.sign_text(longhouse_work)


## Show a farm's signs only while the camera is zoomed in on it.
func update_signs(camera: Camera3D) -> void:
	for v in _villages.values():
		var root: Node3D = v.get("sign_root")
		if is_instance_valid(root):
			root.visible = camera != null and camera.global_position.distance_to(v.center) < SIGN_SHOW_DISTANCE


## Move a ship's crew from the beached ship to its home longhouse.
func bring_crew_home(ship: Node3D, player_index: int) -> void:
	var crew := ship.get_node_or_null("Crew") as Node3D
	var v: Dictionary = _villages.get(player_index, {})
	if crew == null or v.is_empty() or _crews.has(ship.get_instance_id()):
		return
	var people: Array[Node3D] = []
	for child in crew.get_children():
		if child is Node3D and child.has_meta("height"):
			people.append(child)
	if people.is_empty():
		return
	var group := Node3D.new()
	group.name = "Crew_%d" % ship.get_instance_id()
	v.root.add_child(group)
	var rng := RandomNumberGenerator.new()
	rng.seed = ship.get_instance_id()
	var spots: Array[int] = []
	var start := 0
	while start < people.size():
		var spot := _take_spot(v, v.center.lerp(ship.global_position, CREW_TOWARD_SHIP))
		if spot < 0:
			break
		spots.append(spot)
		var n := mini(CREW_GROUP_SIZE, people.size() - start)
		var ring := 1.0 + 0.15 * n
		var at: Vector3 = v.spots[spot]
		for k in n:
			var person := people[start + k]
			person.set_meta("ship_transform", person.transform)
			person.set_meta("ship_pose", person.get_meta("pose", "stand"))
			crew.remove_child(person)
			group.add_child(person)
			var a := TAU * k / n + rng.randf_range(-0.25, 0.25)
			var off := Vector2(cos(a), sin(a)) * ring * rng.randf_range(0.85, 1.1)
			_stand(person, at + Vector3(off.x, 0.0, off.y), -off, rng, CREW_POSES)
		start += n
	crew.set_meta(ASHORE_META, true)
	_crews[ship.get_instance_id()] = {"ship": ship, "village": player_index, "group": group, "spots": spots}
	_clear_foliage(v, spots)


## Put a crew that is ashore back on its ship as they were placed by ShipCrewPlacer.
func send_crew_aboard(ship: Node3D) -> void:
	var c: Dictionary = _crews.get(ship.get_instance_id(), {})
	if c.is_empty():
		return
	_crews.erase(ship.get_instance_id())
	var v: Dictionary = _villages.get(c.village, {})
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
		_set_culling(person, 0.0)
	if crew:
		crew.remove_meta(ASHORE_META)
	group.queue_free()


## The ship is gone (left the map, sunk, …): its crew ashore goes with it.
func forget_ship(ship: Node3D) -> void:
	var c: Dictionary = _crews.get(ship.get_instance_id(), {})
	if c.is_empty():
		return
	_crews.erase(ship.get_instance_id())
	var v: Dictionary = _villages.get(c.village, {})
	for spot in c.spots:
		if not v.is_empty():
			v.used.erase(spot)
	if is_instance_valid(c.group):
		c.group.queue_free()


func _player_at(index: int) -> Player:
	if index < 0 or index >= GameSession.players.size():
		return null
	var sp: Player = GameSession.players[index]
	return GameState.get_player(sp.id) if sp else null


## Ground footprint of the player's longhouse model (world XZ rect), measured from its meshes.
func _house_footprint(player_index: int, center: Vector3) -> Rect2:
	var fallback := Rect2(center.x - HOUSE_HALF.x, center.z - HOUSE_HALF.y, HOUSE_HALF.x * 2.0, HOUSE_HALF.y * 2.0)
	var marker := _house_marker(player_index)
	if marker == null:
		return fallback
	var box := AABB()
	var first := true
	for mi in marker.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	if first:
		return fallback
	return Rect2(box.position.x, box.position.z, box.size.x, box.size.z)


func _house_marker(player_index: int) -> Node3D:
	for child in world_root.get_children():
		if child is Node3D and child.get_meta("player_index", -1) == player_index and String(child.name).begins_with("LanghusMarker"):
			return child
	return null


## Ground rects (world XZ, with a little clearance) of the farmstead's other buildings and naust.
func _farmstead_rects(settlement_index: int) -> Array[Rect2]:
	var candidates: Array[Node] = []
	for child in world_root.get_children():
		candidates.append(child)
		if String(child.name).begins_with("Farmstead_"):
			candidates.append_array(child.get_children())
	var out: Array[Rect2] = []
	for node in candidates:
		if not node.is_in_group(WorldSettlementMarkers.SCENERY_GROUP) or node.has_meta("player_index") \
				or node.get_meta("settlement_index", -1) != settlement_index:
			continue
		var r := _mesh_rect(node as Node3D)
		if r.has_area():
			out.append(r.grow(BUILDING_CLEARANCE))
	return out


func _mesh_rect(node: Node3D) -> Rect2:
	var box := AABB()
	var first := true
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	return Rect2() if first else Rect2(box.position.x, box.position.z, box.size.x, box.size.z)


## Standing spots on dry, gentle ground in rings around the house, nearest ring first; each ring
## starts at a seeded angle so villages do not all line up the same way.
func _find_spots(house: Rect2, buildings: Array[Rect2], village_index: int) -> Dictionary:
	var spots: Array[Vector3] = []
	var ring_of: Array[int] = []
	var water := terrain.get_water_level()
	var rng := RandomNumberGenerator.new()
	rng.seed = village_index * 7919 + 17
	var c := house.get_center()
	for ri in RINGS.size():
		var a := house.size.x * 0.5 * sqrt(2.0) * 0.85 + RINGS[ri]
		var b := house.size.y * 0.5 * sqrt(2.0) * 0.85 + RINGS[ri]
		var perimeter := PI * (3.0 * (a + b) - sqrt((3.0 * a + b) * (a + 3.0 * b)))
		var count := maxi(6, int(perimeter / SPOT_SPACING))
		var phase := rng.randf() * TAU
		for k in count:
			var t := phase + TAU * k / count
			var x := c.x + cos(t) * a + rng.randf_range(-1.2, 1.2)
			var z := c.y + sin(t) * b + rng.randf_range(-1.2, 1.2)
			if house.grow(3.0).has_point(Vector2(x, z)) or buildings.any(func(r: Rect2) -> bool: return r.has_point(Vector2(x, z))):
				continue
			var h := terrain.get_terrain_surface_height_at(x, z)
			if h < water + MIN_DRY_HEIGHT or not _gentle(x, z, h):
				continue
			spots.append(Vector3(x, h, z))
			ring_of.append(ri)
	return {"spots": spots, "ring_of": ring_of}


## Spots for idle families on square rings just outside the farm's 3x3 tiles (rings RINGS.size() and up).
func _add_outside_spots(found: Dictionary, mid: Vector2, tile_size: float, house: Rect2, buildings: Array[Rect2],
		village_index: int) -> void:
	var water := terrain.get_water_level()
	var rng := RandomNumberGenerator.new()
	rng.seed = village_index * 6007 + 29
	for ri in IDLE_RINGS.size():
		var half := tile_size * 1.5 + IDLE_RINGS[ri]
		var perimeter := 8.0 * half
		var count := int(perimeter / SPOT_SPACING)
		var phase := rng.randf() * perimeter
		for k in count:
			var u := fposmod(phase + perimeter * k / count, perimeter)
			var side := int(u / (2.0 * half))
			var along := fmod(u, 2.0 * half) - half
			var corner: Array[Vector2] = [Vector2(along, -half), Vector2(half, along), Vector2(-along, half), Vector2(-half, -along)]
			var p := mid + corner[side] + Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
			if house.grow(3.0).has_point(p) or buildings.any(func(r: Rect2) -> bool: return r.has_point(p)):
				continue
			var h := terrain.get_terrain_surface_height_at(p.x, p.y)
			if h < water + MIN_DRY_HEIGHT or not _gentle(p.x, p.y, h):
				continue
			found.spots.append(Vector3(p.x, h, p.y))
			found.ring_of.append(RINGS.size() + ri)


func _blocked(x: float, z: float, avoid: Array, radius: float = 9.0) -> bool:
	for p in avoid:
		if Vector2(x - p.x, z - p.z).length() < radius:
			return true
	return false


func _gentle(x: float, z: float, h: float) -> bool:
	for d in [Vector2(1.5, 0), Vector2(-1.5, 0), Vector2(0, 1.5), Vector2(0, -1.5)]:
		if absf(terrain.get_terrain_surface_height_at(x + d.x, z + d.y) - h) > MAX_SLOPE * 1.5:
			return false
	return true


## A free spot picked by the family's seed, or -1: working families on the inner rings around the
## house, idle ones on the first ring outside the 3x3 tiles. Else the nearest free one on their side.
func _take_family_spot(v: Dictionary, family_seed: int, idle: bool) -> int:
	var lo := RINGS.size() if idle else 0
	var hi := RINGS.size() + 1 if idle else FAMILY_RINGS
	var free: Array[int] = []
	var ships := ShipBeaching.taken_spots(world_root)
	var spots: Array[Vector3] = v.spots
	for i in spots.size():
		if v.ring_of[i] >= lo and v.ring_of[i] < hi and not v.used.has(i) \
				and not _blocked(spots[i].x, spots[i].z, ships, BEACHED_SHIP_CLEARANCE):
			free.append(i)
	if free.is_empty():
		var near := _take_spot(v, v.center, lo)
		return near if near >= 0 else _take_spot(v, v.center)
	var spot: int = free[absi(family_seed) % free.size()]
	v.used[spot] = true
	return spot


## Nearest free spot to `near` on ring `min_ring` or further out (families pass the house centre,
## crews their ship), or -1.
func _take_spot(v: Dictionary, near: Vector3, min_ring: int = 0) -> int:
	var best := -1
	var best_d := INF
	var spots: Array[Vector3] = v.spots
	var ships := ShipBeaching.taken_spots(world_root)
	for i in spots.size():
		if v.used.has(i) or v.ring_of[i] < min_ring or _blocked(spots[i].x, spots[i].z, ships, BEACHED_SHIP_CLEARANCE):
			continue
		var d := Vector2(spots[i].x - near.x, spots[i].z - near.z).length()
		if d < best_d:
			best_d = d
			best = i
	if best >= 0:
		v.used[best] = true
	return best


## A family gathered at a spot: the couple side by side, children around them, maybe a grandparent.
## State for building a family's figures one person per step, hidden under the village until done.
func _begin_family(v: Dictionary, f: Family, spot: int) -> Dictionary:
	var node := Node3D.new()
	node.name = "Building_%d" % f.looks_seed
	node.visible = false
	v.root.add_child(node)
	var rng := RandomNumberGenerator.new()
	rng.seed = f.looks_seed
	var at: Vector3 = v.spots[spot]
	var to_house := Vector2(v.center.x - at.x, v.center.z - at.z).normalized()
	var facing := to_house.rotated(rng.randf_range(-1.2, 1.2))
	var living: Array[FamilyPerson] = []
	for record in f.people:
		if record.is_alive():
			living.append(record)
	var away := FamilyCrew.away_ids(GameState.ships)
	var workplace := SettlementWorkView.workplace_of(f.slot_id)
	var worker: FamilyPerson = null
	if v.get("workplaces", {}).has(workplace):
		worker = SettlementWorkView.worker(living, GameState.tick_count, away)
	return {"v": v, "f": f, "spot": spot, "node": node, "rng": rng, "at": at, "facing": facing,
		"side": Vector2(-facing.y, facing.x), "children": 0, "living": living, "away": away,
		"workplace": workplace, "worker": worker, "index": 0}


## Adds the next member's figure; true when the family is complete.
func _step_job(job: Dictionary) -> bool:
	var f: Family = job.f
	var v: Dictionary = job.v
	var node: Node3D = job.node
	var rng: RandomNumberGenerator = job.rng
	var living: Array[FamilyPerson] = job.living
	var facing: Vector2 = job.facing
	var side: Vector2 = job.side
	while job.index < f.members.size():
		var member_index: int = job.index
		job.index += 1
		var kind: String = f.members[member_index]
		var person: Node3D
		if member_index < living.size():
			var record := living[member_index]
			if record.return_home_tick >= 0 or job.away.has(record.id):
				continue
			person = HumanGenerator.lifecycle_person(record.seed, record.age_years(GameState.tick_count), record.sex, record.traits, f.looks_seed)
			person.set_meta("person_id", record.id)
			if record == job.worker:
				person.name = "Worker"
				node.add_child(person)
				_stand_at_work(v, person, job.workplace, SettlementWorkView.slot_index(f.slot_id), rng)
				return job.index >= f.members.size()
		else:
			person = HumanGenerator.create_person(HumanBodyParams.random(rng, kind))
		person.name = kind.capitalize().replace(" ", "")
		node.add_child(person)
		var off := Vector2.ZERO
		var face := facing
		var poses := ADULT_POSES
		match kind:
			"man":
				off = side * -0.45
			"woman":
				off = side * 0.45
			"elder_man", "elder_woman":
				off = side * rng.randf_range(1.1, 1.4) * (1.0 if rng.randf() < 0.5 else -1.0) - facing * 0.3
				face = facing.rotated(rng.randf_range(-0.5, 0.5))
				poses = ELDER_POSES
			_:
				var a: float = -1.1 + 2.2 * (job.children + rng.randf_range(0.2, 0.8)) / maxf(f.members.size() - 2, 1)
				off = facing.rotated(a) * rng.randf_range(1.0, 1.7)
				face = (-off).rotated(rng.randf_range(-0.8, 0.8)) if rng.randf() < 0.6 else facing.rotated(rng.randf_range(-2.0, 2.0))
				poses = TODDLER_POSES if kind == "toddler" else CHILD_POSES
				job.children += 1
		_stand(person, job.at + Vector3(off.x, 0.0, off.y), face, rng, poses)
		return job.index >= f.members.size()
	return true


## A worker at their workplace: each slot has its own place in a small spiral around the sign.
func _stand_at_work(v: Dictionary, person: Node3D, workplace: String, index: int, rng: RandomNumberGenerator) -> void:
	var spots: PackedVector3Array = v.work_spots.get(workplace, PackedVector3Array())
	var host: Node3D = v.work_nodes.get(workplace) as Node3D
	if host and is_instance_valid(host) and not spots.is_empty():
		var local: Vector3 = spots[posmod(index, spots.size())]
		var world_pos: Vector3 = host.global_transform * local
		var face := Vector2(host.global_transform.basis.z.x, host.global_transform.basis.z.z)
		_stand(person, world_pos, face, rng, WORK_POSES)
		return
	var at: Vector3 = v.workplaces[workplace]
	var a := 2.39996 * maxi(index, 0) + rng.randf_range(-0.2, 0.2)
	var off := Vector2(cos(a), sin(a)) * (1.3 + 0.55 * sqrt(float(maxi(index, 0))))
	_stand(person, at + Vector3(off.x, 0.0, off.y), off.rotated(rng.randf_range(-1.5, 1.5)), rng, WORK_POSES)


## Stand `person` on the ground at world `pos` (y is replaced), facing `dir` (world XZ).
func _stand(person: Node3D, pos: Vector3, dir: Vector2, rng: RandomNumberGenerator, poses: Array[String]) -> void:
	pos.y = terrain.get_terrain_surface_height_at(pos.x, pos.z)
	var parent := person.get_parent() as Node3D
	person.transform = Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.y)), parent.to_local(pos) if parent else pos)
	HumanPoses.apply(person, poses[rng.randi() % poses.size()])
	_set_culling(person, VISIBILITY_RANGE)


func _set_culling(person: Node3D, range_end: float) -> void:
	var body := person.get_node_or_null("Skeleton/Body") as GeometryInstance3D
	if body:
		body.visibility_range_end = range_end


func _clear_foliage(v: Dictionary, spots: Array) -> void:
	for spot in spots:
		var p: Vector3 = v.spots[spot]
		var c := Vector2(p.x, p.z)
		terrain.clear_foliage_zone(c, c, SPOT_CLEAR_RADIUS)


func _family_signature(f: Family) -> String:
	var parts: PackedStringArray = []
	for person in f.people:
		if person.is_alive():
			parts.append("%s:%d:%s" % [person.id, HumanGenerator.visual_age(person.age_years(GameState.tick_count)),
				str(person.return_home_tick >= 0 or FamilyCrew.away_ids(GameState.ships).has(person.id))])
	var people := ",".join(parts) if not parts.is_empty() else ",".join(f.members)
	return "%s|%s" % [people, f.slot_id]

