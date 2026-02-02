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


## Standard hull planking with Wood13 texture (bordgang)
static func hull_planks() -> StandardMaterial3D:
	var mat = StandardMaterial3D.new()
	
	var base_path = "res://prototype/assets/textures/YogeTexturesVol182Wood/Wood13Textures/"
	
	# Try to load textures - use ResourceLoader.exists() to avoid errors
	var color_path = base_path + "T_Wood13_Color.png"
	if ResourceLoader.exists(color_path):
		var color_tex = load(color_path)
		if color_tex:
			mat.albedo_texture = color_tex
			mat.albedo_color = Color(1.0, 0.95, 0.85)  # Slight warm tint
	
	if not mat.albedo_texture:
		mat.albedo_color = Color(0.55, 0.40, 0.25)  # Fallback color
	
	# Normal map for surface detail
	var normal_path = base_path + "T_Wood13_Normal.png"
	if ResourceLoader.exists(normal_path):
		var normal_tex = load(normal_path)
		if normal_tex:
			mat.normal_enabled = true
			mat.normal_texture = normal_tex
			mat.normal_scale = 1.0
	
	# Height/Displacement for depth (used as detail)
	var height_path = base_path + "T_Wood13_Height.png"
	if ResourceLoader.exists(height_path):
		var height_tex = load(height_path)
		if height_tex:
			mat.heightmap_enabled = true
			mat.heightmap_texture = height_tex
			mat.heightmap_scale = 0.02
	
	# Ambient Occlusion for shadows in crevices
	var ao_path = base_path + "T_Wood13_AO.png"
	if ResourceLoader.exists(ao_path):
		var ao_tex = load(ao_path)
		if ao_tex:
			mat.ao_enabled = true
			mat.ao_texture = ao_tex
			mat.ao_light_affect = 0.5
	
	mat.roughness = 0.75
	mat.metallic = 0.0
	
	# UV scaling - planks run along ship length
	mat.uv1_scale = Vector3(2.0, 4.0, 1.0)  # Repeat along length
	
	# Double-sided for visible from inside
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	
	return mat


## Darker wood for ribs and internal structure
static func rib_wood() -> StandardMaterial3D:
	var mat = hull_planks()
	mat.albedo_color = Color(0.6, 0.5, 0.4)  # Darker tint
	return mat


## Lighter wood for oars and accessories
static func oar_wood() -> StandardMaterial3D:
	return wood(Color(0.6, 0.48, 0.32))


## Dark wood for keel and spine with Wood7 texture
static func keel_wood() -> StandardMaterial3D:
	var mat = StandardMaterial3D.new()
	
	var base_path = "res://prototype/assets/textures/YogeTexturesVol182Wood/Wood7Textures/"
	
	# Try to load textures - use ResourceLoader.exists() to avoid errors
	var color_path = base_path + "T_Wood7_Color.png"
	if ResourceLoader.exists(color_path):
		var color_tex = load(color_path)
		if color_tex:
			mat.albedo_texture = color_tex
			mat.albedo_color = Color(0.85, 0.75, 0.65)  # Slight darkening
	
	if not mat.albedo_texture:
		mat.albedo_color = Color(0.35, 0.25, 0.15)  # Fallback color
	
	# Normal map for surface detail
	var normal_path = base_path + "T_Wood7_Normal.png"
	if ResourceLoader.exists(normal_path):
		var normal_tex = load(normal_path)
		if normal_tex:
			mat.normal_enabled = true
			mat.normal_texture = normal_tex
			mat.normal_scale = 1.0
	
	# Height/Displacement
	var height_path = base_path + "T_Wood7_Height.png"
	if ResourceLoader.exists(height_path):
		var height_tex = load(height_path)
		if height_tex:
			mat.heightmap_enabled = true
			mat.heightmap_texture = height_tex
			mat.heightmap_scale = 0.015
	
	# Ambient Occlusion
	var ao_path = base_path + "T_Wood7_AO.png"
	if ResourceLoader.exists(ao_path):
		var ao_tex = load(ao_path)
		if ao_tex:
			mat.ao_enabled = true
			mat.ao_texture = ao_tex
			mat.ao_light_affect = 0.5
	
	mat.roughness = 0.8
	mat.metallic = 0.0
	
	# UV scaling - grain runs along keel length
	mat.uv1_scale = Vector3(8.0, 2.0, 1.0)
	
	return mat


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
