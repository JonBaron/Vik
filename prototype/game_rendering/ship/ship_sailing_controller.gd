class_name ShipSailingController
extends RefCounted
## Controls yard/sail angle and oar/sail visibility based on ship heading relative to wind.
## Wind is always from west (negative world X). Ship bow is +X in local space.
##
## Usage from world.gd:
##   ShipSailingController.update_sailing_state(ship, ship.rotation.y)
##   ShipSailingController.set_idle(ship)  # when ship is at goal / not moving

## Wind blows FROM west → ship heading 0 (bow +X = east) is directly into the wind.
## Ship sailing west (rotation.y = PI) is running downwind (platt lens).
const WIND_FROM_ANGLE := 0.0

## Thresholds (absolute angle from downwind in radians)
const BEAM_REACH_ANGLE := deg_to_rad(70.0)
const NO_SAIL_ANGLE := deg_to_rad(120.0)

## Yard rotation limits
const MAX_YARD_ROTATION := deg_to_rad(60.0)


## Update yard/sail/oar state for a ship in motion.
## heading_y: the ship's current rotation.y (world space).
static func update_sailing_state(ship: Node3D, heading_y: float) -> void:
	var yard_and_sail: Node3D = _get_yard_and_sail(ship)
	var sail_node: Node3D = _get_sail(ship)
	var oars_node: Node3D = ship.get_node_or_null("Oars")
	if not yard_and_sail:
		return

	# angle_from_downwind: 0 = pure downwind (platt lens), PI = dead upwind
	# Downwind heading: ship bow points east (heading_y = 0) but wind comes FROM west,
	# so sailing WITH the wind = heading_y near PI (bow west).
	# We measure how far the heading is from the ideal downwind heading (PI).
	var angle_from_downwind := absf(wrapf(heading_y - PI, -PI, PI))

	var use_sail := angle_from_downwind < NO_SAIL_ANGLE

	if sail_node:
		sail_node.visible = use_sail
	if oars_node:
		oars_node.visible = not use_sail

	if use_sail:
		# Map angle_from_downwind [0, NO_SAIL_ANGLE) → yard rotation [0, MAX_YARD_ROTATION]
		var t := clampf(angle_from_downwind / NO_SAIL_ANGLE, 0.0, 1.0)
		var yard_rotation := t * MAX_YARD_ROTATION

		# Determine which side the wind hits: rotate yard to leeward
		var wind_side := signf(wrapf(heading_y - PI, -PI, PI))
		yard_and_sail.rotation.y = yard_rotation * wind_side

		# Scale sail bulge: full at downwind, reduced at beam reach
		if sail_node:
			var bulge_factor := lerpf(1.0, 0.35, t)
			sail_node.scale.x = bulge_factor
	else:
		yard_and_sail.rotation.y = 0.0
		if sail_node:
			sail_node.scale.x = 1.0


## Set ship to idle state: sail down, oars hidden, yard straight.
static func set_idle(ship: Node3D) -> void:
	var yard_and_sail: Node3D = _get_yard_and_sail(ship)
	var sail_node: Node3D = _get_sail(ship)
	var oars_node: Node3D = ship.get_node_or_null("Oars")

	if yard_and_sail:
		yard_and_sail.rotation.y = 0.0
	if sail_node:
		sail_node.visible = false
		sail_node.scale.x = 1.0
	if oars_node:
		oars_node.visible = false


static func _get_yard_and_sail(ship: Node3D) -> Node3D:
	return ship.find_child("YardAndSail", true, false) as Node3D


static func _get_sail(ship: Node3D) -> Node3D:
	return ship.find_child("Sail", true, false) as Node3D
