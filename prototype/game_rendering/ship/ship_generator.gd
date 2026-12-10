class_name ShipGenerator
extends RefCounted
## Main ship generator class - coordinates all ship generation
##
## Usage:
##   var ship = ShipGenerator.create_ship(length, beam, rib_count)
##   # or with options:
##   var ship = ShipGenerator.create_ship(10.0, 2.5, 8, true, false)  # with debug curves


## Create a complete ship with all components
## Parameters:
##   length: Ship length in meters
##   beam: Ship beam (width) in meters
##   rib_count: Number of ribs (spant) used for mesh generation. Use create_ship_from_rom() for rom-based API (1 rom = 2 spant).
##   show_debug_curves: If true, adds debug curve visualization
##   curves_only: If true, only shows design curves (no mesh)
##   include_mast: If true, sail is visible (sail propulsion). Mast and rigging are always added.
##   include_oars: If true, add oars (and oar wakes); when true, sail is hidden but mast/rigging stay visible.
##   flag_color: Color for the flag at mast top (player color in game).
##   preview_only: If true, skip crew, stern wake; force include_oars=false (for UI preview).
##   enable_oar_wakes: If true, add small wake splash meshes at oar tips.
##   enable_hull_waterline_wake: If true, add animated foam band mesh at hull waterline.
##   enable_stern_wake: If true, add a simple stern wake mesh (visibility is up to gameplay/runtime).
##   stem_curl: Stem ornament shape, 0 = spike … 1 = full spiral; negative = by ship size (see StemOrnamentGenerator).
##   stem_ornament_seed: Non-negative = random, unique bow/stern ornaments from this seed (overrides stem_curl).
##   wood_seed: Seed for the generated planking texture; negative = random (every ship unique).
##   wood_type: ShipLook wood type, 0 = light varnished pine … 8 = black tar; negative = random.
static func create_ship(length: float, beam: float, rib_count: int,
						show_debug_curves: bool = false, curves_only: bool = false,
						_include_mast: bool = true, _include_oars: bool = true, _wood_id: int = 0,
						flag_color: Color = Color(0.8, 0.1, 0.1), preview_only: bool = false,
						enable_oar_wakes: bool = false,
						enable_hull_waterline_wake: bool = false,
						enable_stern_wake: bool = false,
						stem_curl: float = -1.0,
						stem_ornament_seed: int = -1,
						wood_seed: int = -1,
						wood_type: int = -1) -> Node3D:
	var ship = Node3D.new()
	ship.name = "Ship"
	# Read by buoyancy (ShipMotion) and the ocean shader's calm zone around the hull
	ship.set_meta("hull_extent", Vector2(length, beam))
	if stem_ornament_seed >= 0:
		ship.set_meta("stem_ornament_seed", stem_ornament_seed)
	if wood_seed < 0:
		wood_seed = randi() & 0x7fffffff
	if wood_type < 0:
		wood_type = ShipLook.random_wood_type()
	ship.set_meta("wood_seed", wood_seed)
	ship.set_meta("wood_type", wood_type)

	# Calculate strake count based on ship size
	var strake_count = ShipDesignParams.calculate_strake_count(rib_count)
	
	# Create design parameters
	var params = {
		"length": length,
		"beam": beam,
		"rib_count": rib_count,
		"depth": beam * 0.45,
		"strake_count": strake_count,
		"stem_curl": stem_curl,
		"stem_ornament_seed": stem_ornament_seed,
		"wood_seed": wood_seed,
		"wood_type": wood_type,
	}
	
	var design = ShipDesignParams.new(params)
	var cd = ShipCurveData.calculate(design)
	
	# Curves only mode - just show design curves
	if curves_only:
		var curves = ShipCurveVisualizer.create_design_curves(design, cd)
		ship.add_child(curves)
		return ship
	
	# Generate hull mesh
	var hull = Node3D.new()
	hull.name = "Hull"
	var unified_mesh = HullMeshGenerator.create_unified_hull(design, cd)
	hull.add_child(unified_mesh)
	ship.add_child(hull)
	
	# Add debug curves overlay if requested
	if show_debug_curves:
		var curves = ShipCurveVisualizer.create_design_curves(design, cd)
		ship.add_child(curves)
	
	var oar_mat := ShipWoodTextureGenerator.oar_material(wood_seed, wood_type)
	if rib_count >= 4:
		hull.add_child(ShipAccessoryGenerator.create_oarlocks(design, cd, unified_mesh.mesh.surface_get_material(1)))
	# Always generate oars (for rowing when sailing into the wind)
	if rib_count >= 4 and not preview_only:
		var oars = ShipAccessoryGenerator.create_oars(design, cd, oar_mat)
		oars.visible = false
		ship.add_child(oars)
	
	# Always generate mast, yard, and sail; start with sail hidden
	var mast = MastRiggingGenerator.create_mast(design, cd, flag_color)
	ship.add_child(mast)
	var sail_node = mast.find_child("Sail", true, false)
	if sail_node:
		sail_node.visible = false
	
	# Steering oar (styrror) at stern starboard (all ships)
	var steering_oar = ShipAccessoryGenerator.create_steering_oar(design, cd, oar_mat)
	ship.add_child(steering_oar)
	
	# Place crew (game-wide people system; figures added after ship is built)
	ShipCrewPlacer.place_crew_on_ship(ship, design, cd, oar_mat)
	ShipCrewPlacer.aim_oars_at_rowers(ship, ShipAccessoryGenerator.oar_length_for(design), oar_mat)
	
	# Wake/foam meshes removed – water shader handles all foam via:
	# - Shoreline foam (depth-based in fragment shader)
	# - Ship hull foam + short stern wake (ship_data[] uniform via WorldWaterWakeSync)
	# - Wave crest foam
	if not preview_only:
		if enable_oar_wakes and rib_count >= 4:
			var oar_wakes = ShipWakeGenerator.create_oar_wakes(design, cd)
			ship.add_child(oar_wakes)
		if enable_hull_waterline_wake:
			var waterline_wake = ShipWakeGenerator.create_hull_waterline_wake(design, cd)
			ship.add_child(waterline_wake)
		if enable_stern_wake:
			var stern_wake = ShipWakeGenerator.create_stern_wake(design, cd)
			ship.add_child(stern_wake)

	if not preview_only:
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
	
	return ship


## Create a ship from rib count only (auto-calculates dimensions)
static func create_ship_from_rib_count(rib_count: int, show_debug_curves: bool = false,
		include_mast: bool = true, include_oars: bool = true, wood_id: int = 0,
		flag_color: Color = Color(0.8, 0.1, 0.1), preview_only: bool = false,
		stem_ornament_seed: int = -1, wood_seed: int = -1, wood_type: int = -1) -> Node3D:
	var dims = ShipDesignParams.calculate_dimensions(rib_count)
	return create_ship(dims.length, dims.beam, rib_count, show_debug_curves, false, include_mast, include_oars, wood_id, flag_color, preview_only,
		false, false, false, -1.0, stem_ornament_seed, wood_seed, wood_type)


## Create a ship from number of rom (rooms). 1 rom = 2 spant = 1 lasterom. Minimum 1 rom.
## include_mast / include_oars: set one true for propulsion (e.g. random sail vs oars).
static func create_ship_from_rom(rom: int, show_debug_curves: bool = false,
		include_mast: bool = true, include_oars: bool = true, wood_id: int = 0,
		flag_color: Color = Color(0.8, 0.1, 0.1), preview_only: bool = false,
		stem_ornament_seed: int = -1, wood_seed: int = -1, wood_type: int = -1) -> Node3D:
	return create_ship_from_rib_count(rom * 2, show_debug_curves, include_mast, include_oars, wood_id, flag_color, preview_only,
		stem_ornament_seed, wood_seed, wood_type)


## Get ship dimensions from rib count (for UI/planning)
static func get_ship_dimensions(rib_count: int) -> Dictionary:
	return ShipDesignParams.calculate_dimensions(rib_count)


## Get ship dimensions from number of rom. 1 rom = 2 spant = 1 lasterom.
static func get_ship_dimensions_from_rom(rom: int) -> Dictionary:
	return ShipDesignParams.calculate_dimensions(rom * 2)


## Get canonical ship type name from length (game-wide classification).
## Used by generator, world UI, and test scenes. Store on ship as meta("ship_type").
## 1) Små åpne båter: Nordlandsbåt-størrelser. 2) Større: norrøne/vikingtids betegnelser.
static func get_ship_type_name(length_m: float) -> String:
	if length_m < 4.8:
		return "Sjun"
	elif length_m < 5.2:
		return "Kjeks"
	elif length_m < 6.0:
		return "Hundromsfæring"
	elif length_m < 6.5:
		return "Trerømming"
	elif length_m < 7.0:
		return "Halvfjerderømming"
	elif length_m < 7.6:
		return "Firoring"
	elif length_m < 8.5:
		return "Halvfemterømming"
	elif length_m < 10.4:
		return "Åttring"
	elif length_m < 13.0:
		return "Seksroring"
	elif length_m < 17.0:
		return "Fembøring"
	elif length_m < 20.0:
		return "Karv"
	elif length_m < 24.0:
		return "Byrding"
	elif length_m < 28.0:
		return "Knarr"
	elif length_m < 30.0:
		return "Snekke"
	elif length_m < 33.0:
		return "Skeid"
	else:
		return "Stórskip"


## Create design curves only (for design visualization)
static func create_design_curves(length: float, beam: float, rib_count: int) -> Node3D:
	return create_ship(length, beam, rib_count, false, true)


# ============================================
# LEGACY COMPATIBILITY
# These methods maintain backwards compatibility with BezierShipGenerator
# ============================================

## Legacy method - redirects to create_ship
static func create_ship_legacy(length: float, beam: float, rib_count: int, 
							   show_debug_curves: bool = false, curves_only: bool = true, 
							   _strakes_only: bool = false) -> Node3D:
	return create_ship(length, beam, rib_count, show_debug_curves, curves_only)


## Legacy method - calculate ship dimensions
static func calculate_ship_dimensions(rib_count: int) -> Dictionary:
	return ShipDesignParams.calculate_dimensions(rib_count)
