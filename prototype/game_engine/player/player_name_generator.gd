extends RefCounted
class_name PlayerNameGenerator
## Norse names pool for AI chieftains. Shuffled each new game so names are varied.

const NORSE_NAMES: Array[String] = [
	"Ulfr", "Björn", "Gunnar", "Sigurðr", "Hákon", "Leifr", "Ragnarr", "Þórr",
	"Óláfr", "Eiríkr", "Ivarr", "Ketill", "Egill", "Helgi", "Sveinn", "Ásmundr",
	"Flóki", "Hallvarðr", "Rúnólfr", "Skúli", "Þorsteinn", "Víðarr", "Yngvarr", "Álvir",
	"Brandr", "Dagfinnr", "Eindriði", "Fróði", "Grímr", "Hrólfr",
]

var _pool: Array[String] = []


## Shuffle the pool. Call at start of new game.
func shuffle() -> void:
	_pool = NORSE_NAMES.duplicate()
	_pool.shuffle()


## Get next name from pool. Re-shuffles when empty.
func get_next() -> String:
	if _pool.is_empty():
		shuffle()
	return _pool.pop_back()
