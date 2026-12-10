class_name ShipLook
extends RefCounted
## Everything needed to rebuild a ship's appearance exactly: kept on ShipUnit and in the save game.
## Colors are indices into ShipMaterials.TOP_STRAKE_COLORS; -1 = default.

## Wood finish types, 0 = light varnished pine … WOOD_TYPE_COUNT - 1 = black tar
## (visuals: ShipWoodTextureGenerator.WOOD_TYPES). Weights: mostly oiled or weathered brown.
const WOOD_TYPE_COUNT: int = 9
const WOOD_TYPE_WEIGHTS: Array[float] = [6.0, 8.0, 12.0, 16.0, 16.0, 14.0, 12.0, 9.0, 7.0]
const WOOD_TYPE_NAMES: Array[String] = [
	"Lys lakkert furu", "Lakkert furu", "Gyllen oljet", "Oljet brun", "Værbitt brun",
	"Mørk brun", "Tjærebrun", "Mørk tjære", "Svart tjære",
]
## Chance that a ship follows its owner's preferred finish (give or take one type).
const PREFERRED_WOOD_CHANCE: float = 0.75

## Paint palette size (ShipMaterials.TOP_STRAKE_COLORS).
const PAINT_COLOR_COUNT: int = 12
## Stripe accents that stand out on a painted strake, most used first: cream, gold, orange, black, red.
const STRIPE_ACCENTS: Array[int] = [0, 0, 0, 1, 1, 3, 10, 10, 4, 2]
## Top strake band layouts, sheer (top) to bottom: M = main color, filling what is left; T = thin; K = thick.
## The first entry is plain paint.
const STRIPE_LAYOUTS: Array[String] = ["M", "TMT", "MT", "TM", "TKM", "MKT", "TMKT", "MTKT", "KTM", "TMTKT"]
const STRIPE_THIN: Vector2 = Vector2(0.07, 0.12)
const STRIPE_THICK: Vector2 = Vector2(0.18, 0.28)

## Plank layout seed (grain, joints, knots): unique per ship.
var wood_seed: int = 0
var wood_type: int = 0
## Bow/stern ornament seed; -1 = standard shape by ship size.
var stem_ornament_seed: int = -1
var top_strake_color: int = -1
var stem_ornament_color: int = -1
var flag_color: int = -1
var sail_color_1: int = -1
var sail_color_2: int = -1
## Top strake bands from the sheer down: [color index, width] with widths summing to 1.
## Empty = plain top_strake_color.
var top_strake_stripes: Array = []


## New look with a fresh plank seed; wood type near preferred_wood_type when given (>= 0).
static func create_random(preferred_wood_type: int = -1) -> ShipLook:
	var look := ShipLook.new()
	look.wood_seed = randi() & 0x7fffffff
	look.wood_type = random_wood_type(preferred_wood_type)
	return look


static func wood_type_name(wood_type: int) -> String:
	return WOOD_TYPE_NAMES[clampi(wood_type, 0, WOOD_TYPE_NAMES.size() - 1)]


## Random bands around main_color: a layout from STRIPE_LAYOUTS, one or two accent colors, no two
## neighbouring bands alike.
static func random_stripes(main_color: int) -> Array:
	var layout: String = STRIPE_LAYOUTS[randi() % STRIPE_LAYOUTS.size()]
	if layout == "M":
		return []
	var accents: Array[int] = []
	for _i in 2:
		var a: int = STRIPE_ACCENTS[randi() % STRIPE_ACCENTS.size()]
		var tries := 0
		while (a == main_color or a in accents) and tries < 20:
			a = randi() % PAINT_COLOR_COUNT
			tries += 1
		accents.append(a)
	var bands: Array = []
	var used := 0.0
	var prev := -1
	var next_accent := 0
	for ch in layout:
		var color := main_color
		var width := 0.0
		if ch != "M":
			var range_w: Vector2 = STRIPE_THIN if ch == "T" else STRIPE_THICK
			width = randf_range(range_w.x, range_w.y)
			color = accents[next_accent]
			# A second accent sometimes, never next to the same color
			if color == prev or randf() < 0.35:
				next_accent = 1 - next_accent
				color = accents[next_accent]
		bands.append([color, width])
		used += width
		prev = color
	for band in bands:
		if band[0] == main_color and band[1] == 0.0:
			band[1] = maxf(0.2, 1.0 - used)
	var total := 0.0
	for band in bands:
		total += band[1]
	for band in bands:
		band[1] = band[1] / total
	return bands


static func random_wood_type(preferred: int = -1) -> int:
	if preferred >= 0 and randf() < PREFERRED_WOOD_CHANCE:
		return clampi(preferred + randi_range(-1, 1), 0, WOOD_TYPE_COUNT - 1)
	var total := 0.0
	for w in WOOD_TYPE_WEIGHTS:
		total += w
	var r := randf() * total
	for i in WOOD_TYPE_COUNT:
		r -= WOOD_TYPE_WEIGHTS[i]
		if r <= 0.0:
			return i
	return WOOD_TYPE_COUNT - 1


func to_dict() -> Dictionary:
	return {
		"wood_seed": wood_seed, "wood_type": wood_type, "stem_ornament_seed": stem_ornament_seed,
		"top_strake_color": top_strake_color, "stem_ornament_color": stem_ornament_color,
		"flag_color": flag_color, "sail_color_1": sail_color_1, "sail_color_2": sail_color_2,
		"top_strake_stripes": top_strake_stripes.duplicate(true),
	}


static func from_dict(d: Dictionary) -> ShipLook:
	var look := ShipLook.new()
	look.wood_seed = int(d.get("wood_seed", 0))
	look.wood_type = clampi(int(d.get("wood_type", 0)), 0, WOOD_TYPE_COUNT - 1)
	look.stem_ornament_seed = int(d.get("stem_ornament_seed", -1))
	look.top_strake_color = int(d.get("top_strake_color", -1))
	look.stem_ornament_color = int(d.get("stem_ornament_color", -1))
	look.flag_color = int(d.get("flag_color", -1))
	look.sail_color_1 = int(d.get("sail_color_1", -1))
	look.sail_color_2 = int(d.get("sail_color_2", -1))
	for band in d.get("top_strake_stripes", []):
		if band is Array and band.size() >= 2:
			look.top_strake_stripes.append([int(band[0]), float(band[1])])
	return look
