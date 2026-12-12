class_name WorldVillagePeople
extends RefCounted
## The people of each settlement, standing around its longhouse: every family (women and children
## are always home) and the crews of ships lying on land by the longhouse. Crew members are moved
## off their ship while it is ashore and back aboard when it pushes off, so they keep their looks.
## Each of the farm's 3x3 tiles holds one workplace (SettlementWorkView) with a sign: a working
## family sends one grown-up there and the rest stay in the yard; idle families stand outside the
## 3x3 tiles.

## Trees and bushes are cleared this far around a used spot.
const SPOT_CLEAR_RADIUS: float = 2.6
## People are not drawn beyond this distance from the camera.
const VISIBILITY_RANGE: float = 450.0

const ADULT_POSES: Array[String] = ["stand", "stand", "stand", "hands_on_hips"]
const CHILD_POSES: Array[String] = ["stand"]
const TODDLER_POSES: Array[String] = ["stand"]
const ELDER_POSES: Array[String] = ["stand", "hands_on_hips"]
const WORK_POSES: Array[String] = ["stand", "stand", "hands_on_hips"]

## Workers stand this far in front of their building's footprint, toward the yard.
const WORK_FRONT: float = 4.0
## Spots this close to a workplace are kept for its workers.
const WORKPLACE_CLEARANCE: float = 4.5
const SIGN_ABOVE_RIDGE: float = 3.0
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
var _spots := VillageSpotFinder.new()
var _signs := VillageSigns.new()
var _crew := VillageCrewPresenter.new()
var _stockpiles := WorkplaceStockpiles.new()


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
		var house := _spots._house_footprint(_house_marker(i), center)
		var buildings := _spots._farmstead_rects(_scenery_candidates(), i)
		var height_at := Callable(terrain, "get_terrain_surface_height_at")
		var spots := _spots._find_spots(house, buildings, i, terrain.get_water_level(), height_at)
		_spots._add_outside_spots(spots, Vector2(cx, cz), tile_size, house, buildings, i, terrain.get_water_level(), height_at)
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
					entry.spot = _spots._take_family_spot(v, f.looks_seed, idle, ShipBeaching.taken_spots(world_root))
					entry.idle = idle
				if entry.spot < 0:
					if is_instance_valid(entry.node):
						entry.node.queue_free()
					v.families.erase(f.looks_seed)
					continue
				entry.signature = signature
				_queue(i, f.looks_seed)
				continue
			var spot := _spots._take_family_spot(v, f.looks_seed, idle, ShipBeaching.taken_spots(world_root))
			if spot < 0:
				continue
			v.families[f.looks_seed] = {"node": null, "spot": spot, "signature": signature, "idle": idle}
			_queue(i, f.looks_seed)
		_signs._refresh_signs(v, player)
		_stockpiles.refresh(v, player, Callable(terrain, "get_terrain_surface_height_at"))


## Rebuild heaps when store amounts change (#120). Tier-only; no mesh work if the step is unchanged.
func refresh_stockpiles() -> void:
	if terrain == null:
		return
	var height_at := Callable(terrain, "get_terrain_surface_height_at")
	for i in _villages:
		var v: Dictionary = _villages[i]
		_stockpiles.refresh(v, _player_at(i), height_at)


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
			v.house_sign = _signs._make_sign("HouseSign")
			v.house_sign.position = top
			v.sign_root.add_child(v.house_sign)
			continue
		var sign := _signs._make_sign("Workplace_%s" % id)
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


func update_signs(camera: Camera3D) -> void:
	_signs.update_signs(_villages, camera)


func bring_crew_home(ship: Node3D, player_index: int) -> void:
	_crew.bring_crew_home(self, ship, player_index)


func send_crew_aboard(ship: Node3D) -> void:
	_crew.send_crew_aboard(self, ship)


func forget_ship(ship: Node3D) -> void:
	_crew.forget_ship(self, ship)


func _player_at(index: int) -> Player:
	if index < 0 or index >= GameSession.players.size():
		return null
	var sp: Player = GameSession.players[index]
	return GameState.get_player(sp.id) if sp else null


func _house_marker(player_index: int) -> Node3D:
	for child in world_root.get_children():
		if child is Node3D and child.get_meta("player_index", -1) == player_index and String(child.name).begins_with("LanghusMarker"):
			return child
	return null


## World-root children plus each Farmstead_* child's children, the order the spot finder expects.
func _scenery_candidates() -> Array:
	var candidates: Array[Node] = []
	for child in world_root.get_children():
		candidates.append(child)
		if String(child.name).begins_with("Farmstead_"):
			candidates.append_array(child.get_children())
	return candidates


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

