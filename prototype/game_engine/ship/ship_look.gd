class_name ShipLook
extends RefCounted
## Everything needed to rebuild a ship's appearance exactly: kept on ShipUnit and in the save game.
## Colors are indices into ShipMaterials.TOP_STRAKE_COLORS; -1 = default.

## Wood finish types, 0 = light varnished pine … WOOD_TYPE_COUNT - 1 = black tar
## (visuals: ShipWoodTextureGenerator.WOOD_TYPES). Weights: mostly oiled or weathered brown.
const WOOD_TYPE_COUNT: int = 9
const WOOD_TYPE_WEIGHTS: Array[float] = [6.0, 8.0, 12.0, 16.0, 16.0, 14.0, 12.0, 9.0, 7.0]
## Chance that a ship follows its owner's preferred finish (give or take one type).
const PREFERRED_WOOD_CHANCE: float = 0.75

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


## New look with a fresh plank seed; wood type near preferred_wood_type when given (>= 0).
static func create_random(preferred_wood_type: int = -1) -> ShipLook:
	var look := ShipLook.new()
	look.wood_seed = randi() & 0x7fffffff
	look.wood_type = random_wood_type(preferred_wood_type)
	return look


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
	return look
