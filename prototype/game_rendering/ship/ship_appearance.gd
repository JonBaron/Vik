class_name ShipAppearance
extends RefCounted
## Hull/sail/flag colors for ships in the world (shared by ShipMotion and world spawn); per-ship colors live in ShipLook.


## Color overrides (apply_color_overrides format) from a ShipLook; -1 entries keep the generated default.
static func look_overrides(look: ShipLook) -> Dictionary:
	var overrides := {}
	if look.top_strake_color >= 0:
		overrides["top_strake"] = look.top_strake_color
	if not look.top_strake_stripes.is_empty():
		overrides["top_strake_stripes"] = look.top_strake_stripes
	if look.stem_ornament_color >= 0:
		overrides["stem_ornament"] = look.stem_ornament_color
	if look.sail_color_1 >= 0 and look.sail_color_2 >= 0:
		overrides["sail_1"] = look.sail_color_1
		overrides["sail_2"] = look.sail_color_2
	if look.flag_color >= 0:
		overrides["flag"] = look.flag_color
	return overrides


## Naust UI overrides: top_strake, stem_ornament, sail_1, sail_2, flag (int indices);
## top_strake_stripes (ShipLook bands) paints the top strake in stripes instead of top_strake.
static func apply_color_overrides(ship: Node3D, overrides: Dictionary) -> void:
	var hull_node = ship.get_node_or_null("Hull")
	var hull = hull_node.get_node_or_null("UnifiedHull") as MeshInstance3D if hull_node else null
	if hull:
		var stripes: Array = overrides.get("top_strake_stripes", [])
		if not stripes.is_empty():
			hull.set_surface_override_material(2, ShipMaterials.top_strake_striped(stripes))
		elif overrides.has("top_strake"):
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
			if flag_node is Pennant:
				(flag_node as Pennant).set_color(ShipMaterials.TOP_STRAKE_COLORS[int(overrides["flag"]) % ShipMaterials.TOP_STRAKE_COLORS.size()])


## Multiplicative tint retains exact plank layout, grain and normal maps. Only unpainted hull
## surfaces are affected; material instances are private to this ship.
static func age_tint(age_years: float) -> Color:
	var t := clampf(age_years / 25.0, 0.0, 1.0)
	return Color.WHITE.lerp(Color(0.34, 0.28, 0.23), t)

static func apply_hull_age(ship: Node3D, age_years: float) -> void:
	var age_band := clampi(floori(age_years), 0, 25)
	if int(ship.get_meta("hull_age_band", -1)) == age_band:
		return
	var hull := ship.get_node_or_null("Hull/UnifiedHull") as MeshInstance3D
	if hull == null or hull.mesh == null:
		return
	var tint := age_tint(float(age_band))
	var painted: Array = ship.get_meta("age_painted_surfaces", [])
	for surface in [0, 1, 2, 3, 4]:
		if surface in painted:
			continue
		if surface >= hull.mesh.get_surface_count():
			continue
		# Paint overrides are not wood; keep them intact.
		var overrides: Dictionary = ship.get_meta("color_overrides", {})
		if surface == 2 and (overrides.has("top_strake") or not overrides.get("top_strake_stripes", []).is_empty() or (not ship.has_meta("hull_age_band") and hull.get_surface_override_material(2) != null)):
			painted.append(surface)
			continue
		if surface == 4 and (overrides.has("stem_ornament") or (not ship.has_meta("hull_age_band") and hull.get_surface_override_material(4) != null)):
			painted.append(surface)
			continue
		var base := hull.mesh.surface_get_material(surface) as StandardMaterial3D
		if base == null:
			continue
		var mat := hull.get_surface_override_material(surface) as StandardMaterial3D
		if mat == null or mat == base or not ship.has_meta("hull_age_band"):
			mat = base.duplicate() as StandardMaterial3D
			hull.set_surface_override_material(surface, mat)
		mat.albedo_color = base.albedo_color * tint
	ship.set_meta("age_painted_surfaces", painted)
	ship.set_meta("hull_age_band", age_band)
