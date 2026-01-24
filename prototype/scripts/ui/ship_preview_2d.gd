extends Control
## 2D Ship Preview - draws ship from above (deck view)

# Ship parameters
var rib_count: int = 5
var ship_color: Color = Color(0.55, 0.35, 0.2)  # Wood brown
var keel_color: Color = Color(0.3, 0.2, 0.1)    # Dark wood
var rib_color: Color = Color(0.4, 0.25, 0.15)   # Rib wood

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
	# This ensures largest ship fills the width, smaller ships are proportionally smaller
	var max_length = 3.0 + (30 * 1.1)  # ~36m for 30 ribs
	var max_beam = 1.0 + (30 * 0.13)   # ~4.9m for 30 ribs
	
	var available_width = size.x - 60  # margins
	var available_height = size.y - 40
	
	# Scale factor is fixed based on max ship
	var scale_x = available_width / max_length
	var scale_y = available_height / max_beam
	scale_factor = min(scale_x, scale_y)


func _draw() -> void:
	var center = size / 2
	
	# Ship dimensions in pixels
	var length_px = ship_length * scale_factor
	var beam_px = ship_beam * scale_factor
	
	# Draw ship hull (polygon from above)
	var hull_points = _generate_hull_points(center, length_px, beam_px)
	draw_colored_polygon(hull_points, ship_color)
	
	# Draw hull outline
	var outline_points = hull_points.duplicate()
	outline_points.append(hull_points[0])  # Close the shape
	draw_polyline(outline_points, keel_color, 2.0, true)
	
	# Draw keel (center line)
	var keel_start = center + Vector2(-length_px * 0.45, 0)
	var keel_end = center + Vector2(length_px * 0.45, 0)
	draw_line(keel_start, keel_end, keel_color, 3.0, true)
	
	# Draw ribs (transverse lines)
	_draw_ribs(center, length_px, beam_px)
	
	# Draw stem and stern posts (thicker at ends)
	_draw_stems(center, length_px, beam_px)


func _generate_hull_points(center: Vector2, length: float, beam: float) -> PackedVector2Array:
	var points = PackedVector2Array()
	var segments = 32
	
	# Bow (front) - pointed
	var bow_x = center.x + length * 0.5
	points.append(Vector2(bow_x, center.y))
	
	# Starboard side (right when facing bow)
	for i in range(1, segments / 2):
		var t = float(i) / float(segments / 2)
		var x = center.x + length * (0.5 - t)
		# Hull curve - widest at about 40% from bow
		var width_factor = _hull_curve(t)
		var y = center.y - beam * 0.5 * width_factor
		points.append(Vector2(x, y))
	
	# Stern (back) - slightly rounded
	var stern_x = center.x - length * 0.5
	points.append(Vector2(stern_x, center.y - beam * 0.15))
	points.append(Vector2(stern_x - length * 0.02, center.y))
	points.append(Vector2(stern_x, center.y + beam * 0.15))
	
	# Port side (left when facing bow)
	for i in range(segments / 2 - 1, 0, -1):
		var t = float(i) / float(segments / 2)
		var x = center.x + length * (0.5 - t)
		var width_factor = _hull_curve(t)
		var y = center.y + beam * 0.5 * width_factor
		points.append(Vector2(x, y))
	
	return points


func _hull_curve(t: float) -> float:
	# t = 0 at bow, t = 1 at stern
	# Returns width factor (0 to 1)
	# Widest at about 40% from bow (t = 0.4)
	if t < 0.1:
		# Bow taper
		return t / 0.1 * 0.3
	elif t < 0.4:
		# Widening towards midship
		return 0.3 + (t - 0.1) / 0.3 * 0.7
	elif t < 0.85:
		# Maintain width through midship
		return 1.0
	else:
		# Stern taper
		return 1.0 - (t - 0.85) / 0.15 * 0.6


func _draw_ribs(center: Vector2, length: float, beam: float) -> void:
	# Ribs are evenly spaced along the keel
	var start_x = center.x - length * 0.4
	var end_x = center.x + length * 0.35
	var rib_spacing = (end_x - start_x) / float(rib_count + 1)
	
	for i in range(1, rib_count + 1):
		var x = start_x + i * rib_spacing
		var t = (center.x + length * 0.5 - x) / length  # Position along hull
		var width_factor = _hull_curve(t)
		var half_width = beam * 0.5 * width_factor * 0.9  # Slightly inside hull
		
		var top = Vector2(x, center.y - half_width)
		var bottom = Vector2(x, center.y + half_width)
		
		# Rib thickness based on ship size
		var rib_thickness = 1.5 + rib_count * 0.1
		draw_line(top, bottom, rib_color, rib_thickness, true)


func _draw_stems(center: Vector2, length: float, beam: float) -> void:
	# Bow stem (forstavn)
	var bow_x = center.x + length * 0.48
	var stem_height = 4.0 + rib_count * 0.3
	draw_line(
		Vector2(bow_x, center.y - stem_height),
		Vector2(bow_x, center.y + stem_height),
		keel_color, stem_height * 0.4, true
	)
	
	# Stern post (akterstavn)
	var stern_x = center.x - length * 0.48
	var stern_height = 3.0 + rib_count * 0.2
	draw_line(
		Vector2(stern_x, center.y - stern_height),
		Vector2(stern_x, center.y + stern_height),
		keel_color, stern_height * 0.3, true
	)
