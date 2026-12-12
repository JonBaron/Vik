class_name PlayerPaintIdentity
extends RefCounted
## Stable A/B paint indices per society (#218). Indices are into the shared 12-color palette
## (ShipLook.PAINT_COLOR_COUNT). No game RNG; hashing is visual-only.


## Deterministic A/B from player id and UI color_index. A prefers color_index; B differs.
static func pair_for(player_id: String, color_index: int) -> Vector2i:
	var n: int = ShipLook.PAINT_COLOR_COUNT
	var a: int = posmod(color_index, n)
	var h: int = hash([player_id, "paint_b", a])
	var b: int = posmod(h, n)
	if b == a:
		b = posmod(a + 1 + posmod(h >> 8, n - 1), n)
	return Vector2i(a, b)


## Fill missing or invalid A/B from existing ship prefs / color_index. Does not touch ShipLook.
static func ensure(player: Player) -> void:
	if player == null:
		return
	var n: int = ShipLook.PAINT_COLOR_COUNT
	var a_ok := player.paint_color_a >= 0 and player.paint_color_a < n
	var b_ok := player.paint_color_b >= 0 and player.paint_color_b < n and player.paint_color_b != player.paint_color_a
	if a_ok and b_ok:
		return
	if not a_ok:
		if player.top_strake_color >= 0 and player.top_strake_color < n:
			player.paint_color_a = player.top_strake_color
		else:
			player.paint_color_a = posmod(player.color_index, n)
	if not b_ok:
		if player.stem_ornament_color >= 0 and player.stem_ornament_color < n \
				and player.stem_ornament_color != player.paint_color_a:
			player.paint_color_b = player.stem_ornament_color
		else:
			player.paint_color_b = pair_for(player.id, player.paint_color_a).y
	_sync_legacy_prefs(player)


## New-game profile: A/B from id + color_index; legacy ship prefs follow A/B.
static func assign_new(player: Player) -> void:
	if player == null:
		return
	var pair := pair_for(player.id, player.color_index)
	player.paint_color_a = pair.x
	player.paint_color_b = pair.y
	_sync_legacy_prefs(player)


static func _sync_legacy_prefs(player: Player) -> void:
	player.top_strake_color = player.paint_color_a
	player.stem_ornament_color = player.paint_color_b
	player.sail_color_1 = player.paint_color_a
	player.sail_color_2 = player.paint_color_b


## Extra accent index excluding A/B, stable for a given seed.
static func accent(seed: int, paint_a: int, paint_b: int) -> int:
	var n: int = ShipLook.PAINT_COLOR_COUNT
	var c: int = posmod(hash([seed, "accent", paint_a, paint_b]), n)
	if c == paint_a or c == paint_b:
		c = posmod(c + 1, n)
	if c == paint_a or c == paint_b:
		c = posmod(c + 1, n)
	return c
