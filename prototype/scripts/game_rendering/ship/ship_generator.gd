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
static func create_ship(length: float, beam: float, rib_count: int,
						show_debug_curves: bool = false, curves_only: bool = false,
						include_mast: bool = true, include_oars: bool = true) -> Node3D:
	var ship = Node3D.new()
	ship.name = "Ship"
	
	# Calculate strake count based on ship size
	var strake_count = ShipDesignParams.calculate_strake_count(rib_count)
	
	# Create design parameters
	var params = {
		"length": length,
		"beam": beam,
		"rib_count": rib_count,
		"depth": beam * 0.45,
		"strake_count": strake_count,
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
	
	# Add oars for larger ships (when propulsion is oars)
	if rib_count >= 4 and include_oars:
		var oars = ShipAccessoryGenerator.create_oars(design, cd)
		ship.add_child(oars)
		
		# var shields = ShipAccessoryGenerator.create_shields(design, cd)
		# ship.add_child(shields)
	
	# Mast and rigging always; sail visible only when propulsion is sail (hidden when oars)
	var mast = MastRiggingGenerator.create_mast(design, cd)
	ship.add_child(mast)
	if include_oars:
		var sail_node = mast.find_child("Sail", true, false)
		if sail_node:
			sail_node.visible = false
	
	# Steering oar (styrror) at stern starboard (all ships)
	var steering_oar = ShipAccessoryGenerator.create_steering_oar(design, cd)
	ship.add_child(steering_oar)
	
	# Oar wake splashes only when ship has oars
	if include_oars:
		var oar_wakes = ShipMeshGenerator.create_oar_wakes_for_ship_with_curves(design, cd)
		ship.add_child(oar_wakes)
	
	# Hull waterline wake (foam band around hull at waterline; visible when idle and when moving)
	var hull_wake = ShipMeshGenerator.create_hull_waterline_wake(design, cd)
	ship.add_child(hull_wake)
	
	# Stern wake (kjølvann): shown only while ship is moving; hidden when stationary
	var stern_wake = ShipMeshGenerator.create_stern_wake(design, cd)
	ship.add_child(stern_wake)
	
	# Place crew (game-wide people system; figures added after ship is built)
	ShipCrewPlacer.place_crew_on_ship(ship, design, cd)
	
	return ship


## Create a ship from rib count only (auto-calculates dimensions)
static func create_ship_from_rib_count(rib_count: int, show_debug_curves: bool = false,
		include_mast: bool = true, include_oars: bool = true) -> Node3D:
	var dims = ShipDesignParams.calculate_dimensions(rib_count)
	return create_ship(dims.length, dims.beam, rib_count, show_debug_curves, false, include_mast, include_oars)


## Create a ship from number of rom (rooms). 1 rom = 2 spant = 1 lasterom. Minimum 1 rom.
## include_mast / include_oars: set one true for propulsion (e.g. random sail vs oars).
static func create_ship_from_rom(rom: int, show_debug_curves: bool = false,
		include_mast: bool = true, include_oars: bool = true) -> Node3D:
	return create_ship_from_rib_count(rom * 2, show_debug_curves, include_mast, include_oars)


## Get ship dimensions from rib count (for UI/planning)
static func get_ship_dimensions(rib_count: int) -> Dictionary:
	return ShipDesignParams.calculate_dimensions(rib_count)


## Get ship dimensions from number of rom. 1 rom = 2 spant = 1 lasterom.
static func get_ship_dimensions_from_rom(rom: int) -> Dictionary:
	return ShipDesignParams.calculate_dimensions(rom * 2)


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
