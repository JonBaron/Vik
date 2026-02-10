class_name ShipCrewPlacer
extends RefCounted
## Places crew figures on an already-generated ship. Uses ship design/curve data
## for positions; figures are created by FigureGenerator (game-wide people system).


## Place crew on ship: creates a "Crew" node and adds figures at computed positions.
static func place_crew_on_ship(ship: Node3D, design: ShipDesignParams, cd: ShipCurveData) -> void:
	var crew = Node3D.new()
	crew.name = "Crew"

	var figure_height = 1.72
	var figure_width = 0.4

	var keel_y = cd.keel_center.y
	var gunwale_y = cd.gunwale_y_center
	var deck_height_ratio = 0.60
	var deck_y = keel_y + (gunwale_y - keel_y) * deck_height_ratio

	var dims = ShipDesignParams.calculate_dimensions(design.rib_count)
	var oar_pairs: int = dims["oar_pairs"]
	var deck_crew: int = dims["deck_crew"]

	var stern_x = cd.stern_top.x
	var bow_x = cd.bow_top.x
	var ship_length = bow_x - stern_x
	var rower_center_x = (stern_x + bow_x) * 0.5
	# Compress crew placement 10% more toward mast (span = 90% of previous 90%)
	var compress = 0.9 * 0.9  # 0.81
	var rower_span = ship_length * 0.8 * compress
	var rower_start_x = rower_center_x - rower_span * 0.5
	var rower_end_x = rower_center_x + rower_span * 0.5
	# Styrmann and jarl 10% toward mast from previous positions
	var styrmann_x = lerp(stern_x + ship_length * 0.09, rower_center_x, 0.1)
	var jarl_x = lerp(bow_x - ship_length * 0.09, rower_center_x, 0.1)
	# Raise stern/bow figures 15% up toward gunwale (stand more visible at ends)
	var raise_y = (gunwale_y - deck_y) * 0.15
	var deck_y_raised = deck_y + raise_y

	# Styrmann (captain) at stern
	var styrmann = FigureGenerator.create_figure(figure_height, figure_width, _pick_random_outfit_color())
	styrmann.name = "Styrmann"
	styrmann.position = Vector3(styrmann_x, deck_y_raised, 0)
	styrmann.rotation.y = deg_to_rad(90.0)
	crew.add_child(styrmann)

	# Jarl (chieftain) at bow
	var jarl = FigureGenerator.create_figure(figure_height * 1.05, figure_width * 1.1, _pick_random_outfit_color())
	jarl.name = "Jarl"
	jarl.position = Vector3(jarl_x, deck_y_raised, 0)
	jarl.rotation.y = deg_to_rad(90.0)
	crew.add_child(jarl)

	# Rowers (t range compressed 10% more toward mast: 0.19..0.81)
	for i in range(oar_pairs):
		var t = lerp(0.19, 0.81, float(i + 0.5) / float(oar_pairs))
		var spine_pt = cd.get_spine_point(t)
		var gunwale = cd.get_gunwale_at_t(t)
		var x = spine_pt.x
		var inboard_z = gunwale.z * 0.6
		var rower_y = deck_y_raised if (i == 0 or i == oar_pairs - 1) else deck_y  # End positions raised 15%

		var starboard_rower = FigureGenerator.create_figure(figure_height, figure_width, _pick_random_outfit_color())
		starboard_rower.name = "Rower_S_%d" % i
		starboard_rower.position = Vector3(x, rower_y, inboard_z)   # styrbord = +Z
		starboard_rower.rotation.y = deg_to_rad(90.0)
		crew.add_child(starboard_rower)

		var port_rower = FigureGenerator.create_figure(figure_height, figure_width, _pick_random_outfit_color())
		port_rower.name = "Rower_P_%d" % i
		port_rower.position = Vector3(x, rower_y, -inboard_z)  # babord = -Z
		port_rower.rotation.y = deg_to_rad(90.0)
		crew.add_child(port_rower)

	# Deck crew (center, uses compressed rower range)
	if deck_crew > 0:
		var crew_start_x = lerp(rower_center_x, rower_start_x, 0.6)
		var crew_end_x = lerp(rower_center_x, rower_end_x, 0.6)
		var rows = ceil(float(deck_crew) / 2.0)
		var per_row = 2

		var crew_idx = 0
		for row_i in range(int(rows)):
			var row_t = float(row_i + 0.5) / float(rows) if rows > 1 else 0.5
			var row_x = lerp(crew_start_x, crew_end_x, row_t)
			var at_end = (row_i == 0 or row_i == rows - 1)  # Furthest from mast
			var deck_fig_y = deck_y_raised if at_end else deck_y

			for col_i in range(per_row):
				if crew_idx >= deck_crew:
					break
				var z_offset = (col_i - 0.5) * 0.6

				var deck_fig = FigureGenerator.create_figure(figure_height, figure_width, _pick_random_outfit_color())
				deck_fig.name = "DeckCrew_%d" % crew_idx
				deck_fig.position = Vector3(row_x, deck_fig_y, z_offset)
				deck_fig.rotation.y = deg_to_rad(90.0)
				crew.add_child(deck_fig)
				crew_idx += 1

	ship.add_child(crew)


static func _pick_random_outfit_color() -> Color:
	return ShipMaterials.TOP_STRAKE_COLORS[randi() % ShipMaterials.TOP_STRAKE_COLORS.size()]
