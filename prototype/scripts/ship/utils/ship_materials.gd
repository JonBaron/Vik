class_name ShipMaterials
extends RefCounted
## Materials for ship mesh generation


## Create a simple wood material with the given color
static func wood(color: Color) -> StandardMaterial3D:
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.75
	mat.metallic = 0.0
	return mat


## Create a wood plank material with real texture
## darker: If true, creates a darker wood variant for internal structures
static func wood_planks(base_color: Color, darker: bool = false) -> StandardMaterial3D:
	var mat = StandardMaterial3D.new()
	
	# Adjust base color
	var adjusted_color = base_color
	if darker:
		adjusted_color = base_color.darkened(0.3)
	
	mat.albedo_color = adjusted_color
	mat.roughness = 0.8
	mat.metallic = 0.0
	
	# Try to load wood texture
	var texture_path = "res://prototype/assets/textures/YogeTexturesVol182Wood/WoodPlanks001_1K_Color.png"
	if FileAccess.file_exists(texture_path):
		var tex = load(texture_path)
		if tex:
			mat.albedo_texture = tex
			mat.albedo_color = Color.WHITE  # Let texture color through
			if darker:
				mat.albedo_color = Color(0.7, 0.7, 0.7)  # Darken via tint
	
	# UV scaling - planks run along ship length
	mat.uv1_scale = Vector3(4.0, 1.0, 1.0)
	
	return mat


## Standard hull planking color (golden oak like Gokstad)
static func hull_planks() -> StandardMaterial3D:
	return wood_planks(Color(0.55, 0.40, 0.25), false)


## Darker wood for ribs and internal structure
static func rib_wood() -> StandardMaterial3D:
	return wood_planks(Color(0.35, 0.25, 0.15), true)


## Lighter wood for oars and accessories
static func oar_wood() -> StandardMaterial3D:
	return wood(Color(0.6, 0.48, 0.32))


## Dark wood for keel and spine
static func keel_wood() -> StandardMaterial3D:
	return wood(Color(0.35, 0.25, 0.15))


## Rope material
static func rope() -> StandardMaterial3D:
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.35, 0.25)
	mat.roughness = 0.9
	mat.metallic = 0.0
	return mat


## Sail material (linen/wool)
static func sail() -> StandardMaterial3D:
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.80, 0.70)  # Off-white linen
	mat.roughness = 0.95
	mat.metallic = 0.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED  # Double-sided
	return mat
