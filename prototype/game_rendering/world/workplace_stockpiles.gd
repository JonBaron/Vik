class_name WorkplaceStockpiles
extends RefCounted
## Physical stock heaps beside each workplace (#120). Tier from stock amount; rebuild only on tier change.


## Stock thresholds: tier 0 empty, then 1–5, 6–20, 21–60, 61+.
const TIER_BREAKS: Array[int] = [1, 6, 21, 61]
## How many mesh pieces each tier shows.
const PIECES_PER_TIER: Array[int] = [0, 1, 3, 6, 10]

const SKIP_RESOURCES: Array[String] = ["honor"]


## Tier index 0..4 for a stock count.
static func tier_of(stock: int) -> int:
	if stock < TIER_BREAKS[0]:
		return 0
	if stock < TIER_BREAKS[1]:
		return 1
	if stock < TIER_BREAKS[2]:
		return 2
	if stock < TIER_BREAKS[3]:
		return 3
	return 4


static func pieces_for_tier(tier: int) -> int:
	return PIECES_PER_TIER[clampi(tier, 0, PIECES_PER_TIER.size() - 1)]


## Refresh heaps for one village. `v` holds workplaces and optional stockpile_root / stockpile_tiers.
func refresh(v: Dictionary, player: Player, height_at: Callable) -> void:
	if v.is_empty():
		return
	if not v.has("stockpile_root") or not is_instance_valid(v.stockpile_root):
		var root := Node3D.new()
		root.name = "Stockpiles"
		v.root.add_child(root)
		v.stockpile_root = root
		v.stockpile_tiers = {}
	var resources: Dictionary = player.resources if player else {}
	var workplaces: Dictionary = v.get("workplaces", {})
	for w in SettlementWorkView.WORKPLACES:
		var wid: String = w.id
		if wid == SettlementWorkView.LONGHOUSE_WORKPLACE:
			continue
		if not workplaces.has(wid):
			continue
		var rid: String = w.resource
		if rid in SKIP_RESOURCES:
			continue
		var stock: int = int(resources.get(rid, 0))
		var tier := tier_of(stock)
		var prev: int = int(v.stockpile_tiers.get(wid, -1))
		if tier == prev:
			continue
		v.stockpile_tiers[wid] = tier
		_rebuild_heap(v.stockpile_root, wid, rid, tier, workplaces[wid], height_at, hash([player.id if player else "", wid]))


func _rebuild_heap(root: Node3D, workplace_id: String, resource_id: String, tier: int,
		anchor: Vector3, height_at: Callable, seed: int) -> void:
	var name := "Heap_%s" % workplace_id
	var old := root.get_node_or_null(name)
	if old:
		root.remove_child(old)
		old.queue_free()
	var n := pieces_for_tier(tier)
	if n <= 0:
		return
	var heap := Node3D.new()
	heap.name = name
	var rng := RandomNumberGenerator.new()
	rng.seed = seed & 0x7fffffff
	# Offset toward the yard side of the workplace so heaps stay clear of the door.
	var base := Vector3(anchor.x + 1.4, 0.0, anchor.z + 0.6)
	for i in n:
		var ox := rng.randf_range(-0.55, 0.55)
		var oz := rng.randf_range(-0.45, 0.45)
		var x := base.x + ox
		var z := base.z + oz
		var y: float = float(height_at.call(x, z))
		var piece := _piece(resource_id, rng)
		piece.position = Vector3(x, y + piece.get_meta("lift", 0.1), z)
		piece.rotation.y = rng.randf_range(-0.4, 0.4)
		heap.add_child(piece)
	root.add_child(heap)


func _piece(resource_id: String, rng: RandomNumberGenerator) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var color := Color(0.45, 0.35, 0.25)
	var mesh: Mesh
	match resource_id:
		"lumber":
			var cyl := CylinderMesh.new()
			cyl.top_radius = rng.randf_range(0.08, 0.12)
			cyl.bottom_radius = cyl.top_radius
			cyl.height = rng.randf_range(1.1, 1.6)
			cyl.radial_segments = 8
			mesh = cyl
			color = Color(0.38, 0.26, 0.16)
			mi.rotation.z = PI * 0.5
			mi.set_meta("lift", cyl.top_radius)
		"planks":
			var box := BoxMesh.new()
			box.size = Vector3(rng.randf_range(1.0, 1.4), 0.06, 0.18)
			mesh = box
			color = Color(0.52, 0.40, 0.28)
			mi.set_meta("lift", 0.04)
		"bog_iron":
			var lump := BoxMesh.new()
			lump.size = Vector3(rng.randf_range(0.25, 0.4), 0.16, rng.randf_range(0.2, 0.35))
			mesh = lump
			color = Color(0.32, 0.20, 0.14)
			mi.set_meta("lift", 0.08)
		"crops":
			var sack := BoxMesh.new()
			sack.size = Vector3(0.35, 0.28, 0.28)
			mesh = sack
			color = Color(0.72, 0.62, 0.32)
			mi.set_meta("lift", 0.14)
		"wool":
			var wool := BoxMesh.new()
			wool.size = Vector3(0.4, 0.22, 0.32)
			mesh = wool
			color = Color(0.86, 0.84, 0.78)
			mi.set_meta("lift", 0.11)
		"iron":
			var bar := BoxMesh.new()
			bar.size = Vector3(0.55, 0.1, 0.12)
			mesh = bar
			color = Color(0.35, 0.36, 0.38)
			mi.set_meta("lift", 0.05)
		"cloth":
			var fold := BoxMesh.new()
			fold.size = Vector3(0.45, 0.08, 0.35)
			mesh = fold
			color = Color(0.55, 0.42, 0.35)
			mi.set_meta("lift", 0.04)
		"ship_parts":
			var part := BoxMesh.new()
			part.size = Vector3(0.7, 0.14, 0.2)
			mesh = part
			color = Color(0.30, 0.22, 0.16)
			mi.set_meta("lift", 0.07)
		"sail":
			var roll := CylinderMesh.new()
			roll.top_radius = 0.1
			roll.bottom_radius = 0.1
			roll.height = 0.9
			roll.radial_segments = 8
			mesh = roll
			color = Color(0.82, 0.78, 0.68)
			mi.rotation.z = PI * 0.5
			mi.set_meta("lift", 0.1)
		_:
			var fallback := BoxMesh.new()
			fallback.size = Vector3(0.3, 0.2, 0.3)
			mesh = fallback
			mi.set_meta("lift", 0.1)
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	mi.material_override = mat
	return mi
