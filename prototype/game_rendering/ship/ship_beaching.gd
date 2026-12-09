class_name ShipBeaching
extends RefCounted
## Ships drawn up on land: finding a beach spot near a settlement, the resting pose on the ground,
## and hiding rig, oars and crew while ashore.

## Ship children that are put away while the ship lies on land (mast/sail/pennant, oars, crew).
const STOWED_PARTS: Array[String] = ["MastAndRigging", "Oars", "Crew", "SteeringOar"]
const BEACHED_META := "beached"
const BEACH_POS_META := "beach_pos"
const TERRAIN_COLLISION_MASK: int = 1

## Search fan around the direction toward the settlement (degrees), nearest first.
const SEARCH_ANGLES: Array[float] = [0.0, 15.0, -15.0, 30.0, -30.0, 45.0, -45.0, 60.0, -60.0, 80.0, -80.0, 100.0, -100.0]
const MAX_SEARCH_DIST: float = 220.0
const SEARCH_STEP: float = 2.0
## The stern rests this far inland from the waterline.
const STERN_CLEARANCE: float = 1.0
const MIN_DRY_HEIGHT: float = 0.25
const MAX_PITCH: float = deg_to_rad(16.0)
const MAX_CROSS_SLOPE: float = deg_to_rad(12.0)
## Beached ships keep at least this many beams apart.
const SPACING_BEAMS: float = 2.4
const MAX_LEAN: float = deg_to_rad(5.0)


static func is_beached(ship: Node) -> bool:
	return ship != null and ship.has_meta(BEACHED_META)


## Resting pose on the shore between `from` (on the water) and `toward` (a settlement), or {} if no
## dry, gentle slope is free: { "position": Vector3, "rotation": Vector3 }.
static func find_spot(terrain: TerrainRenderer, ship: Node3D, from: Vector3, toward: Vector3, taken: Array) -> Dictionary:
	if not terrain or not terrain.is_inside_tree():
		return {}
	var extent := ShipMotion.hull_extent(ship)
	var length := extent.x
	var beam := extent.y
	var water := terrain.get_water_level()
	var to := Vector2(toward.x - from.x, toward.z - from.z)
	var base_angle := to.angle() if to.length_squared() > 1.0 else 0.0
	for offset in SEARCH_ANGLES:
		var a := base_angle + deg_to_rad(offset)
		var dir := Vector2(cos(a), sin(a))
		var shore := _find_shore(terrain, Vector2(from.x, from.z), dir, water)
		if shore.x == INF:
			continue
		var centre := shore + dir * (length * 0.5 + STERN_CLEARANCE)
		var pose := _pose_at(terrain, ship, centre, dir, length, beam, water)
		if pose.is_empty() or _crowded(pose.position, beam, taken):
			continue
		return pose
	return {}


## Beach positions already used by other ships under `root`.
static func taken_spots(root: Node, except: Node = null) -> Array:
	var out: Array = []
	for child in root.get_children():
		if child != except and child.has_meta(BEACH_POS_META):
			out.append(child.get_meta(BEACH_POS_META))
	return out


static func set_stowed(ship: Node3D, stowed: bool) -> void:
	for part in STOWED_PARTS:
		var n := ship.get_node_or_null(part) as Node3D
		if n:
			n.visible = not stowed
	for child in ship.get_children():
		if child is AudioStreamPlayer3D:
			(child as AudioStreamPlayer3D).stream_paused = stowed


static func _find_shore(terrain: TerrainRenderer, start: Vector2, dir: Vector2, water: float) -> Vector2:
	var s := 0.0
	while s < MAX_SEARCH_DIST:
		var p := start + dir * s
		var h := ground_height(terrain, p.x, p.y)
		if not is_nan(h) and h > water + MIN_DRY_HEIGHT:
			return p
		s += SEARCH_STEP
	return Vector2(INF, INF)


static func _pose_at(terrain: TerrainRenderer, ship: Node3D, c: Vector2, dir: Vector2, length: float, beam: float, water: float) -> Dictionary:
	var side := Vector2(-dir.y, dir.x)
	var dl := length * 0.4
	var db := beam * 0.4
	var h_bow := ground_height(terrain, c.x + dir.x * dl, c.y + dir.y * dl)
	var h_stern := ground_height(terrain, c.x - dir.x * dl, c.y - dir.y * dl)
	var h_a := ground_height(terrain, c.x + side.x * db, c.y + side.y * db)
	var h_b := ground_height(terrain, c.x - side.x * db, c.y - side.y * db)
	var h_mid := ground_height(terrain, c.x, c.y)
	for h in [h_bow, h_stern, h_a, h_b, h_mid]:
		if is_nan(h) or h < water + MIN_DRY_HEIGHT:
			return {}
	var pitch := atan2(h_bow - h_stern, 2.0 * dl)
	var cross := atan2(h_a - h_b, 2.0 * db)
	if absf(pitch) > MAX_PITCH or absf(cross) > MAX_CROSS_SLOPE:
		return {}
	# Node +X = bow, +Z = starboard; world dir (x, z) = (cos h, -sin h)
	var heading := atan2(-dir.y, dir.x)
	# side = starboard in world XZ: (sin h, cos h) = (-dir.y, dir.x); positive rotation.x lowers starboard
	var lean := MAX_LEAN * (0.4 + 0.6 * _hash01(ship.name)) * (1.0 if _hash01(ship.name + "s") < 0.5 else -1.0)
	var ground := maxf(h_mid, (h_bow + h_stern) * 0.5)
	var y := ground - keel_depth(ship) + absf(sin(lean)) * beam * 0.25
	return {
		"position": Vector3(c.x, y, c.y),
		"rotation": Vector3(-cross + lean, heading, pitch),
	}


static func _crowded(p: Vector3, beam: float, taken: Array) -> bool:
	for t in taken:
		var q: Vector3 = t
		if Vector2(p.x - q.x, p.z - q.z).length() < beam * SPACING_BEAMS:
			return true
	return false


## Terrain height under (x, z), ignoring ships and other clickables; NAN off the terrain.
static func ground_height(terrain: TerrainRenderer, x: float, z: float) -> float:
	var space := terrain.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 2000.0, z), Vector3(x, -500.0, z), TERRAIN_COLLISION_MASK)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return NAN
	return (hit.position as Vector3).y


## Distance from the ship origin (waterline) down to the keel bottom.
static func keel_depth(ship: Node3D) -> float:
	if ship.has_meta("keel_depth"):
		return ship.get_meta("keel_depth")
	var depth := 0.0
	var hull := ship.find_child("UnifiedHull", true, false) as MeshInstance3D
	if hull:
		depth = -hull.get_aabb().position.y
	ship.set_meta("keel_depth", depth)
	return depth


static func _hash01(s: String) -> float:
	return float(hash(s) & 0xffff) / 65535.0
