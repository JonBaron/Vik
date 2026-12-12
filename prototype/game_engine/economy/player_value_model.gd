extends RefCounted
class_name PlayerValueModel
## Subjective value of resources per player. Abundance = low value (want to sell), scarcity = high value (want to buy).
## The reference price is the public market price. Other players' stores are not read.

const ResourceValues = preload("res://game_engine/economy/resource_values.gd")
const ResourceConstants = preload("res://game_engine/economy/resource_constants.gd")
const Resources = preload("res://game_engine/economy/resources.gd")

## Reference amount: at this level, subjective value = the public price.
const REFERENCE_AMOUNT := 10
## Clamp factor to avoid extreme valuations.
const MIN_FACTOR := 0.2
const MAX_FACTOR := 3.0


## Returns scarcity factor: >1 when player has little, <1 when player has much.
static func _scarcity_factor(actual: int) -> float:
	var diff: float = REFERENCE_AMOUNT - actual
	var denom: float = maxf(actual + 1.0, 1.0)
	var factor: float = 1.0 + diff / denom
	return clampf(factor, MIN_FACTOR, MAX_FACTOR)


## Subjective value per unit from player's perspective.
## High when scarce (want to buy), low when abundant (want to sell).
static func get_subjective_value(player_id: String, resource_id: String) -> float:
	var price: int = Market.public_price(resource_id)
	if price <= 0:
		return 0.0
	var actual: int = GameState.get_player_resource(player_id, resource_id)
	return float(price) * _scarcity_factor(actual)


## Value when selling: lower when player has surplus.
static func get_sell_value(player_id: String, resource_id: String) -> float:
	return get_subjective_value(player_id, resource_id)


## Value when buying: higher when player has shortage.
static func get_buy_value(player_id: String, resource_id: String) -> float:
	return get_subjective_value(player_id, resource_id)


## Returns resource ID with lowest sell value (player most wants to sell).
## Excludes food, honor (prestige), and any in exclude_ids. Returns empty string if none.
static func get_best_to_sell(player_id: String, min_amount: int = 1, exclude_ids: Array = []) -> String:
	var tradeable: Array = ResourceValues.get_tradeable_resources()
	var best_rid: String = ""
	var best_value: float = INF
	for rid in tradeable:
		if rid in ResourceConstants.FOOD_IDS or rid in exclude_ids:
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
## Excludes food and honor. Returns empty string if none needed.
static func get_best_to_buy(player_id: String, exclude_ids: Array = []) -> String:
	var tradeable: Array = ResourceValues.get_tradeable_resources()
	var best_rid: String = ""
	var best_value: float = -INF
	for rid in tradeable:
		if rid in ResourceConstants.FOOD_IDS or rid in exclude_ids:
			continue
		var v: float = get_buy_value(player_id, rid)
		if v > best_value:
			best_value = v
			best_rid = rid
	return best_rid


## Returns relative commodity values for logging, not currency.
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
		parts.append("%s:%d@%.1f" % [name, amt, v])
	if parts.is_empty():
		return "tomt"
	return ", ".join(parts)
