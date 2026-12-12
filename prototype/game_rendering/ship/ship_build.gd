class_name ShipBuild
extends RefCounted
## Builds one ship (ShipGenerator.create_ship) in parts, so the world can spread a new ship over several
## frames instead of stalling one (#91). prepare() does the heavy, self-contained work (curves, hull mesh,
## wood images) and may run on a worker thread (start_async); step() then adds one part per call on the main
## thread: materials and rigging, each crew figure, finishing touches. The ship is not in the scene tree
## while it is built.

var ship: Node3D
var _opts: Dictionary
var _design: ShipDesignParams
var _cd: ShipCurveData
var _hull_mesh: MeshInstance3D
var _wood_images: Dictionary
var _steps: Array[Callable] = []
var _next_step: int = 0
var _planned: bool = false
var _prepared: bool = false
var _task_id: int = -1


## opts: the optional ShipGenerator.create_ship parameters by name (curves_only, show_debug_curves,
## flag_color, preview_only, enable_oar_wakes, enable_hull_waterline_wake, enable_stern_wake, stem_curl,
## stem_ornament_seed, wood_seed, wood_type).
func _init(length: float, beam: float, rib_count: int, opts: Dictionary = {}) -> void:
	_opts = opts
	ship = Node3D.new()
	ship.name = "Ship"
	# Read by buoyancy (ShipMotion) and the ocean shader's calm zone around the hull
	ship.set_meta("hull_extent", Vector2(length, beam))
	var stem_ornament_seed: int = opts.get("stem_ornament_seed", -1)
	if stem_ornament_seed >= 0:
		ship.set_meta("stem_ornament_seed", stem_ornament_seed)
	var wood_seed: int = opts.get("wood_seed", -1)
	if wood_seed < 0:
		wood_seed = randi() & 0x7fffffff
	var wood_type: int = opts.get("wood_type", -1)
	if wood_type < 0:
		wood_type = ShipLook.random_wood_type()
	ship.set_meta("wood_seed", wood_seed)
	ship.set_meta("wood_type", wood_type)
	_design = ShipDesignParams.new({
		"length": length,
		"beam": beam,
		"rib_count": rib_count,
		"depth": beam * 0.45,
		"strake_count": ShipDesignParams.calculate_strake_count(rib_count),
		"stem_curl": float(opts.get("stem_curl", -1.0)),
		"stem_ornament_seed": stem_ornament_seed,
		"wood_seed": wood_seed,
		"wood_type": wood_type,
	})


## Heavy part of the build: curves and the wood images. Images only, no nodes, so a worker thread is safe.
## The hull mesh is a node and is created on the main thread by the first step.
func prepare() -> void:
	_cd = ShipCurveData.calculate(_design)
	if not _opts.get("curves_only", false):
		_wood_images = ShipWoodTextureGenerator.ship_images(_design.wood_seed, _design.wood_type, _design.beam)
	_prepared = true


func start_async() -> void:
	_task_id = WorkerThreadPool.add_task(prepare, false, "ShipBuild")


## True once prepare() has finished, so step() will not wait.
func is_ready() -> bool:
	if _task_id >= 0 and WorkerThreadPool.is_task_completed(_task_id):
		_join()
	return _prepared and _task_id < 0


## Adds the next part. Returns true when the ship is complete.
func step() -> bool:
	if _task_id >= 0:
		_join()
	if not _prepared:
		prepare()
	if not _planned:
		_plan_steps()
		_planned = true
	elif _next_step < _steps.size():
		_steps[_next_step].call()
		_next_step += 1
	return is_done()


func is_done() -> bool:
	return _planned and _next_step >= _steps.size()


## More parts to add after the current ones (e.g. the real crew, ShipCrewPlacer.roster_steps).
func add_steps(steps: Array[Callable]) -> void:
	_steps.append_array(steps)


func run() -> Node3D:
	while not step():
		pass
	return ship


## Waits for a running prepare() and frees the unfinished ship.
func cancel() -> void:
	if _task_id >= 0:
		_join()
	if is_instance_valid(ship) and not ship.is_inside_tree():
		ship.free()


func _join() -> void:
	WorkerThreadPool.wait_for_task_completion(_task_id)
	_task_id = -1


func _plan_steps() -> void:
	if _opts.get("curves_only", false):
		ship.add_child(ShipCurveVisualizer.create_design_curves(_design, _cd))
		return
	var preview_only: bool = _opts.get("preview_only", false)
	var wood := ShipWoodTextureGenerator.materials_from_images(_wood_images)
	var oar_mat: StandardMaterial3D = wood.oar
	_steps.append(_add_hull.bind(wood))
	_steps.append(_add_rigging.bind(oar_mat, preview_only))
	_steps.append_array(ShipCrewPlacer.crew_steps(ship, _design, _cd, oar_mat))
	_steps.append(func() -> void: _finish(oar_mat, preview_only))


func _add_hull(wood: Dictionary) -> void:
	var hull := Node3D.new()
	hull.name = "Hull"
	_hull_mesh = HullMeshGenerator.create_hull_mesh(_design, _cd)
	HullMeshGenerator.apply_wood(_hull_mesh, wood)
	hull.add_child(_hull_mesh)
	ship.add_child(hull)


func _add_rigging(oar_mat: StandardMaterial3D, preview_only: bool) -> void:
	var hull := ship.get_node("Hull") as Node3D
	if _opts.get("show_debug_curves", false):
		ship.add_child(ShipCurveVisualizer.create_design_curves(_design, _cd))
	hull.add_child(ShipAccessoryGenerator.create_oarlocks(_design, _cd, _hull_mesh.mesh.surface_get_material(1)))
	# Always generate oars (for rowing when sailing into the wind)
	if not preview_only:
		var oars = ShipAccessoryGenerator.create_oars(_design, _cd, oar_mat)
		oars.visible = false
		ship.add_child(oars)
	# Mast/yard/sail only when the unit has a rig (#116). Sail stays hidden until under way.
	if _opts.get("include_mast", true):
		var mast = MastRiggingGenerator.create_mast(_design, _cd, _opts.get("flag_color", Color(0.8, 0.1, 0.1)))
		ship.add_child(mast)
		var sail_node = mast.find_child("Sail", true, false)
		if sail_node:
			sail_node.visible = false
	# Steering oar (styrror) at stern starboard (all ships)
	ship.add_child(ShipAccessoryGenerator.create_steering_oar(_design, _cd, oar_mat))


func _finish(oar_mat: StandardMaterial3D, preview_only: bool) -> void:
	ShipCrewPlacer.aim_oars_at_rowers(ship, ShipAccessoryGenerator.oar_length_for(_design), oar_mat)
	ShipCargoPlacer.place_cargo(ship, _design, _cd, oar_mat)
	# Water shader handles foam: shoreline (depth), hull foam + short stern wake (ship_data[] via
	# WorldWaterWakeSync) and wave crests; these meshes are opt-in.
	if preview_only:
		return
	if _opts.get("enable_oar_wakes", false):
		ship.add_child(ShipWakeGenerator.create_oar_wakes(_design, _cd))
	if _opts.get("enable_hull_waterline_wake", false):
		ship.add_child(ShipWakeGenerator.create_hull_waterline_wake(_design, _cd))
	if _opts.get("enable_stern_wake", false):
		ship.add_child(ShipWakeGenerator.create_stern_wake(_design, _cd))
	var ocean_stream = load("res://game_rendering/ship/assets/audio/ocean_loop.wav") as AudioStream
	if ocean_stream:
		var ocean_player = AudioStreamPlayer3D.new()
		ocean_player.name = "OceanAudio"
		ocean_player.stream = ocean_stream
		ocean_player.volume_db = 15.0
		ocean_player.max_distance = 600.0
		ocean_player.unit_size = 30.0
		ocean_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		ship.add_child(ocean_player)
