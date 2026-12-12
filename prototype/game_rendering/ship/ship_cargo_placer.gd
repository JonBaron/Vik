class_name ShipCargoPlacer
extends RefCounted
## Cargo is shown as barrels on the deck. There is still one barrel spot per rom; how many are
## visible follows ShipUnit.cargo_holds (fill spread over those spots, not one node per good).
## Barrels are plain wooden cylinders about half the crew's height, put in a row along the
## centre line where the deck is free of crew and mast, midships first. Place after the crew (ShipCrewPlacer).

const BARREL_RADIUS: float = 0.27
const DEFAULT_CREW_HEIGHT: float = 1.7
const CREW_CLEARANCE: float = 0.42  ## Room around a seated or standing figure.
const HELM_CLEARANCE: float = 0.6   ## The helmsman also needs the tiller.
const MAST_CLEARANCE: float = 0.2
const EDGE_MARGIN: float = 0.04
const GAP: float = 0.03
const STEP: float = 0.05


## Adds "Cargo" with one hidden barrel per rom on free deck spots; show them with show_cargo.
static func place_cargo(ship: Node3D, design: ShipDesignParams, cd: ShipCurveData, wood_mat: Material) -> void:
	var rom := maxi(1, design.rib_count / 2)
	var hull_mesh := ship.get_node("Hull").get_child(0) as Node3D
	var outline: PackedVector2Array = hull_mesh.get_meta("deck_outline", PackedVector2Array())
	var deck_y := HullMeshGenerator.deck_surface_y(cd, design.beam)
	var height := barrel_height(ship)
	var cargo := Node3D.new()
	cargo.name = "Cargo"
	var mesh := CylinderMesh.new()
	mesh.top_radius = BARREL_RADIUS
	mesh.bottom_radius = BARREL_RADIUS
	mesh.height = height
	mesh.radial_segments = 14
	mesh.rings = 1
	var spots := free_spots(outline, _obstacles(ship), rom)
	for i in spots.size():
		var barrel := MeshInstance3D.new()
		barrel.name = "Barrel_%d" % i
		barrel.mesh = mesh
		barrel.material_override = wood_mat
		barrel.position = Vector3(spots[i].x, deck_y + height * 0.5, spots[i].y)
		barrel.visible = false
		cargo.add_child(barrel)
	ship.add_child(cargo)


## Show the first `holds` barrels (midships first) and hide the rest.
static func show_cargo(ship: Node3D, holds: int) -> void:
	var cargo := ship.get_node_or_null("Cargo")
	if cargo == null:
		return
	for i in cargo.get_child_count():
		(cargo.get_child(i) as Node3D).visible = i < holds


## Half the average height of the crew on board.
static func barrel_height(ship: Node3D) -> float:
	var crew := ship.get_node_or_null("Crew")
	var total := 0.0
	var n := 0
	if crew:
		for c in crew.get_children():
			if c.has_meta("height"):
				total += float(c.get_meta("height"))
				n += 1
	return 0.5 * (total / n if n > 0 else DEFAULT_CREW_HEIGHT)


## Up to `count` barrel centres (x, z) on the deck, clear of the obstacles (x, z, radius) and of
## each other: along the centre line from midships, then off it if the line is full.
static func free_spots(outline: PackedVector2Array, obstacles: Array[Vector3], count: int) -> Array[Vector2]:
	var spots: Array[Vector2] = []
	if outline.size() < 2:
		return spots
	var candidates: Array[Vector2] = []
	var x_min := INF
	var x_max := -INF
	for p in outline:
		x_min = minf(x_min, p.x)
		x_max = maxf(x_max, p.x)
	var x := x_min
	while x <= x_max:
		var half := minf(minf(half_width_at(outline, x - BARREL_RADIUS), half_width_at(outline, x + BARREL_RADIUS)), half_width_at(outline, x))
		var reach := half - BARREL_RADIUS - EDGE_MARGIN
		var z := 0.0
		while z <= reach:
			candidates.append(Vector2(x, z))
			if z > 0.0:
				candidates.append(Vector2(x, -z))
			z += STEP
		x += STEP
	# Along the centre line first (midships outward), off the centre line only when it is full.
	candidates.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return absf(a.y) * 100.0 + absf(a.x) < absf(b.y) * 100.0 + absf(b.x))
	for c in candidates:
		if spots.size() >= count:
			break
		var clear := true
		for o in obstacles:
			if c.distance_to(Vector2(o.x, o.y)) < o.z + BARREL_RADIUS:
				clear = false
				break
		if clear:
			for s in spots:
				if c.distance_to(s) < 2.0 * BARREL_RADIUS + GAP:
					clear = false
					break
		if clear:
			spots.append(c)
	return spots


## Inside half width of the deck at x (0 outside the deck).
static func half_width_at(outline: PackedVector2Array, x: float) -> float:
	for i in range(1, outline.size()):
		var a := outline[i - 1]
		var b := outline[i]
		if x >= minf(a.x, b.x) and x <= maxf(a.x, b.x):
			var f := (x - a.x) / (b.x - a.x) if absf(b.x - a.x) > 0.0001 else 0.0
			return lerpf(a.y, b.y, f)
	return 0.0


## Crew figures and the mast foot as (x, z, clearance).
static func _obstacles(ship: Node3D) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if ship.find_child("MastAndRigging", true, false) != null:
		out.append(Vector3(0.0, 0.0, MAST_CLEARANCE))
	var crew := ship.get_node_or_null("Crew")
	if crew:
		for c in crew.get_children():
			if c is Node3D and c.has_meta("height"):
				var p := (c as Node3D).position
				out.append(Vector3(p.x, p.z, CREW_CLEARANCE if c.has_meta("rower") else HELM_CLEARANCE))
	return out
