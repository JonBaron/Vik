class_name QuaterniusBillboard
extends RefCounted

const QuaterniusSeasonColors = preload("res://game_rendering/terrain/quaternius_season_colors.gd")
## Shared billboard logic for Quaternius tree LOD.
## Used by TerrainDetails (in-game) and nature_pack_test_scene (dev tools).

const BILLBOARD_SIZE: Vector2 = Vector2(9.6, 18.0)  # World units, 20% narrower than original 12×18
## Billboard uses scale 1 (BILLBOARD_SIZE is final size). Trees use ASSET_SCALE.
const BILLBOARD_SCALE: float = 1.0
const DECIDUOUS_COLOR: Color = Color(0.4, 0.6, 0.35)
const CONIFEROUS_COLOR: Color = Color(0.2, 0.38, 0.22)

const TEXTURE_BASE_PATH: String = "res://game_rendering/world/assets/billboard_textures/"
const SEASON_NAMES: Array[String] = ["winter", "spring", "summer", "autumn"]

## Cache: "variant_season" -> Texture2D. Lazy-loaded.
static var _texture_cache: Dictionary = {}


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


## Create material with texture for QuadMesh. Falls back to color if texture missing.
static func create_material_for_billboard(variant: String, season: int, is_deciduous: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.9
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var tex: Texture2D = get_texture(variant, season)
	if tex:
		mat.albedo_texture = tex
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	else:
		mat.albedo_color = QuaterniusSeasonColors.get_foliage_color(season, 0, is_deciduous)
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
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color_override if color_override.r >= 0.0 else get_tree_color(is_deciduous)
	mat.roughness = 0.9
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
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
