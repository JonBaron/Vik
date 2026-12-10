class_name ShipSailingController
extends RefCounted
## Controls yard/sail angle and oar/sail visibility based on ship heading relative to wind.
## Wind is fixed: it comes from world +X (east) and blows toward -X. Ship bow is +X in local space.
##
## Usage from ShipWorldMovement / world ship flow:
##   ShipSailingController.update_sailing_state(ship, ship.rotation.y)
##   ShipSailingController.set_idle(ship)  # when ship is at goal / not moving

## Heading (rotation.y) that points the bow into the wind: heading 0 (bow +X) is dead upwind,
## heading PI (bow -X) is running downwind (platt lens).
const WIND_FROM_ANGLE := 0.0

## Thresholds (absolute angle from downwind in radians)
const BEAM_REACH_ANGLE := deg_to_rad(70.0)
const NO_SAIL_ANGLE := deg_to_rad(120.0)

## Yard rotation limits
const MAX_YARD_ROTATION := deg_to_rad(60.0)


## Horizontal world direction the wind blows toward (what pennants and smoke stream along).
static func downwind_direction() -> Vector3:
	var h := WIND_FROM_ANGLE + PI
	return Vector3(cos(h), 0.0, -sin(h))


## Update yard/sail/oar state for a ship in motion.
## heading_y: the ship's current rotation.y (world space).
static func update_sailing_state(ship: Node3D, heading_y: float) -> void:
	var yard_and_sail: Node3D = _get_yard_and_sail(ship)
	var sail_node: Node3D = _get_sail(ship)
	var oars_node: Node3D = ship.get_node_or_null("Oars")
	if not yard_and_sail:
		return

	# angle_from_downwind: 0 = pure downwind (platt lens), PI = dead upwind
	var angle_from_downwind := absf(wrapf(heading_y - PI, -PI, PI))

	var use_sail := angle_from_downwind < NO_SAIL_ANGLE

	if sail_node:
		sail_node.visible = use_sail
	if oars_node:
		oars_node.visible = not use_sail
	ShipCrewPlacer.set_rowing(ship, oars_node != null and not use_sail)

	if use_sail:
		var t := clampf(angle_from_downwind / NO_SAIL_ANGLE, 0.0, 1.0)
		var yard_rotation := t * MAX_YARD_ROTATION
		var wind_side := signf(wrapf(heading_y - PI, -PI, PI))
		yard_and_sail.rotation.y = yard_rotation * wind_side

		if sail_node:
			var bulge_factor := lerpf(1.0, 0.35, t)
			sail_node.scale.x = bulge_factor
			if sail_node is MeshInstance3D and DisplayServer.get_name() != "headless":
				(sail_node as MeshInstance3D).set_instance_shader_parameter("wind_load", 1.0 - t)
	else:
		yard_and_sail.rotation.y = 0.0
		if sail_node:
			sail_node.scale.x = 1.0
			if sail_node is MeshInstance3D and DisplayServer.get_name() != "headless":
				(sail_node as MeshInstance3D).set_instance_shader_parameter("wind_load", 0.0)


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
	ShipCrewPlacer.set_rowing(ship, false)


static func _get_yard_and_sail(ship: Node3D) -> Node3D:
	return ship.find_child("YardAndSail", true, false) as Node3D


static func _get_sail(ship: Node3D) -> Node3D:
	return ship.find_child("Sail", true, false) as Node3D
