class_name AiFishing
extends RefCounted
## AI decisions for fishing voyages: when a ship goes fishing, and where. Pure functions on known data.


## Task for a ship setting out: fish while food is short. Rowboats prefer fishing even with a
## small surplus; sailships trade/explore once food is covered (#119).
static func choose_task(food: int, families: int, fishing_catch_per_year: int,
		is_rowboat: bool = false) -> String:
	var yearly_need := maxi(families, 0) * SettlementEconomy.FOOD_PER_FAMILY_PER_YEAR
	if food + fishing_catch_per_year < yearly_need:
		return ShipUnit.TASK_FISH
	if is_rowboat and food < yearly_need * 2:
		return ShipUnit.TASK_FISH
	return ShipUnit.TASK_TRADE


## Fishing ground: the known water tile nearest the ship (by sailing) that lies between
## FishingRules.MIN_DISTANCE and MAX_DISTANCE from home, preferring open sea to coast.
## Keeps `previous` while it is still a valid free ground. INVALID when none is known.
static func choose_ground(knowledge: ExplorationKnowledge, start: Vector2i, home: Vector2i, occupied: Array,
		previous: Vector2i = ExplorationNavigation.INVALID) -> Vector2i:
	if previous != ExplorationNavigation.INVALID and _is_ground(knowledge, previous, home) and (previous == start or previous not in occupied):
		return previous
	if not ExplorationNavigation.is_water(knowledge, start):
		return ExplorationNavigation.INVALID
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	var cursor := 0
	var coast := ExplorationNavigation.INVALID
	while cursor < queue.size():
		var pos := queue[cursor]
		cursor += 1
		if _is_ground(knowledge, pos, home) and (pos == start or pos not in occupied):
			if knowledge.terrain_at(pos) == "deep_sea":
				return pos
			if coast == ExplorationNavigation.INVALID:
				coast = pos
		for direction in ExplorationNavigation.DIRECTIONS:
			var next: Vector2i = pos + direction
			if seen.has(next) or not ExplorationNavigation.is_water(knowledge, next):
				continue
			seen[next] = true
			queue.append(next)
	return coast


static func _is_ground(knowledge: ExplorationKnowledge, pos: Vector2i, home: Vector2i) -> bool:
	var d := Vector2(pos - home).length()
	return ExplorationNavigation.is_water(knowledge, pos) and d >= FishingRules.MIN_DISTANCE and d <= FishingRules.MAX_DISTANCE
