class_name TeaserPassingShips
extends RefCounted
## Decorative ships that circle offshore on the start-screen teaser (#58). Visual only.


const SHIP_COUNT := 3
const ROMS: Array[int] = [3, 5, 4]
const SPEEDS: Array[float] = [0.045, -0.032, 0.028]  # rad/s; mixed directions


## Place sail-ready ships on open water around the farm. Call before TeaserWorld._strip.
static func spawn(root: Node3D, terrain: TerrainRenderer, focus: Vector3, world_seed: int) -> void:
	if root == null or terrain == null:
		return
	var water_y: float = terrain.get_water_level()
	var probe := WorldGrid.new()
	var span := float(TeaserWorld.GRID_SIZE) * probe.TILE_SIZE
	probe.free()
	var ships_root := Node3D.new()
	ships_root.name = "PassingShips"
	root.add_child(ships_root)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world_seed, "teaser_ships"]) & 0x7fffffff
	for i in SHIP_COUNT:
		var look := ShipLook.create_new()
		look.stem_ornament_seed = rng.randi() & 0x7fffffff
		var n: int = ShipLook.PAINT_COLOR_COUNT
		look.top_strake_color = rng.randi() % n
		look.stem_ornament_color = rng.randi() % n
		look.flag_color = look.stem_ornament_color
		look.sail_color_1 = rng.randi() % n
		look.sail_color_2 = rng.randi() % n
		look.top_strake_stripes = ShipLook.random_stripes(look.top_strake_color)
		var gallery = load("res://dev_tools/ship_gallery_scene.gd")
		var ship: Node3D = gallery.build_ship(ROMS[i], look, false, 1)
		if ship == null:
			continue
		ship.name = "PassingShip_%d" % i
		var radius := span * rng.randf_range(0.48, 0.62)
		var angle := rng.randf() * TAU
		ship.set_meta("orbit_r", radius)
		ship.set_meta("orbit_a", angle)
		ship.set_meta("speed", SPEEDS[i])
		ship.set_meta("water_y", water_y + 0.15)
		ship.set_meta("focus_x", focus.x)
		ship.set_meta("focus_z", focus.z)
		_place(ship, focus, radius, angle, water_y + 0.15)
		ships_root.add_child(ship)
		# Drop anything interactive before the teaser strip runs.
		_strip_ship(ship)


## Advance each ship along its sea orbit. Safe when PassingShips is missing.
static func advance(root: Node3D, delta: float) -> void:
	if root == null:
		return
	var ships_root := root.get_node_or_null("PassingShips")
	if ships_root == null:
		return
	for ship in ships_root.get_children():
		if ship is not Node3D:
			continue
		var n := ship as Node3D
		var a: float = float(n.get_meta("orbit_a", 0.0)) + float(n.get_meta("speed", 0.03)) * delta
		n.set_meta("orbit_a", a)
		_place(n, Vector3(float(n.get_meta("focus_x", 0.0)), 0.0, float(n.get_meta("focus_z", 0.0))),
			float(n.get_meta("orbit_r", 40.0)), a, float(n.get_meta("water_y", 0.0)))


static func _place(ship: Node3D, focus: Vector3, radius: float, angle: float, water_y: float) -> void:
	ship.position = Vector3(focus.x + cos(angle) * radius, water_y, focus.z + sin(angle) * radius)
	# Face along the travel direction (tangent).
	var speed: float = float(ship.get_meta("speed", 0.03))
	ship.rotation.y = -angle + (PI * 0.5 if speed >= 0.0 else -PI * 0.5)


static func _strip_ship(node: Node) -> void:
	for child in node.get_children():
		if child is CollisionObject3D or child is CollisionShape3D or child is AudioStreamPlayer3D \
				or child is Timer or child is Label3D:
			node.remove_child(child)
			child.free()
		else:
			_strip_ship(child)
	if node.get_script() != null:
		node.set_script(null)
