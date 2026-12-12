class_name TradeEvent
extends RefCounted
## A ship offers cargo for the target settlement's most sellable other good.

const TYPE := "Trade"

const Resources = preload("res://game_engine/economy/resources.gd")
const PlayerValueModel = preload("res://game_engine/economy/player_value_model.gd")
const ResourceValues = preload("res://game_engine/economy/resource_values.gd")


static func generate(unit: ShipUnit, target_player_id: String) -> Dictionary:
	var cargo: Dictionary = unit.cargo
	var cargo_resource: String = ""
	var cargo_amount: int = 0
	for rid in cargo:
		if cargo[rid] > 0 and ResourceValues.is_tradeable(rid):
			cargo_resource = rid
			cargo_amount = cargo[rid]
			break
	if cargo_resource.is_empty() or cargo_amount <= 0:
		return {}
	var want_resource: String = PlayerValueModel.get_best_to_sell(target_player_id, 2, [cargo_resource])
	if want_resource.is_empty():
		return {}
	var target_has: int = GameState.get_player_resource(target_player_id, want_resource)
	# Relative commodity values determine an offer, never a currency payment.
	var offered_value: int = ResourceValues.get_base_silver_value(cargo_resource)
	var wanted_value: int = ResourceValues.get_base_silver_value(want_resource)
	var want_amount: int = mini(maxi(1, target_has / 2), unit.cargo_capacity - unit.cargo_total() + cargo_amount)
	want_amount = mini(want_amount, cargo_amount * offered_value / wanted_value)
	if want_amount <= 0:
		return {}
	cargo_amount = ceili(float(want_amount * wanted_value) / float(offered_value))
	if cargo_amount > int(cargo[cargo_resource]) or unit.cargo_total() - cargo_amount + want_amount > unit.cargo_capacity:
		return {}
	var name_cargo: String = _resource_name(cargo_resource)
	var name_want: String = _resource_name(want_resource)
	var body: String = "Fremmede tilbyr %d %s fra skipet sitt mot %d %s. Vil du bytte?" % [cargo_amount, name_cargo, want_amount, name_want]
	return {
		"type": TYPE,
		"title": "Handel",
		"body": body,
		"data": {
			"cargo_resource": cargo_resource,
			"cargo_amount": cargo_amount,
			"want_resource": want_resource,
			"want_amount": want_amount,
			# Legacy aliases so ai_event_resolver still works
			"resource_from": want_resource,
			"resource_to": cargo_resource,
			"amount": want_amount,
		},
		"target_player_id": target_player_id
	}


static func apply(unit: ShipUnit, choice: String, target_player_id: String, ev: Dictionary) -> void:
	if choice != "yes":
		return
	var data: Dictionary = ev.get("data", {})
	var cargo_res: String = data.get("cargo_resource", "")
	var cargo_amt: int = int(data.get("cargo_amount", 0))
	var want_res: String = data.get("want_resource", "")
	var want_amt: int = int(data.get("want_amount", 0))
	if not ResourceValues.is_tradeable(cargo_res) or not ResourceValues.is_tradeable(want_res):
		return
	if cargo_res == want_res or cargo_amt <= 0 or want_amt <= 0:
		return
	if GameState.get_player(target_player_id) == null or int(unit.cargo.get(cargo_res, 0)) < cargo_amt:
		return
	if GameState.get_player_resource(target_player_id, want_res) < want_amt:
		return
	if unit.cargo_total() - cargo_amt + want_amt > unit.cargo_capacity:
		return
	# All checks precede mutation; partial cargo remains aboard.
	GameState.remove_player_resource(target_player_id, want_res, want_amt)
	GameState.add_player_resource(target_player_id, cargo_res, cargo_amt)
	unit.cargo[cargo_res] -= cargo_amt
	if unit.cargo[cargo_res] == 0:
		unit.cargo.erase(cargo_res)
	unit.add_cargo(want_res, want_amt)
	unit.voyage_traded = true
	ObserverLog.log("    [Handel] skip gir %d %s, tar %d %s" % [cargo_amt, cargo_res, want_amt, want_res])


static func _resource_name(resource_id: String) -> String:
	var rt = Resources.get_by_id(resource_id)
	if rt:
		return rt.name
	return resource_id
