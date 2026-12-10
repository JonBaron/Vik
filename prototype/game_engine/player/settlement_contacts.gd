class_name SettlementContacts
extends RefCounted
## Called only after the movement/arrival system validates an actual visit.
## Contact exchanges home locations, not terrain, resources or other private state.
static func meet(visitor: Player, visitor_home: Vector2i, host: Player, host_home: Vector2i, tick: int) -> bool:
	if visitor == null or host == null or visitor.id == host.id or visitor.id.is_empty() or host.id.is_empty():
		return false
	if visitor_home.x < 0 or visitor_home.y < 0 or host_home.x < 0 or host_home.y < 0 or tick < 0:
		return false
	var visitor_new := visitor.exploration.record_contact(host.id, host_home, tick)
	var host_new := host.exploration.record_contact(visitor.id, visitor_home, tick)
	return visitor_new or host_new
