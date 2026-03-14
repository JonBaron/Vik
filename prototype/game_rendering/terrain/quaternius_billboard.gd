class_name QuaterniusBillboard
extends RefCounted
## Shared billboard logic for Quaternius tree LOD.
## Used by TerrainDetails (in-game) and nature_pack_test_scene (dev tools).

const BILLBOARD_SIZE: Vector2 = Vector2(8.0, 12.0)
const DECIDUOUS_COLOR: Color = Color(0.4, 0.6, 0.35)
const CONIFEROUS_COLOR: Color = Color(0.2, 0.38, 0.22)


static func create_mesh() -> Mesh:
	var quad := QuadMesh.new()
	quad.size = BILLBOARD_SIZE
	return quad


static func get_tree_color(is_deciduous: bool) -> Color:
	return DECIDUOUS_COLOR if is_deciduous else CONIFEROUS_COLOR


static func create_instance(pos: Vector3, is_deciduous: bool, scale_val: float = QuaterniusScale.ASSET_SCALE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = create_mesh()
	mi.position = pos
	mi.scale = Vector3(scale_val, scale_val, scale_val)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = get_tree_color(is_deciduous)
	mat.roughness = 0.9
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mi.material_override = mat
	return mi


static func is_tree_with_billboard(filename: String) -> bool:
	var base: String = filename.get_basename()
	if "Dead" in base:
		return false
	return base.begins_with("CommonTree_") or base.begins_with("BirchTree_") or base.begins_with("Willow_") or base.begins_with("PineTree_")


static func is_deciduous_tree(filename: String) -> bool:
	var base: String = filename.get_basename()
	return base.begins_with("CommonTree_") or base.begins_with("BirchTree_") or base.begins_with("Willow_")
