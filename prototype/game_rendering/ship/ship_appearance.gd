class_name ShipAppearance
extends RefCounted
## Hull/sail/flag colors for ships in the world (shared by ShipMotion and world spawn).


## Apply bordgang/stavn from GameSession player index (-1 = random palette).
static func apply_player_hull_colors(ship: Node3D, player_color_index: int) -> void:
	var hull = ship.get_node_or_null("Hull")
	if not hull:
		return
	var mesh_instance = hull.get_node_or_null("UnifiedHull") as MeshInstance3D
	if not mesh_instance:
		return
	var color: Color
	if player_color_index >= 0 and player_color_index < GameSession.players.size():
		var pl = GameSession.players[player_color_index]
		color = ShipMaterials.TOP_STRAKE_COLORS[pl.color_index % 12] if pl else ShipMaterials.get_random_top_strake_color()
	else:
		color = ShipMaterials.get_random_top_strake_color()
	mesh_instance.set_surface_override_material(2, ShipMaterials.top_strake_paint(color))
	mesh_instance.set_surface_override_material(4, ShipMaterials.top_strake_paint(color))


## Naust UI overrides: top_strake, stem_ornament, sail_1, sail_2, flag (int indices).
static func apply_color_overrides(ship: Node3D, overrides: Dictionary) -> void:
	var hull_node = ship.get_node_or_null("Hull")
	var hull = hull_node.get_node_or_null("UnifiedHull") as MeshInstance3D if hull_node else null
	if hull:
		if overrides.has("top_strake"):
			var c: Color = ShipMaterials.TOP_STRAKE_COLORS[int(overrides["top_strake"]) % ShipMaterials.TOP_STRAKE_COLORS.size()]
			hull.set_surface_override_material(2, ShipMaterials.top_strake_paint(c))
		if overrides.has("stem_ornament"):
			var c2: Color = ShipMaterials.TOP_STRAKE_COLORS[int(overrides["stem_ornament"]) % ShipMaterials.TOP_STRAKE_COLORS.size()]
			hull.set_surface_override_material(4, ShipMaterials.top_strake_paint(c2))
	var mast_rigging = ship.find_child("MastAndRigging", true, false)
	if mast_rigging:
		if overrides.has("sail_1") and overrides.has("sail_2"):
			var sail_node = mast_rigging.find_child("Sail", true, false)
			if sail_node is MeshInstance3D:
				var color1: Color = ShipMaterials.TOP_STRAKE_COLORS[int(overrides["sail_1"]) % ShipMaterials.TOP_STRAKE_COLORS.size()]
				var color2: Color = ShipMaterials.TOP_STRAKE_COLORS[int(overrides["sail_2"]) % ShipMaterials.TOP_STRAKE_COLORS.size()]
				var mat1 := ShipMaterials.sail_colored(color1)
				var mat2 := ShipMaterials.sail_colored(color2)
				(sail_node as MeshInstance3D).set_surface_override_material(0, mat1)
				(sail_node as MeshInstance3D).set_surface_override_material(1, mat2)
				(sail_node as MeshInstance3D).set_surface_override_material(2, mat1)
				(sail_node as MeshInstance3D).set_surface_override_material(3, mat2)
		if overrides.has("flag"):
			var flag_node = mast_rigging.find_child("Flag", true, false)
			if flag_node is MeshInstance3D:
				var flag_color: Color = ShipMaterials.TOP_STRAKE_COLORS[int(overrides["flag"]) % ShipMaterials.TOP_STRAKE_COLORS.size()]
				(flag_node as MeshInstance3D).material_override = ShipMaterials.sail_colored(flag_color)
