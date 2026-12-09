class_name ShipWoodTextureGenerator
extends RefCounted
## Procedural planking textures, unique per ship (seeded). The finish runs from light varnished pine through
## oiled and weathered brown to almost black tar, as on the boat references (Spec/Referanser/Båt).
##
## Texture layout matches the hull UVs from HullMeshGenerator: U = strake index (one unit per strake),
## V = arc length along the ship in rib spacings. The texture holds PLANKS_ACROSS strakes side by side and
## SPACINGS_ALONG rib spacings, so each strake gets its own plank with grain, butt joints and knots.

const PLANKS_ACROSS: int = 8
const SPACINGS_ALONG: float = 8.0
const PX_PER_PLANK: int = 16
const HEIGHT_PX: int = 512

## Finish colour stops: 0 = light varnished pine, 1 = black tar.
const FINISH_STOPS: Array[float] = [0.0, 0.3, 0.55, 0.8, 1.0]
const FINISH_COLORS: Array[Color] = [
	Color(0.86, 0.62, 0.34), Color(0.66, 0.40, 0.20), Color(0.42, 0.23, 0.12),
	Color(0.21, 0.13, 0.08), Color(0.075, 0.06, 0.05),
]
const FINISH_ROUGHNESS: Array[float] = [0.42, 0.6, 0.72, 0.62, 0.5]

const SEAM_WIDTH: float = 0.07       # fraction of the plank width darkened at each edge
const SEAM_DARKEN: float = 0.35
const PLANK_TONE_JITTER: float = 0.09
const GRAIN_STRENGTH: float = 0.22
const BUTT_DARKEN: float = 0.45


## Hull, keel and deck materials for one ship. finish < 0 = drawn from the seed.
static func hull_materials(seed: int, finish: float = -1.0) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	if finish < 0.0:
		finish = random_finish(rng)
	var base := finish_color(finish)
	var images := _plank_images(rng, base, finish)
	images.albedo.generate_mipmaps()
	images.normal.generate_mipmaps()
	var albedo := ImageTexture.create_from_image(images.albedo)
	var normal := ImageTexture.create_from_image(images.normal)
	var roughness := finish_roughness(finish)

	var hull := _material(albedo, normal, roughness)
	hull.uv1_scale = Vector3(1.0 / PLANKS_ACROSS, 1.0 / SPACINGS_ALONG, 1.0)

	# Keel: one plank column, grain along its length (keel V is arc length in beam halves)
	var keel := _material(albedo, normal, roughness)
	keel.albedo_color = Color(0.85, 0.85, 0.85)
	keel.uv1_scale = Vector3(1.0 / PLANKS_ACROSS, 1.0 / SPACINGS_ALONG, 1.0)

	# Deck boards run fore and aft along deck U: the same planks turned a quarter, kept lighter (less tar inboard)
	var deck_rng := RandomNumberGenerator.new()
	deck_rng.seed = seed ^ 0x5eed
	var deck_finish := finish * 0.55
	var deck_images := _plank_images(deck_rng, finish_color(deck_finish), deck_finish)
	deck_images.albedo.rotate_90(CLOCKWISE)
	deck_images.normal.rotate_90(CLOCKWISE)
	deck_images.albedo.generate_mipmaps()
	deck_images.normal.generate_mipmaps()
	var deck := _material(ImageTexture.create_from_image(deck_images.albedo), ImageTexture.create_from_image(deck_images.normal), finish_roughness(deck_finish))
	deck.uv1_scale = Vector3(1.0 / SPACINGS_ALONG, 2.0, 1.0)
	return {"hull": hull, "keel": keel, "deck": deck, "finish": finish}


## Mostly oiled or weathered brown; light varnish and black tar are the rarer ends.
static func random_finish(rng: RandomNumberGenerator) -> float:
	var r := rng.randf()
	if r < 0.18:
		return rng.randf_range(0.0, 0.22)
	if r < 0.8:
		return rng.randf_range(0.22, 0.75)
	return rng.randf_range(0.75, 1.0)


static func finish_color(finish: float) -> Color:
	return _gradient(finish, FINISH_COLORS)


static func finish_roughness(finish: float) -> float:
	var f := clampf(finish, 0.0, 1.0)
	for i in range(FINISH_STOPS.size() - 1):
		if f <= FINISH_STOPS[i + 1]:
			var t := (f - FINISH_STOPS[i]) / (FINISH_STOPS[i + 1] - FINISH_STOPS[i])
			return lerpf(FINISH_ROUGHNESS[i], FINISH_ROUGHNESS[i + 1], t)
	return FINISH_ROUGHNESS[FINISH_ROUGHNESS.size() - 1]


static func _gradient(finish: float, colors: Array[Color]) -> Color:
	var f := clampf(finish, 0.0, 1.0)
	for i in range(FINISH_STOPS.size() - 1):
		if f <= FINISH_STOPS[i + 1]:
			var t := (f - FINISH_STOPS[i]) / (FINISH_STOPS[i + 1] - FINISH_STOPS[i])
			return colors[i].lerp(colors[i + 1], t)
	return colors[colors.size() - 1]


static func _material(albedo: Texture2D, normal: Texture2D, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = albedo
	mat.normal_enabled = true
	mat.normal_texture = normal
	mat.normal_scale = 0.6
	mat.roughness = roughness
	mat.metallic = 0.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


## { "albedo": Image, "normal": Image } for PLANKS_ACROSS planks; tileable in both directions.
static func _plank_images(rng: RandomNumberGenerator, base: Color, finish: float) -> Dictionary:
	var w := PLANKS_ACROSS * PX_PER_PLANK
	var h := HEIGHT_PX
	# Long fibres: seamless noise squashed along the planks, then stretched back
	var grain_noise := FastNoiseLite.new()
	grain_noise.seed = rng.randi()
	grain_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	grain_noise.frequency = 0.09
	grain_noise.fractal_octaves = 3
	var grain := grain_noise.get_seamless_image(w, h / 8)
	grain.convert(Image.FORMAT_L8)
	grain.resize(w, h, Image.INTERPOLATE_CUBIC)
	# Broad blotches: weathering on light wood, worn tar on dark
	var blotch_noise := FastNoiseLite.new()
	blotch_noise.seed = rng.randi()
	blotch_noise.frequency = 0.02
	var blotch := blotch_noise.get_seamless_image(w, h / 4)
	blotch.convert(Image.FORMAT_L8)
	blotch.resize(w, h, Image.INTERPOLATE_BILINEAR)

	var albedo := Image.create(w, h, false, Image.FORMAT_RGB8)
	var height := Image.create(w, h, false, Image.FORMAT_L8)
	# Dark tar shows its streaks as lighter wear, light wood as darker grain
	var grain_sign := -1.0 if finish < 0.7 else 1.0
	var grain_amount := GRAIN_STRENGTH * lerpf(1.0, 0.55, smoothstep(0.7, 1.0, finish))

	for col in PLANKS_ACROSS:
		var tone := 1.0 + rng.randf_range(-PLANK_TONE_JITTER, PLANK_TONE_JITTER)
		var warm := rng.randf_range(-0.03, 0.03)
		var plank_color := Color(base.r * tone * (1.0 + warm), base.g * tone, base.b * tone * (1.0 - warm))
		# One butt joint per column in the tile, at a random place
		var butt_y := rng.randi_range(0, h - 1)
		var knots: Array[Vector3] = []
		for _k in rng.randi_range(0, 2):
			knots.append(Vector3(rng.randf_range(0.25, 0.75) * PX_PER_PLANK, rng.randf_range(0.0, h), rng.randf_range(1.5, 3.0)))
		var x0 := col * PX_PER_PLANK
		for px in PX_PER_PLANK:
			var fx := (float(px) + 0.5) / float(PX_PER_PLANK)
			var edge := minf(fx, 1.0 - fx)
			var seam := SEAM_DARKEN * (1.0 - smoothstep(0.0, SEAM_WIDTH, edge))
			for y in h:
				var g := grain.get_pixel(x0 + px, y).r - 0.5
				var b := blotch.get_pixel(x0 + px, y).r - 0.5
				var shade := 1.0 + grain_sign * g * grain_amount * 2.0 + b * 0.18
				var dy := absi(y - butt_y)
				dy = mini(dy, h - dy)
				var groove := seam
				if dy <= 1:
					groove = maxf(groove, BUTT_DARKEN)
				for knot in knots:
					var kdx: float = (float(px) - knot.x) / knot.z
					var kdy: float = wrapf(float(y) - knot.y, -h * 0.5, h * 0.5) / (knot.z * 2.6)
					var kd := kdx * kdx + kdy * kdy
					if kd < 1.0:
						shade *= lerpf(0.55, 1.0, kd)
				shade *= 1.0 - groove
				albedo.set_pixel(x0 + px, y, Color(plank_color.r * shade, plank_color.g * shade, plank_color.b * shade))
				height.set_pixel(x0 + px, y, Color(0.5 + g * 0.35 - groove, 0, 0))
	height.convert(Image.FORMAT_RGB8)
	height.bump_map_to_normal_map(2.0)
	return {"albedo": albedo, "normal": height}
