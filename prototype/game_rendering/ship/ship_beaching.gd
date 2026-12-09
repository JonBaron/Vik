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
const MAX_CROSS_SLOPE: float = deg_to_rad(8.0)
## First choice: the low beach strip, where no trees grow (TerrainDetails.FOLIAGE_MIN_HEIGHT_ABOVE_WATER).
const BEACH_STRIP_MAX_HEIGHT: float = 1.4
## Beached ships keep at least this many beams apart.
const SPACING_BEAMS: float = 2.4
const MAX_LEAN: float = deg_to_rad(3.0)
## Extra clear ground around a beached hull so tree crowns do not reach into it.
const CANOPY_CLEARANCE: float = 4.0
## Keel bottom profile resolution (samples along the hull) used to rest the ship on uneven ground.
const KEEL_SAMPLES: int = 11
## Step for the uphill (shore-normal) estimate at the waterline.
const GRADIENT_STEP: float = 3.0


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
	for max_height in [water + BEACH_STRIP_MAX_HEIGHT, INF]:
		var pose := _search(terrain, ship, from, base_angle, length, beam, water, max_height, taken)
		if not pose.is_empty():
			return pose
	return {}


static func _search(terrain: TerrainRenderer, ship: Node3D, from: Vector3, base_angle: float, length: float, beam: float,
		water: float, max_height: float, taken: Array) -> Dictionary:
	for offset in SEARCH_ANGLES:
		var a := base_angle + deg_to_rad(offset)
		var dir := Vector2(cos(a), sin(a))
		var shore := _find_shore(terrain, Vector2(from.x, from.z), dir, water)
		if shore.x == INF:
			continue
		# Bow straight up the beach, i.e. across the waterline rather than along the search ray
		var up_dir := _uphill(terrain, shore, dir)
		var centre := shore + up_dir * (length * 0.5 + STERN_CLEARANCE)
		var pose := _pose_at(terrain, ship, centre, up_dir, length, beam, water, max_height)
		if pose.is_empty() or _crowded(pose.position, beam, taken):
			continue
		return pose
	return {}


## Ground kept clear of trees around a beached ship: stern and bow (world XZ) and a radius taking in the canopy.
static func clear_zone(ship: Node3D, pose: Dictionary) -> Dictionary:
	var extent := ShipMotion.hull_extent(ship)
	var p: Vector3 = pose.position
	var h: float = pose.rotation.y
	var half := Vector2(cos(h), -sin(h)) * extent.x * 0.5
	var c := Vector2(p.x, p.z)
	return {"a": c - half, "b": c + half, "r": extent.y * 0.5 + CANOPY_CLEARANCE}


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


static func _pose_at(terrain: TerrainRenderer, ship: Node3D, c: Vector2, dir: Vector2, length: float, beam: float,
		water: float, max_height: float) -> Dictionary:
	var side := Vector2(-dir.y, dir.x)
	var profile := keel_profile(ship)
	var half := length * 0.5
	# Ground under the keel line, stern to bow, and under both bilges
	var xs := PackedFloat32Array()
	var ground := PackedFloat32Array()
	for i in KEEL_SAMPLES:
		var x := lerpf(-half, half, float(i) / float(KEEL_SAMPLES - 1))
		var h := ground_height(terrain, c.x + dir.x * x, c.y + dir.y * x)
		if is_nan(h) or h < water + MIN_DRY_HEIGHT or h > max_height:
			return {}
		xs.append(x)
		ground.append(h)
	var db := beam * 0.4
	var h_a := ground_height(terrain, c.x + side.x * db, c.y + side.y * db)
	var h_b := ground_height(terrain, c.x - side.x * db, c.y - side.y * db)
	if is_nan(h_a) or is_nan(h_b) or maxf(h_a, h_b) > max_height:
		return {}
	# Least-squares slope of the ground along the keel
	var mean_x := 0.0
	var mean_h := 0.0
	for i in KEEL_SAMPLES:
		mean_x += xs[i]
		mean_h += ground[i]
	mean_x /= KEEL_SAMPLES
	mean_h /= KEEL_SAMPLES
	var sxy := 0.0
	var sxx := 0.0
	for i in KEEL_SAMPLES:
		sxy += (xs[i] - mean_x) * (ground[i] - mean_h)
		sxx += (xs[i] - mean_x) * (xs[i] - mean_x)
	var pitch := atan(sxy / maxf(sxx, 1e-4))
	var cross := atan2(h_a - h_b, 2.0 * db)
	if absf(pitch) > MAX_PITCH or absf(cross) > MAX_CROSS_SLOPE:
		return {}
	# Lowest origin height that keeps the whole keel on or above the ground
	var y := -INF
	for i in KEEL_SAMPLES:
		y = maxf(y, ground[i] - xs[i] * sin(pitch) - profile[i] * cos(pitch))
	var lean := MAX_LEAN * (0.4 + 0.6 * _hash01(ship.name)) * (1.0 if _hash01(ship.name + "s") < 0.5 else -1.0)
	y += absf(sin(lean)) * beam * 0.15
	# Node +X = bow, +Z = starboard; world dir (x, z) = (cos h, -sin h); positive rotation.x lowers starboard
	return {
		"position": Vector3(c.x, y, c.y),
		"rotation": Vector3(-cross + lean, atan2(-dir.y, dir.x), pitch),
	}


## Uphill direction across the waterline at `p` (finite differences), falling back to `fallback`.
static func _uphill(terrain: TerrainRenderer, p: Vector2, fallback: Vector2) -> Vector2:
	var e := GRADIENT_STEP
	var hx0 := ground_height(terrain, p.x - e, p.y)
	var hx1 := ground_height(terrain, p.x + e, p.y)
	var hz0 := ground_height(terrain, p.x, p.y - e)
	var hz1 := ground_height(terrain, p.x, p.y + e)
	if is_nan(hx0) or is_nan(hx1) or is_nan(hz0) or is_nan(hz1):
		return fallback
	var g := Vector2(hx1 - hx0, hz1 - hz0)
	if g.length() < 1e-3:
		return fallback
	g = g.normalized()
	# Keep within 60 degrees of the search ray so the ship still lands on the settlement's side
	if g.dot(fallback) < 0.5:
		return fallback
	return g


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


## Keel bottom height (local y, below the waterline so negative) at KEEL_SAMPLES stations from stern to bow,
## measured from the hull mesh.
static func keel_profile(ship: Node3D) -> PackedFloat32Array:
	if ship.has_meta("keel_profile"):
		return ship.get_meta("keel_profile")
	var profile := PackedFloat32Array()
	profile.resize(KEEL_SAMPLES)
	profile.fill(INF)
	var hull := ship.find_child("UnifiedHull", true, false) as MeshInstance3D
	var half := ShipMotion.hull_extent(ship).x * 0.5
	if hull and hull.mesh:
		var to_ship := ship.global_transform.affine_inverse() * hull.global_transform if ship.is_inside_tree() else hull.transform
		for surf in hull.mesh.get_surface_count():
			var verts: PackedVector3Array = hull.mesh.surface_get_arrays(surf)[Mesh.ARRAY_VERTEX]
			for v in verts:
				var p: Vector3 = to_ship * v
				var i := clampi(roundi((p.x / half * 0.5 + 0.5) * float(KEEL_SAMPLES - 1)), 0, KEEL_SAMPLES - 1)
				profile[i] = minf(profile[i], p.y)
	# Stations without hull (beyond the stems) do not touch the ground
	for i in KEEL_SAMPLES:
		if profile[i] == INF:
			profile[i] = 0.0
	ship.set_meta("keel_profile", profile)
	return profile


static func _hash01(s: String) -> float:
	return float(hash(s) & 0xffff) / 65535.0
