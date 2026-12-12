class_name BuildingPaint
extends RefCounted
## Maps a player's A/B paint indices to muted building board/trim colors (#218).
## Rendering-only; engine keeps palette indices.


## Overrides for BuildingGenerator.params: board_color (A) and optional door accent (B).
static func overrides_for(player: Player, building_seed: int = 0) -> Dictionary:
	if player == null:
		return {}
	PlayerPaintIdentity.ensure(player)
	var n: int = ShipMaterials.TOP_STRAKE_COLORS.size()
	var a: int = posmod(player.paint_color_a, n)
	var b: int = posmod(player.paint_color_b, n)
	var board: Color = ShipMaterials.muted_paint_color(a)
	var trim: Color = ShipMaterials.muted_paint_color(b)
	# Longhouses get a third accent on some seeds; keep wood dominant via muted tones.
	if posmod(hash([building_seed, "third"]), 3) == 0:
		var c: int = PlayerPaintIdentity.accent(building_seed, a, b)
		trim = ShipMaterials.muted_paint_color(c).lerp(trim, 0.55)
	return {"board_color": board, "trim_color": trim}
