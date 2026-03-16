class_name QuaterniusBillboard
extends RefCounted

const QuaterniusSeasonColors = preload("res://game_rendering/terrain/quaternius_season_colors.gd")
## Shared billboard logic for Quaternius tree LOD.
## Used by TerrainDetails (in-game) and nature_pack_test_scene (dev tools).

const BILLBOARD_SIZE: Vector2 = Vector2(9.6, 18.0)  # World units, 20% narrower than original 12×18
## Billboard texture switches 1 phase ahead of mesh color blend, so they appear in sync.
const BILLBOARD_TEXTURE_PHASE_OFFSET: int = 1
## Billboard uses scale 1 (BILLBOARD_SIZE is final size). Trees use ASSET_SCALE.
const BILLBOARD_SCALE: float = 1.0
const DECIDUOUS_COLOR: Color = Color(0.32, 0.48, 0.28)
const CONIFEROUS_COLOR: Color = Color(0.18, 0.32, 0.20)

const TEXTURE_BASE_PATH: String = "res://game_rendering/world/assets/billboard_textures/"
const SEASON_NAMES: Array[String] = ["winter", "spring", "summer", "autumn"]
const BILLBOARD_SHADER_PATH: String = "res://game_rendering/shaders/billboard_tree.gdshader"

## Cache: "variant_season" -> Texture2D. Lazy-loaded.
static var _texture_cache: Dictionary = {}
static var _billboard_shader: Shader = null


static func create_mesh() -> Mesh:
	var quad := QuadMesh.new()
	quad.size = BILLBOARD_SIZE
	return quad


static func get_tree_color(is_deciduous: bool) -> Color:
	return DECIDUOUS_COLOR if is_deciduous else CONIFEROUS_COLOR


## Path to billboard texture for variant (e.g. "CommonTree_1") and season (0-3).
static func get_texture_path(variant: String, season: int) -> String:
	season = clampi(season, 0, 3)
	return TEXTURE_BASE_PATH.path_join("%s_%s.png" % [variant, SEASON_NAMES[season]])


## Load texture for variant+season. Cached. Returns null if file missing (use color fallback).
static func get_texture(variant: String, season: int) -> Texture2D:
	var key: String = "%s_%d" % [variant, season]
	if _texture_cache.has(key):
		return _texture_cache[key] as Texture2D
	var path: String = get_texture_path(variant, season)
	if not ResourceLoader.exists(path):
		return null
	var tex: Texture2D = load(path) as Texture2D
	if tex:
		_texture_cache[key] = tex
	return tex


## Create ShaderMaterial for billboard quad. season 0-3 or phase 0-7.
## When phase 0-7: texture uses offset phase (leads mesh color), fallback lerps. When season 0-3: backward compat.
static func create_material_for_billboard(variant: String, season_or_phase: int, is_deciduous: bool) -> ShaderMaterial:
	if not _billboard_shader:
		_billboard_shader = load(BILLBOARD_SHADER_PATH) as Shader
	var mat := ShaderMaterial.new()
	mat.shader = _billboard_shader
	var texture_season: int
	if season_or_phase > 3:
		var local_phase: int = (season_or_phase + 2) % 8
		texture_season = clampi(((local_phase + BILLBOARD_TEXTURE_PHASE_OFFSET) % 8) / 2, 0, 3)
	else:
		texture_season = clampi(season_or_phase, 0, 3)
	var tex: Texture2D = get_texture(variant, texture_season)
	if tex:
		mat.set_shader_parameter("tree_texture", tex)
		mat.set_shader_parameter("use_texture", true)
	else:
		mat.set_shader_parameter("use_texture", false)
		if season_or_phase <= 3:
			mat.set_shader_parameter("fallback_color", QuaterniusSeasonColors.get_foliage_color(season_or_phase, 0, is_deciduous))
		else:
			var local_phase: int = (season_or_phase + 2) % 8
			mat.set_shader_parameter("fallback_color", QuaterniusSeasonColors.get_foliage_color_for_phase(clampi(local_phase, 0, 7), 0, is_deciduous))
	return mat


## Check if texture-based billboards are available (generator has been run).
static func has_textures() -> bool:
	return ResourceLoader.exists(get_texture_path("CommonTree_1", 0))


## Y offset so billboard bottom sits on ground (QuadMesh is centered).
## Uses BILLBOARD_SCALE (1.0) since billboard size is already in world units.
static func get_ground_offset(scale_val: float = BILLBOARD_SCALE) -> float:
	return BILLBOARD_SIZE.y * 0.5 * scale_val


static func create_instance(pos: Vector3, is_deciduous: bool, scale_val: float = BILLBOARD_SCALE, color_override: Color = Color(-1, -1, -1), materials_out: Array = []) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = create_mesh()
	var ground_y: float = get_ground_offset(scale_val)
	mi.position = pos + Vector3(0.0, ground_y, 0.0)
	mi.scale = Vector3(scale_val, scale_val, scale_val)
	if not _billboard_shader:
		_billboard_shader = load(BILLBOARD_SHADER_PATH) as Shader
	var mat := ShaderMaterial.new()
	mat.shader = _billboard_shader
	var col: Color = color_override if color_override.r >= 0.0 else get_tree_color(is_deciduous)
	mat.set_shader_parameter("use_texture", false)
	mat.set_shader_parameter("fallback_color", col)
	mi.material_override = mat
	if materials_out:
		materials_out.append(mat)
	return mi


static func is_tree_with_billboard(filename: String) -> bool:
	var base: String = filename.get_basename()
	if "Dead" in base:
		return false
	return base.begins_with("CommonTree_") or base.begins_with("BirchTree_") or base.begins_with("Willow_") or base.begins_with("PineTree_")


static func is_deciduous_tree(filename: String) -> bool:
	var base: String = filename.get_basename()
	return base.begins_with("CommonTree_") or base.begins_with("BirchTree_") or base.begins_with("Willow_")
