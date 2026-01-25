extends Control
## 2D Ship Preview - draws ship from above (deck view)
## Uses Bezier splines for authentic Viking ship hull curves

# Ship parameters
var rib_count: int = 5
var ship_color: Color = Color(0.55, 0.40, 0.25)  # Wood brown
var ship_color_dark: Color = Color(0.45, 0.30, 0.18)  # Darker planks
var keel_color: Color = Color(0.25, 0.15, 0.08)  # Dark wood
var rib_color: Color = Color(0.35, 0.22, 0.12)   # Rib wood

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


func _calculate_dimensions() -> void:
	# Base dimensions + scaling per rib
	# Min ship: 2 ribs = ~5.2m length, 1.26m beam (pram)
	# Max ship: 30 ribs = ~36m length, 4.9m beam (langskip)
	ship_length = 3.0 + (rib_count * 1.1)
	ship_beam = 1.0 + (rib_count * 0.13)
	
	# Calculate scale based on MAX ship size (30 ribs)
	var max_length = 3.0 + (30 * 1.1)  # ~36m for 30 ribs
	
	var available_width = size.x - 60  # margins
	var available_height = size.y - 40
	
	# Scale factor is fixed based on max ship
	var scale_x = available_width / max_length
	var scale_y = available_height / (1.0 + 30 * 0.13)
	scale_factor = min(scale_x, scale_y)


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
	
	# Draw ribs (thwarts/crossbeams)
	_draw_ribs(center, length_px, beam_px)
	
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
	
	# X position: linear from bow to stern
	var x = center.x + half_length * (1.0 - 2.0 * t)
	
	# Y position: Bezier curve for hull shape
	# Viking ships have a smooth, symmetric curve
	# Widest point is roughly at midship (t = 0.5)
	
	# Use a smooth curve that's pointed at both ends
	# sin-based curve gives nice rounded shape
	var width_factor = sin(t * PI)
	
	# Add slight asymmetry - bow slightly sharper than stern (optional)
	# For Gokstad Færing style, keep symmetric
	
	# Refine the curve for more authentic shape
	# The hull should curve smoothly, widest at center
	width_factor = pow(width_factor, 0.85)  # Slightly fuller curve
	
	var y = center.y + side * half_beam * width_factor
	
	return Vector2(x, y)


func _draw_planking(center: Vector2, length: float, beam: float) -> void:
	# Draw subtle plank lines along the hull
	var half_length = length * 0.5
	var half_beam = beam * 0.5
	var num_planks = 3 + int(rib_count / 5)  # More planks on larger ships
	
	for p in range(1, num_planks):
		var plank_ratio = float(p) / float(num_planks)
		var plank_points = PackedVector2Array()
		
		# Draw plank line on starboard side
		for i in range(0, 25):
			var t = float(i) / 24.0
			var base_point = _bezier_hull_point(t, center, half_length, half_beam, -1)
			var center_point = Vector2(base_point.x, center.y)
			var plank_point = center_point.lerp(base_point, plank_ratio * 0.9)
			plank_points.append(plank_point)
		
		draw_polyline(plank_points, ship_color_dark, 1.0, true)
		
		# Mirror for port side
		var port_points = PackedVector2Array()
		for point in plank_points:
			port_points.append(Vector2(point.x, center.y + (center.y - point.y)))
		draw_polyline(port_points, ship_color_dark, 1.0, true)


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
		
		# Draw small oar pins/holes at the ends of ribs (for larger ships)
		if rib_count >= 4:
			var pin_radius = 2.0 + rib_count * 0.1
			draw_circle(top, pin_radius, keel_color)
			draw_circle(bottom, pin_radius, keel_color)


func _draw_stems(center: Vector2, length: float, beam: float) -> void:
	# Bow and stern stems (the curved posts at each end)
	var half_length = length * 0.5
	
	# Bow stem
	var bow_x = center.x + half_length * 0.98
	var stem_size = 3.0 + rib_count * 0.4
	
	# Draw stem as a small triangle/point
	var bow_points = PackedVector2Array([
		Vector2(bow_x, center.y),
		Vector2(bow_x + stem_size, center.y - stem_size * 0.3),
		Vector2(bow_x + stem_size * 1.5, center.y),
		Vector2(bow_x + stem_size, center.y + stem_size * 0.3)
	])
	draw_colored_polygon(bow_points, keel_color)
	
	# Stern stem (mirror of bow for symmetric Viking ship)
	var stern_x = center.x - half_length * 0.98
	var stern_points = PackedVector2Array([
		Vector2(stern_x, center.y),
		Vector2(stern_x - stem_size, center.y - stem_size * 0.3),
		Vector2(stern_x - stem_size * 1.5, center.y),
		Vector2(stern_x - stem_size, center.y + stem_size * 0.3)
	])
	draw_colored_polygon(stern_points, keel_color)
