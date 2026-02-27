extends RefCounted
class_name CaptainNameGenerator
## Generates captain names inspired by North-European naming traditions around year ~700.

# Fornavn commonly seen in Norse / Anglo-Saxon / North Sea cultural sphere in early medieval period.
const GIVEN_NAMES: PackedStringArray = [
	"Alf",
	"Arne",
	"Asbjorn",
	"Asgeir",
	"Askell",
	"Audun",
	"Bjorn",
	"Dag",
	"Egil",
	"Einar",
	"Erik",
	"Finn",
	"Frode",
	"Geir",
	"Gunnar",
	"Halfdan",
	"Hallvard",
	"Harald",
	"Hakon",
	"Hemming",
	"Ivar",
	"Ketil",
	"Kjell",
	"Knut",
	"Leif",
	"Olav",
	"Orm",
	"Ragnvald",
	"Roar",
	"Sigurd",
	"Snorre",
	"Stein",
	"Styrbjorn",
	"Sven",
	"Thorbjorn",
	"Thorfinn",
	"Thorstein",
	"Toke",
	"Trygve",
	"Ulf",
	"Vidar"
]

# Patronym endings to build period-appropriate captain names (e.g., "Egil Halfdansson").
const PATRONYM_BASE: PackedStringArray = [
	"Alf",
	"Arne",
	"Aslak",
	"Bjarne",
	"Dag",
	"Eirik",
	"Finn",
	"Geir",
	"Gunnar",
	"Halfdan",
	"Haldor",
	"Harald",
	"Hjalmar",
	"Ivar",
	"Knut",
	"Leif",
	"Olav",
	"Ragnvald",
	"Sigurd",
	"Stein",
	"Sven",
	"Tor",
	"Ulf"
]

static func generate_name() -> String:
	if GIVEN_NAMES.is_empty() or PATRONYM_BASE.is_empty():
		return "Ukjent kaptein"
	var given: String = GIVEN_NAMES[randi() % GIVEN_NAMES.size()]
	var parent: String = PATRONYM_BASE[randi() % PATRONYM_BASE.size()]
	return "%s %sson" % [given, parent]

