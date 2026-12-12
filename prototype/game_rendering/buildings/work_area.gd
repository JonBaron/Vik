class_name WorkArea
extends RefCounted
## Outdoor workplaces that replace a generic house: field, logging site, sheepfold and bog-iron dig,
## plus the boatwright's stocks on the inland side of a naust. Each kind takes a seed, a capacity
## step and a ground callable, and returns one group with a footprint and work positions.
## Crops, fences, pits and stacks are single meshes. Visibility ends at LOD_DISTANCE; the parent
## farmstead still follows the fog of war.

const LOD_DISTANCE: float = 480.0
const KINDS: Array[String] = ["aker", "hogst", "sauekve", "myrmalm"]
const _NATURE := "res://game_rendering/world/assets/Ultimate Nature Pack by Quaternius/FBX/"
const _TREES: Array[String] = ["PineTree_1.fbx", "PineTree_3.fbx", "BirchTree_2.fbx", "CommonTree_2.fbx"]
const _STUMPS: Array[String] = ["TreeStump.fbx", "TreeStump_Moss.fbx"]
const _LOGS: Array[String] = ["WoodLog.fbx", "WoodLog_Moss.fbx"]

## Capacity steps grow with built slots. Farms may use more than two steps (#124).
const _STEPS: Dictionary = {
	"aker": [
		{"length": 8.0, "width": 6.5, "rows": 4},
		{"length": 12.0, "width": 8.5, "rows": 7},
		{"length": 14.0, "width": 10.0, "rows": 9},
		{"length": 16.0, "width": 11.0, "rows": 11},
	],
	"hogst": [
		{"length": 9.0, "width": 7.0, "trees": 2, "stumps": 1, "logs": 2, "brush": 2},
		{"length": 12.0, "width": 9.0, "trees": 4, "stumps": 2, "logs": 4, "brush": 3},
		{"length": 14.0, "width": 10.5, "trees": 6, "stumps": 3, "logs": 6, "brush": 4},
	],
	"sauekve": [
		{"length": 9.0, "width": 7.0, "sheep": 3},
		{"length": 12.0, "width": 8.5, "sheep": 6},
	],
	"myrmalm": [
		{"length": 7.5, "width": 6.0, "pits": 2},
		{"length": 10.5, "width": 7.5, "pits": 4},
	],
}


static func is_area(kind: String) -> bool:
	return KINDS.has(kind)


static func footprint(kind: String, capacity: int) -> Vector2:
	var step: Dictionary = _step(kind, capacity)
	return Vector2(float(step.length), float(step.width))


## Layout entry fields for SettlementGenerator: method "work", size is the footprint.
static func layout_spec(kind: String, seed: int, capacity: int = 1) -> Dictionary:
	var size := footprint(kind, capacity)
	var params := {
		"seed": seed,
		"kind": kind,
		"capacity": maxi(1, capacity),
		"length": size.x,
		"width": size.y,
		"door_wall": "long",
		"door_offset": 0.0,
		"door_width": 1.6,
		"phase": 4,
	}
	return {"function": kind, "method": "work", "params": params, "size": size}


## Local positions where people stand, just in front of the area (+Z, toward the yard).
static func work_positions(kind: String, seed: int, capacity: int) -> PackedVector3Array:
	var size := footprint(kind, capacity)
	var rng := _rng(seed, kind, "work")
	var count := clampi(1 + maxi(capacity, 1), 2, 5)
	if kind == "sauekve":
		count = mini(count, 2)
	var out := PackedVector3Array()
	var z := size.y * 0.5 + 0.45
	var span := size.x * 0.55
	for i in count:
		var x := lerpf(-span * 0.5, span * 0.5, float(i) / float(maxi(count - 1, 1)))
		x += rng.randf_range(-0.05, 0.05)
		out.append(Vector3(x, 0.0, z))
	return out


static func build(kind: String, seed: int, capacity: int, ground: Callable, phase: int = 4) -> Node3D:
	var size := footprint(kind, capacity)
	var root := Node3D.new()
	root.name = kind
	root.set_meta("footprint", size)
	match kind:
		"aker":
			_add_ground(root, ground, size, Color(0.34, 0.27, 0.16), 6, 4)
			_add_crops(root, ground, size, seed, capacity, phase)
		"hogst":
			_add_ground(root, ground, size, Color(0.30, 0.28, 0.20), 5, 4)
			_add_logging(root, ground, size, seed, capacity)
		"sauekve":
			_add_ground(root, ground, size, Color(0.36, 0.40, 0.24), 5, 4)
			_add_fold(root, ground, size, seed, capacity)
		"myrmalm":
			_add_ground(root, ground, size, Color(0.24, 0.20, 0.14), 5, 4)
			_add_bog(root, ground, size, seed, capacity)
	var spots := _on_ground(work_positions(kind, seed, capacity), ground)
	_finish(root, kind, size, spots, capacity, phase)
	return root


## Stocks and a plank stack on the inland side of a naust (local -X). The gable door stays +X,
## toward the water, so fishing boats and the boatwright do not share the same ground.
static func attach_boatyard(naust: Node3D, seed: int) -> void:
	var fp: Vector2 = naust.get_meta("footprint", Vector2(10.0, 5.5))
	var walls: Vector2 = naust.get_meta("wall_size", fp)
	var rng := _rng(seed, "batplass", "yard")
	var yard := Node3D.new()
	yard.name = "Batplass"
	var inland := -walls.x * 0.5 - 0.9
	var keel := _box_mesh(Vector3(2.4, 0.18, 0.28), Color(0.40, 0.30, 0.20))
	var keel_node := _instance(keel, Vector3(inland, 0.72, 0.0))
	yard.add_child(keel_node)
	for side in [-0.45, 0.45]:
		yard.add_child(_instance(_box_mesh(Vector3(0.12, 0.7, 0.12), Color(0.32, 0.24, 0.16)),
			Vector3(inland - 0.55, 0.35, side)))
		yard.add_child(_instance(_box_mesh(Vector3(0.12, 0.7, 0.12), Color(0.32, 0.24, 0.16)),
			Vector3(inland + 0.55, 0.35, side)))
	var stack_z := fp.y * 0.5 - 0.7
	for i in 4:
		var plank := _instance(_box_mesh(Vector3(1.6, 0.08, 0.22), Color(0.50, 0.40, 0.28)),
			Vector3(inland, 0.08 + float(i) * 0.08, stack_z + rng.randf_range(-0.04, 0.04)))
		plank.rotation.y = rng.randf_range(-0.08, 0.08)
		yard.add_child(plank)
	naust.add_child(yard)
	var spots := PackedVector3Array()
	spots.append(Vector3(inland, 0.0, -0.9))
	spots.append(Vector3(inland + 0.4, 0.0, 0.95))
	naust.set_meta("work_positions", spots)
	_cull(yard)


## Rebuild field crops for a season phase. Other workplaces ignore it.
static func apply_phase_under(root: Node, phase: int) -> void:
	if root == null:
		return
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is Node3D and str(node.get_meta("work_kind", "")) == "aker":
			_refresh_crops(node as Node3D, phase)
		for child in node.get_children():
			stack.append(child)


static func crop_height(phase: int) -> float:
	match clampi(phase, 0, 7):
		0, 1:
			return 0.06
		2:
			return 0.18
		3:
			return 0.38
		4, 5:
			return 0.72
		6:
			return 0.5
		_:
			return 0.1


static func crop_color(phase: int) -> Color:
	if phase <= 1 or phase >= 7:
		return Color(0.46, 0.38, 0.22)
	if phase == 6:
		return Color(0.62, 0.50, 0.20)
	return Color(0.30, 0.48, 0.18)


static func _step(kind: String, capacity: int) -> Dictionary:
	var steps: Array = _STEPS[kind]
	var index := clampi(maxi(capacity, 1) - 1, 0, steps.size() - 1)
	return steps[index]


static func _finish(root: Node3D, kind: String, size: Vector2, spots: PackedVector3Array, capacity: int, phase: int) -> void:
	root.set_meta("function", kind)
	root.set_meta("method", "work")
	root.set_meta("work_kind", kind)
	root.set_meta("footprint", size)
	root.set_meta("wall_size", size)
	root.set_meta("work_positions", spots)
	root.set_meta("capacity", maxi(1, capacity))
	root.set_meta("phase", phase)
	var ridge := 2.4
	var barn := root.get_node_or_null("Fjos") as Node3D
	if barn:
		ridge = maxf(ridge, barn.position.y + float(barn.get_meta("ridge_height", 2.4)))
	root.set_meta("ridge_height", ridge)
	_cull(root)


static func _on_ground(spots: PackedVector3Array, ground: Callable) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p in spots:
		out.append(Vector3(p.x, float(ground.call(p.x, p.z)), p.z))
	return out


static func _add_ground(root: Node3D, ground: Callable, size: Vector2, color: Color, cells_x: int, cells_z: int) -> void:
	var mesh := _draped(ground, size.x, size.y, cells_x, cells_z, 0.03)
	var node := MeshInstance3D.new()
	node.name = "Ground"
	node.mesh = mesh
	node.material_override = _mat(color)
	root.add_child(node)


static func _add_crops(root: Node3D, ground: Callable, size: Vector2, seed: int, capacity: int, phase: int) -> void:
	var step: Dictionary = _step("aker", capacity)
	var rows: int = int(step.rows)
	var samples := 6
	var packed := PackedFloat32Array()
	var span := size.y * 0.62
	var z_start := -size.y * 0.5 + 0.45
	for r in rows:
		var z := z_start + span * (float(r) + 0.5) / float(rows)
		for s in samples:
			var x := lerpf(-size.x * 0.42, size.x * 0.42, float(s) / float(samples - 1))
			packed.append(float(ground.call(x, z)))
	root.set_meta("crop_rows", rows)
	root.set_meta("crop_samples", samples)
	root.set_meta("crop_heights", packed)
	root.set_meta("crop_seed", seed)
	_add_furrows(root, ground, size, rows)
	_refresh_crops(root, phase)


## Dark soil strips between crop rows so the field reads as tilled ground, not a solid carpet.
static func _add_furrows(root: Node3D, ground: Callable, size: Vector2, rows: int) -> void:
	var old := root.get_node_or_null("Furrows")
	if old:
		root.remove_child(old)
		old.free()
	var span := size.y * 0.62
	var z_start := -size.y * 0.5 + 0.45
	var samples := 6
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_w := 0.12
	for r in rows - 1:
		var z0 := z_start + span * (float(r) + 0.5) / float(rows)
		var z1 := z_start + span * (float(r + 1) + 0.5) / float(rows)
		var z := (z0 + z1) * 0.5
		for s in samples - 1:
			var x0 := lerpf(-size.x * 0.42, size.x * 0.42, float(s) / float(samples - 1))
			var x1 := lerpf(-size.x * 0.42, size.x * 0.42, float(s + 1) / float(samples - 1))
			var y0: float = ground.call(x0, z)
			var y1: float = ground.call(x1, z)
			var lift := 0.04
			_quad(st,
				Vector3(x0, y0 + lift, z - half_w),
				Vector3(x1, y1 + lift, z - half_w),
				Vector3(x1, y1 + lift, z + half_w),
				Vector3(x0, y0 + lift, z + half_w))
	var node := MeshInstance3D.new()
	node.name = "Furrows"
	node.mesh = st.commit()
	node.material_override = _mat(Color(0.28, 0.20, 0.12))
	node.visibility_range_end = LOD_DISTANCE
	root.add_child(node)


static func _refresh_crops(root: Node3D, phase: int) -> void:
	var old := root.get_node_or_null("Crops")
	if old:
		root.remove_child(old)
		old.free()
	var rows: int = int(root.get_meta("crop_rows"))
	var samples: int = int(root.get_meta("crop_samples"))
	var packed: PackedFloat32Array = root.get_meta("crop_heights")
	var size: Vector2 = root.get_meta("footprint")
	var height := crop_height(phase)
	var span := size.y * 0.62
	var z_start := -size.y * 0.5 + 0.45
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_w := 0.28
	for r in rows:
		var z := z_start + span * (float(r) + 0.5) / float(rows)
		for s in samples - 1:
			var x0 := lerpf(-size.x * 0.42, size.x * 0.42, float(s) / float(samples - 1))
			var x1 := lerpf(-size.x * 0.42, size.x * 0.42, float(s + 1) / float(samples - 1))
			var y0: float = packed[r * samples + s]
			var y1: float = packed[r * samples + s + 1]
			var g0 := Vector3(x0, y0, z - half_w)
			var g1 := Vector3(x1, y1, z - half_w)
			var g2 := Vector3(x1, y1, z + half_w)
			var g3 := Vector3(x0, y0, z + half_w)
			var up := Vector3.UP * height
			_quad(st, g0 + up, g1 + up, g2 + up, g3 + up)
			_quad(st, g0, g1, g1 + up, g0 + up)
			_quad(st, g2, g3, g3 + up, g2 + up)
	var node := MeshInstance3D.new()
	node.name = "Crops"
	node.mesh = st.commit()
	node.material_override = _mat(crop_color(phase))
	node.visibility_range_end = LOD_DISTANCE
	root.add_child(node)
	root.set_meta("phase", phase)
	root.set_meta("crop_height", height)


static func _add_logging(root: Node3D, ground: Callable, size: Vector2, seed: int, capacity: int) -> void:
	var step: Dictionary = _step("hogst", capacity)
	var rng := _rng(seed, "hogst", "props")
	var trees: int = int(step.trees)
	for i in trees:
		var at := _scatter(rng, size, 0.7)
		_add_nature(root, _TREES[rng.randi() % _TREES.size()], at, ground, rng.randf() * TAU, rng.randf_range(0.45, 0.7))
	for i in int(step.stumps):
		var at := _scatter(rng, size, 0.8)
		_add_nature(root, _STUMPS[rng.randi() % _STUMPS.size()], at, ground, rng.randf() * TAU, rng.randf_range(0.7, 1.0))
	## Felled trunks from the Nature Pack, lying on the ground (#129).
	for i in int(step.logs):
		var at := _scatter(rng, size, 0.55)
		var y: float = ground.call(at.x, at.y)
		var packed := load(_NATURE + _LOGS[rng.randi() % _LOGS.size()]) as PackedScene
		var log: Node3D
		if packed:
			log = packed.instantiate()
			log.scale = Vector3.ONE * (QuaterniusScale.ASSET_SCALE * rng.randf_range(0.75, 1.05))
		else:
			log = _instance(_box_mesh(Vector3(rng.randf_range(1.4, 2.2), 0.22, 0.22), Color(0.38, 0.28, 0.18)), Vector3.ZERO)
		log.name = "FeltStokk_%d" % i
		log.position = Vector3(at.x, y, at.y)
		log.rotation = Vector3(0.0, rng.randf() * TAU, rng.randf_range(-0.08, 0.08))
		_cull(log)
		root.add_child(log)
	for i in int(step.get("brush", 0)):
		var at := _scatter(rng, size, 0.5)
		var y: float = ground.call(at.x, at.y)
		var chip := _instance(_box_mesh(Vector3(rng.randf_range(0.25, 0.45), 0.06, rng.randf_range(0.2, 0.35)),
			Color(0.33, 0.28, 0.18)), Vector3(at.x, y + 0.03, at.y))
		chip.name = "Kvist_%d" % i
		chip.rotation.y = rng.randf() * TAU
		root.add_child(chip)
	## Corded stack inland of the yard edge — separate from #120 store heaps.
	var stack_at := Vector3(0.0, 0.0, -size.y * 0.18)
	var base_y: float = ground.call(stack_at.x, stack_at.z)
	var layers := 3 + mini(capacity, 2)
	for i in layers:
		var beam := _instance(_box_mesh(Vector3(1.8, 0.16, 0.16), Color(0.42, 0.32, 0.2)),
			Vector3(stack_at.x, base_y + 0.1 + float(i) * 0.16, stack_at.z))
		beam.name = "Vedstabel_%d" % i
		beam.rotation.y = (0.5 if i % 2 else 0.0) + rng.randf_range(-0.05, 0.05)
		root.add_child(beam)
	root.set_meta("logging_trees", trees)
	root.set_meta("logging_stumps", int(step.stumps))
	root.set_meta("logging_logs", int(step.logs))


static func _add_fold(root: Node3D, ground: Callable, size: Vector2, seed: int, capacity: int) -> void:
	var step: Dictionary = _step("sauekve", capacity)
	var barn_len := 5.2
	var barn_pos := Vector3(-size.x * 0.5 + barn_len * 0.5 + 0.3, 0.0, -size.y * 0.08)
	var barn_ground := func(x: float, z: float) -> float:
		return float(ground.call(x + barn_pos.x, z + barn_pos.z))
	var barn := BuildingGenerator.build("fjos", seed, {
		"length": barn_len, "width": minf(4.4, size.y - 1.2), "wall_height": 1.85, "door_offset": 0.0,
	}, barn_ground)
	barn.name = "Fjos"
	barn.position = barn_pos
	root.add_child(barn)
	_add_fence(root, ground, size, barn_pos.x + barn_len * 0.5)
	var rng := _rng(seed, "sauekve", "sheep")
	var sheep_mesh := _sheep_mesh()
	for i in int(step.sheep):
		var at := Vector2(rng.randf_range(barn_pos.x + barn_len * 0.5 + 0.6, size.x * 0.5 - 0.6), rng.randf_range(-size.y * 0.32, size.y * 0.28))
		var y: float = ground.call(at.x, at.y)
		var sheep := _instance(sheep_mesh, Vector3(at.x, y, at.y))
		sheep.rotation.y = rng.randf() * TAU
		sheep.name = "Sau_%d" % i
		root.add_child(sheep)


static func _add_fence(root: Node3D, ground: Callable, size: Vector2, open_x: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z0 := -size.y * 0.5 + 0.35
	var z1 := size.y * 0.5 - 0.35
	var x0 := open_x + 0.15
	var x1 := size.x * 0.5 - 0.35
	_fence_run(st, ground, Vector3(x0, 0, z0), Vector3(x1, 0, z0))
	_fence_run(st, ground, Vector3(x1, 0, z0), Vector3(x1, 0, z1))
	_fence_run(st, ground, Vector3(x1, 0, z1), Vector3(x0, 0, z1))
	var node := MeshInstance3D.new()
	node.name = "Gjerde"
	node.mesh = st.commit()
	node.material_override = _mat(Color(0.40, 0.32, 0.22))
	root.add_child(node)


static func _fence_run(st: SurfaceTool, ground: Callable, a: Vector3, b: Vector3) -> void:
	var length := Vector2(b.x - a.x, b.z - a.z).length()
	var posts := maxi(2, int(round(length / 1.8)) + 1)
	for i in posts - 1:
		var t0 := float(i) / float(posts - 1)
		var t1 := float(i + 1) / float(posts - 1)
		var p0 := a.lerp(b, t0)
		var p1 := a.lerp(b, t1)
		p0.y = float(ground.call(p0.x, p0.z))
		p1.y = float(ground.call(p1.x, p1.z))
		var rail := (p0 + p1) * 0.5 + Vector3.UP * 0.55
		var along := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z)
		var span := maxf(along.length(), 0.2)
		var rail_size := Vector3(span, 0.08, 0.08) if absf(along.x) >= absf(along.z) else Vector3(0.08, 0.08, span)
		_add_box(st, rail, rail_size, Vector3.RIGHT)
		_add_box(st, p0 + Vector3.UP * 0.4, Vector3(0.1, 0.8, 0.1), Vector3.UP)


static func _add_bog(root: Node3D, ground: Callable, size: Vector2, seed: int, capacity: int) -> void:
	var step: Dictionary = _step("myrmalm", capacity)
	var rng := _rng(seed, "myrmalm", "pits")
	var pits: int = int(step.pits)
	for i in pits:
		var at := _scatter(rng, size, 0.9)
		var y: float = ground.call(at.x, at.y)
		var pit := _instance(_box_mesh(Vector3(rng.randf_range(0.9, 1.3), 0.08, rng.randf_range(0.7, 1.0)), Color(0.16, 0.13, 0.1)),
			Vector3(at.x, y + 0.02, at.y))
		root.add_child(pit)
		var spoil := _instance(_box_mesh(Vector3(0.45, 0.18, 0.35), Color(0.28, 0.22, 0.16)),
			Vector3(at.x + 0.55, y + 0.1, at.y))
		root.add_child(spoil)
	var heap_n := 3 if capacity <= 1 else 5
	var hx := size.x * 0.28
	var hz := -size.y * 0.12
	var hy: float = ground.call(hx, hz)
	for i in heap_n:
		var lump := _instance(_box_mesh(Vector3(0.38, 0.22, 0.3), Color(0.42, 0.26, 0.16)),
			Vector3(hx + rng.randf_range(-0.35, 0.35), hy + 0.1 + float(i) * 0.05, hz + rng.randf_range(-0.3, 0.3)))
		root.add_child(lump)


static func _add_nature(root: Node3D, scene_name: String, at: Vector2, ground: Callable, yaw: float, scale: float) -> void:
	var y: float = ground.call(at.x, at.y)
	var packed := load(_NATURE + scene_name) as PackedScene
	var node: Node3D
	if packed:
		node = packed.instantiate()
		node.scale = Vector3.ONE * (QuaterniusScale.ASSET_SCALE * scale)
	else:
		node = _instance(_box_mesh(Vector3(0.4, 2.2, 0.4), Color(0.22, 0.32, 0.16)), Vector3.ZERO)
	node.position = Vector3(at.x, y, at.y)
	node.rotation.y = yaw
	root.add_child(node)


static func _scatter(rng: RandomNumberGenerator, size: Vector2, margin: float) -> Vector2:
	return Vector2(rng.randf_range(-size.x * 0.5 + margin, size.x * 0.5 - margin),
		rng.randf_range(-size.y * 0.5 + margin, size.y * 0.32))


static func _sheep_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st, Vector3(0.0, 0.55, 0.0), Vector3(0.78, 0.42, 0.4), Vector3.RIGHT)
	_add_box(st, Vector3(0.42, 0.72, 0.0), Vector3(0.28, 0.24, 0.22), Vector3.RIGHT)
	for x in [-0.22, 0.22]:
		for z in [-0.12, 0.12]:
			_add_box(st, Vector3(x, 0.18, z), Vector3(0.08, 0.36, 0.08), Vector3.UP)
	var mesh := st.commit()
	mesh.surface_set_material(0, _mat(Color(0.86, 0.84, 0.78)))
	return mesh


static func _draped(ground: Callable, length: float, width: float, cells_x: int, cells_z: int, lift: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ix in cells_x:
		for iz in cells_z:
			var corners: Array[Vector3] = []
			for c in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var x := lerpf(-length * 0.5, length * 0.5, float(ix + c.x) / float(cells_x))
				var z := lerpf(-width * 0.5, width * 0.5, float(iz + c.y) / float(cells_z))
				corners.append(Vector3(x, float(ground.call(x, z)) + lift, z))
			_quad(st, corners[0], corners[1], corners[2], corners[3])
	return st.commit()


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(d)


static func _box_mesh(size: Vector3, color: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st, Vector3.ZERO, size, Vector3.UP)
	var mesh := st.commit()
	var mat := _mat(color)
	mesh.surface_set_material(0, mat)
	return mesh


static func _add_box(st: SurfaceTool, center: Vector3, size: Vector3, _along: Vector3) -> void:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var faces: Array = [
		[Vector3(-hx, -hy, hz), Vector3(hx, -hy, hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz)],
		[Vector3(hx, -hy, -hz), Vector3(-hx, -hy, -hz), Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz)],
		[Vector3(-hx, hy, hz), Vector3(hx, hy, hz), Vector3(hx, hy, -hz), Vector3(-hx, hy, -hz)],
		[Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz), Vector3(hx, -hy, hz), Vector3(-hx, -hy, hz)],
		[Vector3(hx, -hy, hz), Vector3(hx, -hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, hy, hz)],
		[Vector3(-hx, -hy, -hz), Vector3(-hx, -hy, hz), Vector3(-hx, hy, hz), Vector3(-hx, hy, -hz)],
	]
	for face in faces:
		_quad(st, center + face[0], center + face[1], center + face[2], center + face[3])


static func _instance(mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	return node


static func _mat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	return mat


static func _cull(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).visibility_range_end = LOD_DISTANCE
		(node as GeometryInstance3D).visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	for child in node.get_children():
		_cull(child)


static func _rng(seed: int, kind: String, purpose: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed, kind, purpose])
	return rng
