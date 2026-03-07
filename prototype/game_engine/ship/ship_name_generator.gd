extends RefCounted
class_name ShipNameGenerator
## Generates unique Norse ship names from a predefined list (no file I/O).

# Norrøne skipsnavn fra vikingtiden - historiske og rekonstruerte
const NAMES: PackedStringArray = [
	"Ormen Lange",
	"Ormen Korte",
	"Traninn",
	"Visundr",
	"Ulfr",
	"Drekar",
	"Hrafn",
	"Bison",
	"Mariasúðin",
	"Járnbarði",
	"Eikinn",
	"Skiðblaðnir",
	"Naglfar",
	"Hringhorni",
	"Ellidí",
	"Bósa",
	"Knǫrr",
	"Leiðangr",
	"Snarfari",
	"Hávari",
	"Sjóvargr",
	"Brimgandr",
	"Ægir",
	"Rán",
	"Fjǫrðungr",
	"Svanhildr",
	"Gullveig",
	"Sleipnir",
	"Fenrir",
	"Fáfnir",
	"Níðhǫggr",
	"Jǫrmungandr",
	"Huginn",
	"Muninn",
	"Geri",
	"Freki",
	"Hildisvíni",
	"Gullinbursti",
	"Tanngrisnir",
	"Tanngnjóstr",
	"Blikjandaból",
	"Náttfari",
	"Dagfari",
	"Sólveiðr",
	"Mánafǫr",
	"Stormr",
	"Byrr",
	"Róa",
	"Hvítr",
	"Svartr",
	"Rauðr",
	"Grár",
	"Blár",
	"Grœnn",
	"Gullr",
	"Silfr",
	"Eldinn",
	"Ísinn",
	"Þórr",
	"Óðinn",
	"Freyr",
	"Freyja",
	"Týr",
	"Heimdallr",
	"Baldr",
	"Hǫðr",
	"Víðarr",
	"Váli",
	"Bragi",
	"Iðunn",
	"Gefjun",
	"Skaði",
	"Njǫrðr",
	"Sigurðr",
	"Ragnarr",
	"Bjǫrn",
	"Eiríkr",
	"Haraldr",
	"Óláfr",
	"Knútr",
	"Sveinn",
	"Magnús",
	"Hákon",
	"Ingvarr",
	"Ivarr",
	"Leifr",
	"Þorfinnr",
	"Guðrøðr",
	"Ásmundr",
	"Ketill",
	"Steinr",
	"Hǫrðr",
	"Finnr",
	"Auðunn",
	"Gizurr",
	"Þórðr",
	"Einarr",
	"Arnórr"
]

static var _used_names: Array = []


## Get a suggested name for pre-fill (e.g. in naust UI). Does not consume the name.
static func get_suggested_name() -> String:
	var available: PackedStringArray = PackedStringArray()
	for n in NAMES:
		if n not in _used_names:
			available.append(n)
	if available.is_empty():
		return "Skip_%d" % randi()
	return available[randi() % available.size()]


## Register a name as used (when ship is built with custom/suggested name from pool).
static func use_name(name: String) -> void:
	var n = name.strip_edges()
	if n.is_empty():
		return
	if n in NAMES and n not in _used_names:
		_used_names.append(n)


## Get a random unique ship name
static func get_unique_name() -> String:
	# If all names are used, reset
	if _used_names.size() >= NAMES.size():
		_used_names.clear()

	var available: PackedStringArray = PackedStringArray()
	for n in NAMES:
		if n not in _used_names:
			available.append(n)

	if available.is_empty():
		return "Skip_%d" % randi()

	var name = available[randi() % available.size()]
	_used_names.append(name)
	return name


## Reset the used names list (e.g., for a new game)
static func reset() -> void:
	_used_names.clear()


## Get the number of available names
static func get_available_count() -> int:
	return NAMES.size() - _used_names.size()
