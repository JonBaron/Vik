class_name ShipWoodTextureGenerator
extends RefCounted
## Procedural wood textures, unique per ship (seeded). The finish comes in ShipLook wood types from light
## varnished pine through oiled and weathered brown to almost black tar, as on the boat references
## (Spec/Referanser/Båt). Hull, keel, deck and oars of one ship share the type.
##
## Hull layout matches the hull UVs from HullMeshGenerator: U = strake index (one unit per strake),
## V = arc length along the ship in rib spacings. The texture holds PLANKS_ACROSS strakes side by side and
## SPACINGS_ALONG rib spacings, so each strake gets its own plank with grain, butt joints and knots.
## Deck: U = rib spacings along the ship (whole numbers on the ribs), V = 0..1 across the beam. Broad, short
## floor boards lie fore and aft from rib to rib, with the rib tops showing across the deck between them.

const PLANKS_ACROSS: int = 8
const SPACINGS_ALONG: float = 8.0
const PX_PER_PLANK: int = 16
const HEIGHT_PX: int = 512

const DECK_SPACINGS: int = 4
const DECK_PX_PER_SPACING: int = 64
const DECK_HEIGHT_PX: int = 256
## Floor board width; the board count across follows the beam.
const DECK_BOARD_WIDTH_M: float = 0.6
## Rib top showing across the deck, as a fraction of the rib spacing.
const DECK_RIB_WIDTH: float = 0.08

const OAR_WIDTH_PX: int = 32
const OAR_HEIGHT_PX: int = 256

## Finish per ShipLook wood type: 0 = light varnished pine … 1 = black tar.
const WOOD_TYPE_FINISH: Array[float] = [0.0, 0.12, 0.25, 0.37, 0.5, 0.62, 0.74, 0.87, 1.0]
## Per-ship spread within a type, from the plank seed.
const FINISH_JITTER: float = 0.025
## Decks and oars are kept lighter than the hull (oiled rather than tarred).
const DECK_FINISH_FACTOR: float = 0.45
const OAR_FINISH_FACTOR: float = 0.6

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


## { hull, keel, deck, oar: StandardMaterial3D, finish: float } for one ship.
static func ship_materials(seed: int, wood_type: int, beam: float) -> Dictionary:
	return materials_from_images(ship_images(seed, wood_type, beam))


## The pixel work of ship_materials (most of a ship's build time). Uses only its own images and noise,
## so it may run on a worker thread; materials_from_images then makes the materials.
static func ship_images(seed: int, wood_type: int, beam: float) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var finish := clampf(type_finish(wood_type) + rng.randf_range(-FINISH_JITTER, FINISH_JITTER), 0.0, 1.0)
	var planks := _plank_images(rng, finish_color(finish), finish)
	var deck_finish := finish * DECK_FINISH_FACTOR
	var boards := clampi(roundi(beam / DECK_BOARD_WIDTH_M), 4, 14)
	var deck := _deck_images(rng, finish_color(deck_finish), deck_finish, boards)
	var oar := _oar_image(seed, wood_type)
	for img: Image in [planks.albedo, planks.normal, deck.albedo, deck.normal, oar]:
		img.generate_mipmaps()
	return {"finish": finish, "deck_finish": deck_finish, "planks": planks, "deck": deck, "oar": oar,
		"oar_roughness": finish_roughness(type_finish(wood_type) * OAR_FINISH_FACTOR)}


static func materials_from_images(images: Dictionary) -> Dictionary:
	var finish: float = images.finish
	var albedo := ImageTexture.create_from_image(images.planks.albedo)
	var normal := ImageTexture.create_from_image(images.planks.normal)
	var roughness := finish_roughness(finish)

	var hull := _material(albedo, normal, roughness)
	hull.uv1_scale = Vector3(1.0 / PLANKS_ACROSS, 1.0 / SPACINGS_ALONG, 1.0)

	# Keel: one plank column, grain along its length (keel V is arc length in beam halves)
	var keel := _material(albedo, normal, roughness)
	keel.albedo_color = Color(0.85, 0.85, 0.85)
	keel.uv1_scale = Vector3(1.0 / PLANKS_ACROSS, 1.0 / SPACINGS_ALONG, 1.0)

	var deck := _material(ImageTexture.create_from_image(images.deck.albedo), ImageTexture.create_from_image(images.deck.normal),
		finish_roughness(images.deck_finish))
	deck.uv1_scale = Vector3(1.0 / DECK_SPACINGS, 1.0, 1.0)

	return {"hull": hull, "keel": keel, "deck": deck, "oar": _oar_material(images.oar, images.oar_roughness), "finish": finish}


## Oars and steering oar: the ship's finish, lighter, with grain only (no planks). Grain runs along V.
## Albedo only: oar UVs come from primitive meshes or are procedural, so tangent space is not reliable.
static func oar_material(seed: int, wood_type: int) -> StandardMaterial3D:
	var img := _oar_image(seed, wood_type)
	img.generate_mipmaps()
	return _oar_material(img, finish_roughness(type_finish(wood_type) * OAR_FINISH_FACTOR))


static func _oar_image(seed: int, wood_type: int) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed ^ 0x0a75
	var finish := type_finish(wood_type) * OAR_FINISH_FACTOR
	return _grain_image(rng, finish_color(finish), finish)


static func _oar_material(img: Image, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.roughness = roughness
	mat.metallic = 0.0
	return mat


static func type_finish(wood_type: int) -> float:
	return WOOD_TYPE_FINISH[clampi(wood_type, 0, WOOD_TYPE_FINISH.size() - 1)]


static func type_name(wood_type: int) -> String:
	return ShipLook.wood_type_name(wood_type)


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
	var grain := _fibre_noise(rng, w, h, false)
	# Broad blotches: weathering on light wood, worn tar on dark
	var blotch := _blotch_noise(rng, w, h)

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


## Seamless fibre noise stretched `stretch` times along X (along_x) or Y; values 0..1 in the red channel.
static func _fibre_noise(rng: RandomNumberGenerator, w: int, h: int, along_x: bool, stretch: int = 8) -> Image:
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.09
	noise.fractal_octaves = 3
	var img := noise.get_seamless_image(w / stretch if along_x else w, h if along_x else h / stretch)
	img.convert(Image.FORMAT_L8)
	img.resize(w, h, Image.INTERPOLATE_CUBIC)
	return img


static func _blotch_noise(rng: RandomNumberGenerator, w: int, h: int) -> Image:
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 0.02
	var img := noise.get_seamless_image(maxi(8, w / 4), maxi(8, h / 4))
	img.convert(Image.FORMAT_L8)
	img.resize(w, h, Image.INTERPOLATE_BILINEAR)
	return img


## { "albedo", "normal" } for the deck: boards_across broad boards over the beam (V), DECK_SPACINGS rib
## spacings along the ship (U) with a rib top across the deck at each whole U and boards ending on it.
static func _deck_images(rng: RandomNumberGenerator, base: Color, finish: float, boards_across: int) -> Dictionary:
	var w := DECK_SPACINGS * DECK_PX_PER_SPACING
	var h := DECK_HEIGHT_PX
	var grain := _fibre_noise(rng, w, h, true)
	var blotch := _blotch_noise(rng, w, h)

	# Board edges across the beam, slightly uneven widths
	var edges: Array[float] = [0.0]
	var total := 0.0
	var widths: Array[float] = []
	for _b in boards_across:
		var bw := rng.randf_range(0.8, 1.2)
		widths.append(bw)
		total += bw
	for bw in widths:
		edges.append(edges[edges.size() - 1] + bw / total * h)
	# Per board cell (spacing, board): tone, grain offset, knot
	var cells: Array = []
	for i in DECK_SPACINGS:
		var row: Array = []
		for j in boards_across:
			var tone := 1.0 + rng.randf_range(-PLANK_TONE_JITTER, PLANK_TONE_JITTER) * 1.3
			var warm := rng.randf_range(-0.04, 0.04)
			var knot := Vector3(-1000, 0, 0)
			if rng.randf() < 0.3:
				knot = Vector3(rng.randf_range(0.2, 0.8) * DECK_PX_PER_SPACING, rng.randf_range(edges[j] + 3, edges[j + 1] - 3), rng.randf_range(1.5, 2.6))
			row.append([tone, warm, rng.randi_range(0, h - 1), knot])
		cells.append(row)
	var rib_tone := Color(base.r * 0.8, base.g * 0.76, base.b * 0.72)
	var rib_half := DECK_RIB_WIDTH * DECK_PX_PER_SPACING * 0.5

	var albedo := Image.create(w, h, false, Image.FORMAT_RGB8)
	var height := Image.create(w, h, false, Image.FORMAT_L8)
	var grain_sign := -1.0 if finish < 0.7 else 1.0
	var board := 0
	for y in h:
		while board < boards_across - 1 and float(y) + 0.5 >= edges[board + 1]:
			board += 1
		var edge_dist := minf(float(y) + 0.5 - edges[board], edges[board + 1] - float(y) - 0.5)
		var board_seam := SEAM_DARKEN * 1.3 * (1.0 - smoothstep(0.0, 1.6, edge_dist))
		for x in w:
			var spacing := x / DECK_PX_PER_SPACING
			var lx := float(x % DECK_PX_PER_SPACING) + 0.5
			var rib_dist := minf(lx, DECK_PX_PER_SPACING - lx)
			var b := blotch.get_pixel(x, y).r - 0.5
			var col: Color
			var shade: float
			var groove := 0.0
			var g := 0.0
			if rib_dist < rib_half:
				# Rib top: grain runs across the deck, along the rib
				g = grain.get_pixel(y % w, x % h).r - 0.5
				col = rib_tone
				shade = 1.0 + grain_sign * g * GRAIN_STRENGTH + b * 0.15
				groove = 0.15
			else:
				var cell: Array = cells[spacing][board]
				var tone: float = cell[0]
				var warm: float = cell[1]
				col = Color(base.r * tone * (1.0 + warm), base.g * tone, base.b * tone * (1.0 - warm))
				g = grain.get_pixel(x, (y + int(cell[2])) % h).r - 0.5
				shade = 1.0 + grain_sign * g * GRAIN_STRENGTH * 2.0 + b * 0.18
				# Gap where the board ends against the rib
				var end_gap := 1.0 - smoothstep(0.0, 1.5, rib_dist - rib_half)
				groove = maxf(board_seam, BUTT_DARKEN * end_gap)
				var knot: Vector3 = cell[3]
				var kdx := (float(x % DECK_PX_PER_SPACING) - knot.x) / (knot.z * 2.6)
				var kdy := (float(y) - knot.y) / knot.z
				var kd := kdx * kdx + kdy * kdy
				if kd < 1.0:
					shade *= lerpf(0.55, 1.0, kd)
			shade *= 1.0 - groove
			albedo.set_pixel(x, y, Color(col.r * shade, col.g * shade, col.b * shade))
			height.set_pixel(x, y, Color(0.5 + g * 0.3 - groove, 0, 0))
	height.convert(Image.FORMAT_RGB8)
	height.bump_map_to_normal_map(2.0)
	return {"albedo": albedo, "normal": height}


## Plain grain, no planks: fibres along Y.
static func _grain_image(rng: RandomNumberGenerator, base: Color, finish: float) -> Image:
	var w := OAR_WIDTH_PX
	var h := OAR_HEIGHT_PX
	var grain := _fibre_noise(rng, w, h, false)
	var blotch := _blotch_noise(rng, w, h)
	var grain_sign := -1.0 if finish < 0.7 else 1.0
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in h:
		for x in w:
			var g := grain.get_pixel(x, y).r - 0.5
			var b := blotch.get_pixel(x, y).r - 0.5
			var shade := 1.0 + grain_sign * g * GRAIN_STRENGTH * 2.0 + b * 0.15
			img.set_pixel(x, y, Color(base.r * shade, base.g * shade, base.b * shade))
	return img
