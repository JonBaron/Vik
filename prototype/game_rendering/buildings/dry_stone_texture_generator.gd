class_name DryStoneTextureGenerator
extends RefCounted
## Seamless dry-stone wall texture (no mortar): irregular grey/brown stones of varying size in
## staggered courses with narrow dark joints. Cellular (Voronoi) noise, generated square and
## squashed vertically so stones lie flat. One tile covers TILE_SIZE metres; use metric UVs (or
## object-space triplanar with uv_scale()) so stone size does not depend on wall length.
## Textures and materials are cached per seed.

const TILE_SIZE := Vector2(1.6, 0.8)
const RESOLUTION: int = 256

static var _materials: Dictionary = {}


static func texture(seed: int) -> ImageTexture:
	return material(seed).albedo_texture


## UV scale for object-space triplanar mapping, one tile per TILE_SIZE metres.
static func uv_scale() -> Vector3:
	return Vector3(1.0 / TILE_SIZE.x, 1.0 / TILE_SIZE.y, 1.0 / TILE_SIZE.x)


## Material for dry-stone geometry; vertex color tints the stones (use white for the plain look).
static func material(seed: int) -> StandardMaterial3D:
	if _materials.has(seed):
		return _materials[seed]
	var albedo := _albedo(seed)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = ImageTexture.create_from_image(albedo[0])
	m.normal_enabled = true
	m.normal_texture = ImageTexture.create_from_image(albedo[1])
	m.normal_scale = 0.8
	m.roughness = 0.95
	m.uv1_triplanar = true
	m.uv1_scale = uv_scale()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_materials[seed] = m
	return m


## [albedo Image, normal map Image]
static func _albedo(seed: int) -> Array:
	var size := RESOLUTION
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.frequency = 0.028
	noise.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
	noise.cellular_jitter = 0.95
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	# Edge distance (F2 - F1): ~0 on joints between cells, large inside a stone.
	noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	var edges := noise.get_seamless_image(size, size, false, false, 0.1, true)
	noise.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
	var cells := noise.get_seamless_image(size, size, false, false, 0.1, true)
	var grain := FastNoiseLite.new()
	grain.seed = seed + 1
	grain.frequency = 0.08
	grain.fractal_octaves = 3
	var speck := grain.get_seamless_image(size, size, false, false, 0.1, true)
	# Square tile squashed to 2:1 -> stones about twice as wide as tall, courses staggered by
	# the random cell centres.
	var h := size / 2
	for img in [edges, cells, speck]:
		img.resize(size, h, Image.INTERPOLATE_BILINEAR)
	var out := Image.create(size, h, false, Image.FORMAT_RGB8)
	var height := Image.create(size, h, false, Image.FORMAT_RGB8)
	var grey := Color(0.56, 0.55, 0.52)
	var brown := Color(0.55, 0.47, 0.38)
	var dark := Color(0.40, 0.42, 0.40)
	for y in range(h):
		for x in range(size):
			var e := edges.get_pixel(x, y).r
			var cv := cells.get_pixel(x, y).r
			var sp := speck.get_pixel(x, y).r
			var stone := grey.lerp(brown, smoothstep(0.55, 0.9, cv)).lerp(dark, smoothstep(0.35, 0.05, cv) * 0.7)
			stone = stone * (0.82 + 0.3 * sp)
			# Rounded stone faces: brighter towards the middle, very dark narrow joints.
			var bulge := smoothstep(0.0, 0.35, e)
			var joint := smoothstep(0.02, 0.09, e)
			var c := (stone * (0.78 + 0.22 * bulge)).lerp(Color(0.08, 0.07, 0.06), 1.0 - joint)
			out.set_pixel(x, y, Color(c.r, c.g, c.b))
			var hv := bulge * joint
			height.set_pixel(x, y, Color(hv, hv, hv))
	out.generate_mipmaps()
	height.bump_map_to_normal_map(6.0)
	height.generate_mipmaps()
	return [out, height]
