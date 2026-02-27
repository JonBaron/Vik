extends RefCounted
class_name JarlNameGenerator
## Generates Jarl names inspired by North-European naming traditions around year ~700.

const JARL_NAMES: PackedStringArray = [
	"Harald",
	"Halfdan",
	"Hakon",
	"Olav",
	"Ragnvald",
	"Sigurd",
	"Eirik",
	"Bjorn",
	"Ivar",
	"Knut",
	"Geir",
	"Trygve",
	"Ulf",
	"Arne",
	"Thorbjorn",
	"Thorfinn",
	"Gunnar",
	"Leif",
	"Audun",
	"Ketil"
]

static var _used_names: Array = []


static func get_unique_name() -> String:
	if _used_names.size() >= JARL_NAMES.size():
		_used_names.clear()
	var available: PackedStringArray = PackedStringArray()
	for name in JARL_NAMES:
		if name not in _used_names:
			available.append(name)
	if available.is_empty():
		return "Jarl_%d" % randi()
	var chosen: String = available[randi() % available.size()]
	_used_names.append(chosen)
	return chosen


static func reset() -> void:
	_used_names.clear()
