extends Control
## 2D Ship Preview - draws ship from above (deck view)
## Uses Bezier splines for authentic Viking ship hull curves
## Hull parameters from GameData/ships.json

# Ship parameters (from JSON hull config)
var rib_count: int = 5
var hull_fullness: float = 0.85      # Bezier exponent (0.7=slank, 1.0=fyldig)
var stem_height_ratio: float = 0.6   # Stavn høyde relativt til bredde
var stem_curve: float = 0.5          # Stavnkurve (0=rett, 1=mye bøy)
var beam_position: float = 0.0       # Hvor bredest punkt er (-0.1 til 0.15)
var strake_count: int = 8            # Antall bordganger

# Colors - Gokstad style warm golden oak
var ship_color: Color = Color(0.58, 0.45, 0.28)  # Golden oak hull
var ship_color_dark: Color = Color(0.48, 0.35, 0.20)  # Darker plank lines
var keel_color: Color = Color(0.30, 0.20, 0.10)  # Dark oak keel
var rib_color: Color = Color(0.42, 0.30, 0.18)   # Rib/thwart wood

# Calculated dimensions (in meters, scaled to pixels)
var ship_length: float = 8.0
var ship_beam: float = 1.6
var scale_factor: float = 1.0  # pixels per meter


func _ready() -> void:
	update_ship(rib_count)


func update_ship(ribs: int) -> void:
	rib_count = ribs
	_calculate_dimensions()
	queue_redraw()


## Update ship with full hull parameters from JSON
func update_ship_full(params: Dictionary) -> void:
	if params.has("rib_count"):
		rib_count = params.rib_count
	if params.has("hull_fullness"):
		hull_fullness = params.hull_fullness
	if params.has("stem_height_ratio"):
		stem_height_ratio = params.stem_height_ratio
	if params.has("stem_curve"):
		stem_curve = params.stem_curve
	if params.has("beam_position"):
		beam_position = params.beam_position
	if params.has("strake_count"):
		strake_count = params.strake_count
	if params.has("length_m"):
		ship_length = params.length_m
	if params.has("beam_m"):
		ship_beam = params.beam_m
	
	_calculate_dimensions()
	queue_redraw()


func _calculate_dimensions() -> void:
	# Calculate historically accurate dimensions based on rib count (spant)
	# Uses same formula as BezierShipGenerator.calculate_ship_dimensions()
	# Historical reference (average Viking ship):
	# - Oseberg (karv): 21.5m x 5.0m (22%)
	# - Gokstad (karv): 23.8m x 5.2m (22%)
	# - Skuldelev 2 (langskip): 29.4m x 3.8m (13%)
	# Generator uses ~18% (average)
	
	if rib_count <= 5:
		# Småbåter (færing, pram)
		ship_length = 2.5 + rib_count * 1.1
		ship_beam = ship_length * 0.25
	else:
		# Medium to large ships
		ship_length = 2.0 + rib_count * 1.4
		ship_beam = ship_length * 0.18
	
	# Clamp values
	ship_length = clampf(ship_length, 3.0, 50.0)
	ship_beam = clampf(ship_beam, 1.0, 5.5)
	
	# Dynamic scaling: ship size fills proportional amount of UI
	# Max ship (30 spant, ~44m) fills 95% of UI width
	# Min ship (2 spant, ~5m) fills ~10% of UI width
	
	var available_width = size.x - 40  # small margins
	var max_ship_length = 45.0  # Approximate max length for 30 spant
	
	# Scale factor for max ship to fill 95% of width
	var max_scale = (available_width * 0.95) / max_ship_length
	
	# Scale each ship proportionally to its actual size
	# This means small ships appear small, large ships appear large
	scale_factor = max_scale


func _draw() -> void:
	var center = size / 2
	
	# Ship dimensions in pixels
	var length_px = ship_length * scale_factor
	var beam_px = ship_beam * scale_factor
	
	# Generate hull points using Bezier splines
	var hull_points = _generate_bezier_hull(center, length_px, beam_px)
	
	# Draw ship hull (polygon from above)
	draw_colored_polygon(hull_points, ship_color)
	
	# Draw planking lines for detail
	_draw_planking(center, length_px, beam_px)
	
	# Draw hull outline
	draw_polyline(hull_points, keel_color, 2.5, true)
	
	# Draw keel (center line)
	var keel_start = center + Vector2(-length_px * 0.48, 0)
	var keel_end = center + Vector2(length_px * 0.48, 0)
	draw_line(keel_start, keel_end, keel_color, 3.0, true)
	
	# Draw oars (1 pair per rib - 1)
	_draw_oars(center, length_px, beam_px)
	
	# Draw steering oar (styreåre) on starboard side (3+ oar pairs = 4+ ribs)
	var oar_pairs = max(1, rib_count - 1)
	if oar_pairs >= 3:
		_draw_steering_oar(center, length_px, beam_px)
	
	# Draw ribs (thwarts/crossbeams)
	_draw_ribs(center, length_px, beam_px)
	
	# Draw mast step (mastefot) for 4+ oar pairs (5+ ribs)
	if oar_pairs >= 4:
		_draw_mast_step(center, length_px, beam_px)
	
	# Draw mast for 5+ ribs
	if rib_count >= 5:
		_draw_mast(center, length_px, beam_px)
	
	# Draw stems at bow and stern
	_draw_stems(center, length_px, beam_px)


func _generate_bezier_hull(center: Vector2, length: float, beam: float) -> PackedVector2Array:
	var points = PackedVector2Array()
	var segments = 48  # Smooth curve
	
	# Viking ship is symmetrical fore and aft (like Gokstad Færing)
	# Define control points for cubic Bezier curve (one side)
	# The curve goes from bow (t=0) to stern (t=1)
	
	var half_length = length * 0.5
	var half_beam = beam * 0.5
	
	# Bezier control points for starboard side (top half when viewed from above)
	# P0: Bow tip (pointed)
	# P1: Bow control (determines how sharp the bow curves)
	# P2: Midship control (determines max beam position)
	# P3: Stern control (determines how sharp the stern curves)
	# P4: Stern tip (pointed)
	
	# For symmetric Viking ship, we use a single cubic Bezier for each quarter
	# Bow to midship, then midship to stern
	
	# Generate starboard side (from bow to stern)
	for i in range(segments + 1):
		var t = float(i) / float(segments)
		var point = _bezier_hull_point(t, center, half_length, half_beam, -1)
		points.append(point)
	
	# Generate port side (from stern to bow) - mirror
	for i in range(segments, -1, -1):
		var t = float(i) / float(segments)
		var point = _bezier_hull_point(t, center, half_length, half_beam, 1)
		points.append(point)
	
	return points


func _bezier_hull_point(t: float, center: Vector2, half_length: float, half_beam: float, side: float) -> Vector2:
	# t goes from 0 (bow) to 1 (stern)
	# side: -1 for starboard (top), +1 for port (bottom)
	
	# Shift t based on beam_position (-0.1 to 0.15)
	# beam_position > 0 moves widest point towards stern
	var t_shifted = t - beam_position
	
	# X position: linear from bow to stern
	var x = center.x + half_length * (1.0 - 2.0 * t)
	
	# Y position: Bezier curve for hull shape
	# Viking ships are more elongated - use higher exponent for slimmer profile
	# Longer ships (more ribs) get even slimmer relative to length
	var base_width = sin(clamp(t_shifted, 0.0, 1.0) * PI)
	
	# Exponent increases with ship size for more elongated shape
	# Small ships: exponent ~1.0 (rounder)
	# Large ships: exponent ~1.4 (more elongated/slim)
	var size_factor = clamp(float(rib_count - 2) / 28.0, 0.0, 1.0)  # 0 for 2 ribs, 1 for 30 ribs
	var exponent = 1.0 + size_factor * 0.5  # 1.0 to 1.5
	
	var width_factor = pow(base_width, exponent)
	
	var y = center.y + side * half_beam * width_factor
	
	return Vector2(x, y)


func _draw_planking(center: Vector2, length: float, beam: float) -> void:
	# Draw strake (bordgang) lines along the hull
	# strake_count from hull parameters
	var half_length = length * 0.5
	var half_beam = beam * 0.5
	var num_planks = max(2, strake_count - 1)  # One less line than strakes
	
	for p in range(1, num_planks):
		var plank_ratio = float(p) / float(num_planks)
		var plank_points = PackedVector2Array()
		
		# Draw strake line on starboard side
		for i in range(0, 25):
			var t = float(i) / 24.0
			var base_point = _bezier_hull_point(t, center, half_length, half_beam, -1)
			var center_point = Vector2(base_point.x, center.y)
			var plank_point = center_point.lerp(base_point, plank_ratio * 0.92)
			plank_points.append(plank_point)
		
		# Strake line thickness
		var line_width = 0.8 if strake_count > 10 else 1.0
		draw_polyline(plank_points, ship_color_dark, line_width, true)
		
		# Mirror for port side
		var port_points = PackedVector2Array()
		for point in plank_points:
			port_points.append(Vector2(point.x, center.y + (center.y - point.y)))
		draw_polyline(port_points, ship_color_dark, line_width, true)


func _draw_oars(center: Vector2, length: float, beam: float) -> void:
	# Draw oars - 1 pair per (rib - 1), oars sit between ribs
	var half_length = length * 0.5
	var half_beam = beam * 0.5
	
	# Oar color - lighter wood
	var oar_color = Color(0.6, 0.48, 0.32)
	
	# Number of oar pairs = ribs - 1
	var oar_pairs = max(1, rib_count - 1)
	
	# Oar length extends past hull
	var oar_length = beam * 0.8
	var oar_thickness = 1.5 + rib_count * 0.1
	
	for i in range(oar_pairs):
		# Position oars evenly (25% to 75% of length, compressed towards center)
		var t = 0.25 + (float(i) / float(max(1, oar_pairs - 1))) * 0.5 if oar_pairs > 1 else 0.5
		
		# Hull width at this position
		var width_factor = pow(sin(t * PI), 0.85)
		var hull_edge = half_beam * width_factor
		
		var x = center.x + half_length * (1.0 - 2.0 * t)
		
		# Oars angle backward slightly
		var angle_offset = oar_length * 0.15
		
		# Starboard oar (top)
		var starboard_start = Vector2(x, center.y - hull_edge)
		var starboard_end = Vector2(x - angle_offset, center.y - hull_edge - oar_length)
		draw_line(starboard_start, starboard_end, oar_color, oar_thickness, true)
		
		# Oar blade (wider at end)
		var blade_size = 3.0 + rib_count * 0.15
		draw_circle(starboard_end, blade_size, oar_color)
		
		# Port oar (bottom)
		var port_start = Vector2(x, center.y + hull_edge)
		var port_end = Vector2(x - angle_offset, center.y + hull_edge + oar_length)
		draw_line(port_start, port_end, oar_color, oar_thickness, true)
		draw_circle(port_end, blade_size, oar_color)


func _draw_ribs(center: Vector2, length: float, beam: float) -> void:
	# Ribs (thwarts) are evenly spaced
	var half_length = length * 0.5
	var half_beam = beam * 0.5
	
	for i in range(rib_count):
		# Position ribs evenly, avoiding the very tips
		var t = 0.1 + (float(i) / float(rib_count - 1)) * 0.8 if rib_count > 1 else 0.5
		
		# Get hull width at this position
		var width_factor = pow(sin(t * PI), 0.85)
		var rib_half_width = half_beam * width_factor * 0.92  # Slightly inside hull
		
		var x = center.x + half_length * (1.0 - 2.0 * t)
		var top = Vector2(x, center.y - rib_half_width)
		var bottom = Vector2(x, center.y + rib_half_width)
		
		# Rib thickness scales with ship size
		var rib_thickness = 2.0 + rib_count * 0.15
		draw_line(top, bottom, rib_color, rib_thickness, true)
		
		# Draw small oar pins/thole pins at the ends
		var pin_radius = 2.0 + rib_count * 0.08
		draw_circle(top, pin_radius, keel_color)
		draw_circle(bottom, pin_radius, keel_color)


func _draw_stems(center: Vector2, length: float, beam: float) -> void:
	# Bow and stern stems (the curved posts at each end)
	# Uses stem_height_ratio and stem_curve from hull parameters
	var half_length = length * 0.5
	var half_beam = beam * 0.5
	
	# Stem size based on hull parameters
	# stem_height_ratio: 0.3-1.5, relative to beam
	var stem_base = half_beam * stem_height_ratio * 0.5
	var stem_length = stem_base * (1.0 + stem_curve)
	
	# Bow stem (forstavn)
	var bow_x = center.x + half_length * 0.98
	
	# Draw stem as curved triangular shape
	var bow_points = PackedVector2Array()
	bow_points.append(Vector2(bow_x, center.y))
	
	# Stem curve based on stem_curve parameter (0=straight, 1=curved)
	var curve_offset = stem_base * stem_curve * 0.4
	bow_points.append(Vector2(bow_x + stem_length * 0.5, center.y - stem_base * 0.25 - curve_offset))
	bow_points.append(Vector2(bow_x + stem_length, center.y))
	bow_points.append(Vector2(bow_x + stem_length * 0.5, center.y + stem_base * 0.25 + curve_offset))
	
	draw_colored_polygon(bow_points, keel_color)
	
	# Stern stem (akterstavn) - symmetric for Viking ships
	var stern_x = center.x - half_length * 0.98
	var stern_points = PackedVector2Array()
	stern_points.append(Vector2(stern_x, center.y))
	stern_points.append(Vector2(stern_x - stem_length * 0.5, center.y - stem_base * 0.25 - curve_offset))
	stern_points.append(Vector2(stern_x - stem_length, center.y))
	stern_points.append(Vector2(stern_x - stem_length * 0.5, center.y + stem_base * 0.25 + curve_offset))
	
	draw_colored_polygon(stern_points, keel_color)


func _draw_steering_oar(center: Vector2, length: float, beam: float) -> void:
	# Styreåre (steering oar) on starboard side, near stern
	var half_length = length * 0.5
	var half_beam = beam * 0.5
	
	# Steering oar color - same as oars
	var oar_color = Color(0.6, 0.48, 0.32)
	
	# Position: near stern, starboard side (top in 2D view)
	var stern_t = 0.85  # 85% towards stern
	var width_factor = pow(sin(stern_t * PI), 0.85)
	var hull_edge = half_beam * width_factor
	
	var x = center.x + half_length * (1.0 - 2.0 * stern_t)
	
	# Steering oar is longer and thicker than regular oars
	var rudder_length = beam * 1.2
	var rudder_thickness = 3.0 + rib_count * 0.15
	
	# Start at hull edge, extend outward at angle
	var start = Vector2(x, center.y - hull_edge)
	var end = Vector2(x - rudder_length * 0.3, center.y - hull_edge - rudder_length)
	
	draw_line(start, end, oar_color, rudder_thickness, true)
	
	# Draw rudder blade (wider oval at end)
	var blade_width = 5.0 + rib_count * 0.2
	draw_circle(end, blade_width, oar_color)


func _draw_mast_step(center: Vector2, length: float, _beam: float) -> void:
	# Mastefot (mast step) - rectangular block in center of ship
	var half_length = length * 0.5
	
	# Mast step color - darker wood
	var mast_color = Color(0.35, 0.25, 0.15)
	
	# Position: 25% from bow (t=0.25, so x = half_length * (1 - 2*0.25) = half_length * 0.5)
	var mast_x = center.x + half_length * 0.5
	
	# Size scales with ship
	var step_width = 8.0 + rib_count * 0.4
	var step_height = 4.0 + rib_count * 0.2
	
	# Draw mast step as rectangle
	var step_rect = Rect2(
		mast_x - step_width * 0.5,
		center.y - step_height * 0.5,
		step_width,
		step_height
	)
	draw_rect(step_rect, mast_color)
	
	# Draw mast hole in center
	var hole_radius = 2.0 + rib_count * 0.1
	draw_circle(Vector2(mast_x, center.y), hole_radius, keel_color)


func _draw_mast(center: Vector2, length: float, beam: float) -> void:
	# Draw mast as a circle (top-down view)
	var half_length = length * 0.5
	
	# Mast position: 25% from bow
	var mast_x = center.x + half_length * 0.5
	
	# Mast color
	var mast_color = Color(0.45, 0.32, 0.18)
	
	# Mast radius scales with ship
	var mast_radius = 3.0 + rib_count * 0.15
	
	# Draw mast circle
	draw_circle(Vector2(mast_x, center.y), mast_radius, mast_color)
	
	# Draw yard (crossbeam) as a line
	var yard_length = beam * 0.5
	var yard_start = Vector2(mast_x, center.y - yard_length)
	var yard_end = Vector2(mast_x, center.y + yard_length)
	var yard_thickness = 2.0 + rib_count * 0.08
	draw_line(yard_start, yard_end, mast_color, yard_thickness, true)
