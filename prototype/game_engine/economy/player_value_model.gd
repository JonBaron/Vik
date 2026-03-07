extends RefCounted
class_name PlayerValueModel
## Subjective value of resources per player. Abundance = low value (want to sell), scarcity = high value (want to buy).
## Includes global market: when total supply across all players is high, value drops for everyone.

const ResourceValues = preload("res://game_engine/economy/resource_values.gd")
const ResourceConstants = preload("res://game_engine/economy/resource_constants.gd")
const Player = preload("res://game_engine/player/player.gd")
const Resources = preload("res://game_engine/economy/resources.gd")

## Reference amount: at this level, subjective value = base value.
const REFERENCE_AMOUNT := 10
## Clamp factor to avoid extreme valuations.
const MIN_FACTOR := 0.2
const MAX_FACTOR := 3.0
## Global supply: at this per-capita level, market value factor = 1.0. Above = abundance (value drops).
const REFERENCE_GLOBAL_PER_CAPITA := 5.0
## Global abundance factor clamp.
const GLOBAL_FACTOR_MIN := 0.2
const GLOBAL_FACTOR_MAX := 1.0


## Returns scarcity factor: >1 when player has little, <1 when player has much.
static func _scarcity_factor(actual: int) -> float:
	var diff: float = REFERENCE_AMOUNT - actual
	var denom: float = maxf(actual + 1.0, 1.0)
	var factor: float = 1.0 + diff / denom
	return clampf(factor, MIN_FACTOR, MAX_FACTOR)


## Total supply of resource across all players. Used for market-wide abundance.
static func get_global_supply(resource_id: String) -> int:
	var total := 0
	if not GameSession:
		return total
	for p in GameSession.players:
		var pl = p as Player
		if not pl or pl.id.is_empty():
			continue
		total += GameState.get_player_resource(pl.id, resource_id)
	return total


## Total population across all players. Used for per-capita market supply.
static func get_total_population() -> int:
	var total := 0
	if not GameSession:
		return total
	for p in GameSession.players:
		var pl = p as Player
		if not pl or pl.id.is_empty():
			continue
		total += GameState.get_player_langhus_population(pl.id)
	return total


## Returns global abundance factor: <1 when market is flooded, 1 when scarce.
static func _global_abundance_factor(resource_id: String) -> float:
	var total_supply: int = get_global_supply(resource_id)
	var total_pop: int = maxi(1, get_total_population())
	var supply_per_capita: float = float(total_supply) / float(total_pop)
	var factor: float = REFERENCE_GLOBAL_PER_CAPITA / maxf(supply_per_capita + 0.5, 0.5)
	return clampf(factor, GLOBAL_FACTOR_MIN, GLOBAL_FACTOR_MAX)


## Subjective value per unit from player's perspective.
## High when scarce (want to buy), low when abundant (want to sell).
## Includes global market: when total supply is high, value drops for everyone.
static func get_subjective_value(player_id: String, resource_id: String) -> float:
	var base: int = ResourceValues.get_base_silver_value(resource_id)
	if base <= 0:
		return 0.0
	var actual: int = GameState.get_player_resource(player_id, resource_id)
	var factor: float = _scarcity_factor(actual)
	var global_factor: float = _global_abundance_factor(resource_id)
	return base * factor * global_factor


## Value when selling: lower when player has surplus.
static func get_sell_value(player_id: String, resource_id: String) -> float:
	return get_subjective_value(player_id, resource_id)


## Value when buying: higher when player has shortage.
static func get_buy_value(player_id: String, resource_id: String) -> float:
	return get_subjective_value(player_id, resource_id)


## Returns resource ID with lowest sell value (player most wants to sell).
## Excludes crops (food), honor (currency), and any in exclude_ids. Returns empty string if none.
static func get_best_to_sell(player_id: String, min_amount: int = 1, exclude_ids: Array = []) -> String:
	var tradeable: Array = ResourceValues.get_tradeable_resources()
	var best_rid: String = ""
	var best_value: float = INF
	for rid in tradeable:
		if rid == ResourceConstants.Id.CROPS or rid in exclude_ids:
			continue
		var amt: int = GameState.get_player_resource(player_id, rid)
		if amt < min_amount:
			continue
		var v: float = get_sell_value(player_id, rid)
		if v < best_value:
			best_value = v
			best_rid = rid
	return best_rid


## Returns resource ID with highest buy value (player most wants to buy).
## Excludes crops and honor. Returns empty string if none needed.
static func get_best_to_buy(player_id: String, exclude_ids: Array = []) -> String:
	var tradeable: Array = ResourceValues.get_tradeable_resources()
	var best_rid: String = ""
	var best_value: float = -INF
	for rid in tradeable:
		if rid == ResourceConstants.Id.CROPS or rid in exclude_ids:
			continue
		var v: float = get_buy_value(player_id, rid)
		if v > best_value:
			best_value = v
			best_rid = rid
	return best_rid


## Returns formatted string of resource values (ære/stk) for logging. Ære = relative value, not used in trade.
static func format_market_values(player_id: String) -> String:
	var tradeable: Array = ResourceValues.get_tradeable_resources()
	var parts: Array[String] = []
	for rid in tradeable:
		var amt: int = GameState.get_player_resource(player_id, rid)
		if amt <= 0:
			continue
		var v: float = get_subjective_value(player_id, rid)
		var rt = Resources.get_by_id(rid)
		var name: String = rt.name if rt else rid
		parts.append("%s:%d@%.1fæ" % [name, amt, v])
	if parts.is_empty():
		return "tomt"
	return ", ".join(parts)
