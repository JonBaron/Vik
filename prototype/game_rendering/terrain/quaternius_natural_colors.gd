extends RefCounted
## Natural replacements for the Quaternius pack's stock colors (saturated, cartoon-like), keyed by the
## FBX material name. Leaves on trees are left alone here: QuaterniusSeasonColors tints them per season.

const REMAP: Dictionary = {
	"Wood": Color("4d4037"),      # grey-brown bark instead of red-brown
	"Rock": Color("85807a"),      # weathered granite/gneiss, warm grey
	"Berry": Color("6a2a2c"),
	"Cyan": Color("5d5f80"),      # flowers: dull blue-violet (bluebell/heather)
	"Yellow": Color("a08c52"),
	"White": Color("b8b6ae"),     # birch bark
	"Black": Color("2f2d2a"),
}
## Leaves of bushes, grass and plants (not trees).
const LEAF_REMAP: Dictionary = {
	"Green": Color("435033"),
	"DarkGreen": Color("323d29"),
}

static var _cache: Dictionary = {}


## Swap the stock materials of a Quaternius instance for shared natural-colored copies.
static func apply(instance: Node, recolor_leaves: bool) -> void:
	for node in [instance] + instance.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		if mi.material_override:
			var o := _natural(mi.material_override, recolor_leaves)
			if o:
				mi.material_override = o
			continue
		for i in mi.mesh.get_surface_count():
			var src: Material = mi.get_surface_override_material(i)
			if src == null:
				src = mi.mesh.surface_get_material(i)
			var m := _natural(src, recolor_leaves)
			if m:
				mi.set_surface_override_material(i, m)


static func _natural(src: Material, recolor_leaves: bool) -> Material:
	var std := src as StandardMaterial3D
	if std == null:
		return null
	var color: Variant = REMAP.get(std.resource_name, LEAF_REMAP.get(std.resource_name) if recolor_leaves else null)
	if color == null:
		return null
	var key := "%d_%s" % [src.get_instance_id(), recolor_leaves]
	if not _cache.has(key):
		var m := std.duplicate() as StandardMaterial3D
		m.albedo_color = color
		m.roughness = maxf(m.roughness, 0.9)
		_cache[key] = m
	return _cache[key]
