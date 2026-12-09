class_name HumanBodyParams
extends RefCounted
## Appearance of one procedurally modelled person. Men, women and children are all
## the same base body morphed by femininity / maturity / build, dressed in Norse clothing.

enum Outfit { TUNIC, DRESS }
enum Hair { BALD, SHORT, LONG, BRAID, BUN, SCARF, CAP }
enum Beard { NONE, SHORT, LONG }

const SKIN_TONES: Array[Color] = [
	Color("#eccbb2"), Color("#e4bd9f"), Color("#dbb08e"), Color("#d1a181"), Color("#c69373"),
]
const HAIR_COLORS: Array[Color] = [
	Color("#d9b56c"), Color("#c19a5b"), Color("#8f5d33"), Color("#663f24"),
	Color("#3a271b"), Color("#a24c24"), Color("#bf6a30"),
]
const GREY_HAIR: Array[Color] = [Color("#a9a49b"), Color("#cfcac1"), Color("#8e8a83")]
## Wool dyed with plants available in the north (madder, woad, weld) plus undyed wool.
const CLOTH_COLORS: Array[Color] = [
	Color("#d8cdb4"), Color("#8e887d"), Color("#6c503a"), Color("#4b3727"),
	Color("#9c3b2c"), Color("#3d5b86"), Color("#2e4064"), Color("#c6a449"),
	Color("#56713f"), Color("#a65a30"),
]
const TROUSER_COLORS: Array[Color] = [
	Color("#7d776c"), Color("#5c4a3a"), Color("#3f3a35"), Color("#bfb59c"), Color("#34405a"),
]
const WRAP_COLORS: Array[Color] = [
	Color("#d8cdb4"), Color("#8e887d"), Color("#6c503a"), Color("#9c3b2c"), Color("#3d5b86"),
]
const LEATHER_COLORS: Array[Color] = [Color("#4a3020"), Color("#5c3b24"), Color("#3a2618")]
const BROOCH_COLOR: Color = Color("#c9a040")

var height: float = 1.75
var femininity: float = 0.0   ## 0 male … 1 female
var maturity: float = 1.0     ## 0 toddler … 1 adult
var build: float = 0.5        ## 0 slim … 1 stout
var skin_color: Color = SKIN_TONES[1]
var hair_color: Color = HAIR_COLORS[0]
var hair_style: int = Hair.SHORT
var beard_style: int = Beard.NONE
var outfit: int = Outfit.TUNIC
var main_color: Color = CLOTH_COLORS[4]    ## tunic, or apron dress
var under_color: Color = CLOTH_COLORS[0]   ## dress under the apron dress; sleeves for DRESS
var trim_color: Color = CLOTH_COLORS[7]
var has_trim: bool = false
var trouser_color: Color = TROUSER_COLORS[0]
var wrap_color: Color = WRAP_COLORS[0]     ## leg wraps (vindingr), or hose under a dress
var has_wraps: bool = true
var shoe_color: Color = LEATHER_COLORS[0]
var belt_color: Color = LEATHER_COLORS[2]
var headwear_color: Color = CLOTH_COLORS[0]
var hem: float = 0.7                       ## tunic hem: 0 at crotch … 1 at knee


## kind: "man", "woman", "boy", "girl", "toddler", "elder_man", "elder_woman", or "crew"
## (mostly men; the women wear tunics and trousers like the rest of the crew).
static func random(rng: RandomNumberGenerator, kind: String) -> HumanBodyParams:
	var crew := kind == "crew"
	if crew:
		kind = "woman" if rng.randf() < 0.12 else "man"
	var p := HumanBodyParams.new()
	var female := kind in ["woman", "girl", "elder_woman"]
	var elder := kind.begins_with("elder")
	p.femininity = clampf((0.9 if female else 0.08) + rng.randf_range(-0.08, 0.1), 0.0, 1.0)
	match kind:
		"boy", "girl":
			p.maturity = rng.randf_range(0.4, 0.75)
		"toddler":
			p.maturity = rng.randf_range(0.0, 0.2)
			p.femininity = rng.randf_range(0.3, 0.6)
		_:
			p.maturity = 1.0
	var adult_h := rng.randf_range(1.56, 1.70) if female else rng.randf_range(1.66, 1.86)
	if elder:
		adult_h -= 0.04
	p.height = lerpf(0.82, adult_h, pow(p.maturity, 0.85))
	p.build = clampf(rng.randf_range(0.15, 0.75) + (0.15 if elder else 0.0), 0.0, 1.0)
	p.skin_color = SKIN_TONES[rng.randi() % SKIN_TONES.size()]
	p.hair_color = GREY_HAIR[rng.randi() % GREY_HAIR.size()] if elder \
		else HAIR_COLORS[rng.randi() % HAIR_COLORS.size()]

	p.outfit = Outfit.DRESS if female and not crew else Outfit.TUNIC
	p.main_color = _pick(rng, CLOTH_COLORS)
	p.under_color = _pick_other(rng, CLOTH_COLORS, p.main_color)
	p.trim_color = _pick_other(rng, CLOTH_COLORS, p.main_color)
	p.has_trim = rng.randf() < 0.55
	p.trouser_color = _pick(rng, TROUSER_COLORS)
	p.wrap_color = _pick(rng, WRAP_COLORS)
	p.has_wraps = rng.randf() < 0.7
	p.shoe_color = _pick(rng, LEATHER_COLORS)
	p.belt_color = _pick(rng, LEATHER_COLORS).darkened(0.15)
	p.headwear_color = _pick(rng, CLOTH_COLORS)
	p.hem = rng.randf_range(0.45, 0.85)

	if female:
		var styles := [Hair.LONG, Hair.BRAID, Hair.BUN]
		if p.maturity >= 1.0:
			styles.append(Hair.SCARF)
		p.hair_style = styles[rng.randi() % styles.size()]
	elif p.maturity < 0.3:
		p.hair_style = Hair.SHORT
	else:
		var r := rng.randf()
		if elder and r < 0.3:
			p.hair_style = Hair.BALD
		elif r < 0.55:
			p.hair_style = Hair.SHORT
		elif r < 0.8:
			p.hair_style = Hair.LONG
		else:
			p.hair_style = Hair.CAP
		if p.maturity >= 1.0:
			var b := rng.randf()
			p.beard_style = Beard.LONG if b < (0.6 if elder else 0.3) else (Beard.SHORT if b < 0.8 else Beard.NONE)
	return p


static func _pick(rng: RandomNumberGenerator, colors: Array[Color]) -> Color:
	return colors[rng.randi() % colors.size()]


static func _pick_other(rng: RandomNumberGenerator, colors: Array[Color], avoid: Color) -> Color:
	var c := _pick(rng, colors)
	while c == avoid:
		c = _pick(rng, colors)
	return c
