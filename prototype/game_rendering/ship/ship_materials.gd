class_name ShipMaterials
extends RefCounted
## Materials for ship mesh generation

# Top strake (bordgang) paint palette - same 12 historical colors for ships in world and test scene
const TOP_STRAKE_COLORS: Array[Color] = [
	Color("#F5F5DC"), Color("#D4AF37"), Color("#C5672D"), Color("#FF4500"),
	Color("ea0000ff"), Color("#8B0000"), Color("#362C2A"), Color("186718ff"),
	Color("#36454F"), Color("#A9B7C0"), Color("#000000"), Color("#708090"),
]


## Return a random color from the top strake palette (for ships placed in landscape)
static func get_random_top_strake_color() -> Color:
	return TOP_STRAKE_COLORS[randi() % TOP_STRAKE_COLORS.size()]


## Top strake painted in bands (ShipLook.top_strake_stripes: [color index, width], sheer first).
## Strake U runs 0 at the sheer to 1 at its lower edge; beyond that (lap underside) the last band continues.
static func top_strake_striped(stripes: Array) -> StandardMaterial3D:
	const W := 256
	var img := Image.create(W, 4, false, Image.FORMAT_RGB8)
	var edges: Array[float] = []
	var acc := 0.0
	for band in stripes:
		acc += float(band[1])
		edges.append(acc)
	for x in W:
		var u := (float(x) + 0.5) / float(W) * acc
		var i := 0
		while i < edges.size() - 1 and u > edges[i]:
			i += 1
		var c := _muted_paint(TOP_STRAKE_COLORS[int(stripes[i][0]) % TOP_STRAKE_COLORS.size()])
		for y in 4:
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var mat := top_strake_paint(Color.WHITE)
	mat.albedo_color = Color.WHITE
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.texture_repeat = false
	return mat


static func _muted_paint(color: Color) -> Color:
	return color.darkened(0.12).lerp(Color(0.45, 0.45, 0.45), 0.15)


## Muted palette color by index for buildings and ships (#218).
static func muted_paint_color(index: int) -> Color:
	return _muted_paint(TOP_STRAKE_COLORS[posmod(index, TOP_STRAKE_COLORS.size())])


## Create a simple wood material with the given color
static func wood(color: Color) -> StandardMaterial3D:
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.75
	mat.metallic = 0.0
	return mat


## Solid paint for top strake (øverste bordgang) - no texture, matte and muted look.
## Double-sided so bordgang is visible from inside hull too.
static func top_strake_paint(color: Color) -> StandardMaterial3D:
	var mat = StandardMaterial3D.new()
	mat.albedo_color = _muted_paint(color)  # Slightly darker and desaturated
	mat.roughness = 0.95   # Very matte, minimal specular
	mat.metallic = 0.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED  # 2-faced: render from both sides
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
	
	var texture_path = "res://game_rendering/ship/assets/textures/ships/T_Wood_Color.png"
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


## Standard hull planking with Wood7 texture (bordgang). In-game ships use only ships/Wood7.
static func hull_planks() -> StandardMaterial3D:
	var mat = StandardMaterial3D.new()
	var base_path = "res://game_rendering/ship/assets/textures/ships/"
	var prefix = "T_Wood_"

	var color_tex = load(base_path + prefix + "Color.png") as Texture2D
	if color_tex:
		mat.albedo_texture = color_tex
		mat.albedo_color = Color(1.0, 0.95, 0.85)  # Slight warm tint
	else:
		mat.albedo_color = Color(0.55, 0.40, 0.25)  # Fallback color

	var normal_tex = load(base_path + prefix + "Normal.png") as Texture2D
	if normal_tex:
		mat.normal_enabled = true
		mat.normal_texture = normal_tex
		mat.normal_scale = 1.0

	var height_tex = load(base_path + prefix + "Height.png") as Texture2D
	if height_tex:
		mat.heightmap_enabled = true
		mat.heightmap_texture = height_tex
		mat.heightmap_scale = 0.02

	var ao_tex = load(base_path + prefix + "AO.png") as Texture2D
	if ao_tex:
		mat.ao_enabled = true
		mat.ao_texture = ao_tex
		mat.ao_light_affect = 0.5
	
	mat.roughness = 0.75
	mat.metallic = 0.0
	
	# UV scaling: u = station index, v = level index in hull mesh -> one repeat per spant-length, one per strake height
	mat.uv1_scale = Vector3(1.0, 1.0, 1.0)
	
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


## Rope material (black)
static func rope() -> StandardMaterial3D:
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.08, 0.08, 0.08)
	mat.roughness = 0.9
	mat.metallic = 0.0
	return mat


## Sail material (linen/wool)
static func sail() -> ShaderMaterial:
	return sail_colored(Color(0.85, 0.80, 0.70))


## Sail material with a given color (for striped sails)
static func sail_colored(color: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://game_rendering/shaders/sail_cloth.gdshader")
	mat.set_shader_parameter("cloth_color", color)
	return mat
