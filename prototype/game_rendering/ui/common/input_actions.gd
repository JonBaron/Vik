class_name InputActions
## Central registry for all game keybindings.
## Used by world.gd for input handling and help_dialog.gd for help text generation.
##
## To add a new keybinding:
##   1. Add a constant KEY_* below
##   2. Add a Binding entry in _bindings
##   3. The help dialog updates automatically

# --- Key constants (single source of truth) ---
const KEY_PAUSE := KEY_SPACE
const KEY_NEXT_TURN := KEY_ENTER
const KEY_SAVE := KEY_S  # requires Ctrl
const KEY_LANGHUS := KEY_L
const KEY_NAUST := KEY_N
const KEY_HELP := KEY_F1
const KEY_LOG := KEY_F3
const KEY_FPS := KEY_F4
const KEY_GRID := KEY_T
const KEY_SETTLEMENT := KEY_G
const KEY_SIGN := KEY_K
const KEY_MINIMAP := KEY_M
const KEY_ORBITAL := KEY_O
const KEY_SCREENSHOT := KEY_P
const KEY_CLOSE := KEY_ESCAPE


# --- Help text generation ---

class Binding:
	var key_label: String
	var description: String
	var category: String

	func _init(p_label: String, p_desc: String, p_cat: String) -> void:
		key_label = p_label
		description = p_desc
		category = p_cat


const CAT_CAMERA := "Kamera (verdensutsikt)"
const CAT_SHIP := "Skip (førsteperson)"
const CAT_BUILDINGS := "Bygninger"
const CAT_GAME := "Spill"
const CAT_EVENTS := "Hendelser"
const CAT_VIEW := "Visning"

static var _category_order: Array[String] = [
	CAT_CAMERA, CAT_SHIP, CAT_BUILDINGS, CAT_GAME, CAT_EVENTS, CAT_VIEW
]

static var _bindings: Array[Binding] = [
	# Camera (analog / composite controls)
	Binding.new("W A S D / Piltaster", "Flytt kamera", CAT_CAMERA),
	Binding.new("Q / E", "Roter kamera venstre / høyre", CAT_CAMERA),
	Binding.new("Z / X", "Vipp kamera opp / ned", CAT_CAMERA),
	Binding.new("R / F", "Zoom inn / ut", CAT_CAMERA),
	Binding.new("Musehjul", "Zoom inn / ut", CAT_CAMERA),
	Binding.new("Høyre/midtre mus", "Roter kamera", CAT_CAMERA),
	Binding.new("Shift / Ctrl", "Fly opp / ned og land (førsteperson på land)", CAT_CAMERA),
	Binding.new("O", "Bytt mellom førsteperson og oversiktskamera", CAT_CAMERA),
	Binding.new("1–9, 0", "Fly til og følg skip 1–10 fra fugleperspektiv", CAT_CAMERA),
	Binding.new("Samme tall igjen", "Gå om bord (førsteperson) på skipet som følges", CAT_CAMERA),
	Binding.new("Esc / WASD", "Slutt å følge skip", CAT_CAMERA),

	# Ship first-person
	Binding.new("1–9, 0", "Bytt til å følge et annet skip fra fugleperspektiv", CAT_SHIP),
	Binding.new("Q / E", "Roter blikk venstre / høyre", CAT_SHIP),
	Binding.new("Z / X", "Se opp / ned", CAT_SHIP),
	Binding.new("R / F", "Zoom inn / ut (synsfelt)", CAT_SHIP),
	Binding.new("Mus", "Se rundt", CAT_SHIP),
	Binding.new("ESC", "Gå tilbake til verdenskamera", CAT_SHIP),

	# Buildings
	Binding.new("L", "Åpne/lukke langhus. Uten menneskespiller går kamera til valgt gård", CAT_BUILDINGS),
	Binding.new("K", "Vis navn og nøkkeltall over gårder som er synlige", CAT_BUILDINGS),
	Binding.new("N", "Åpne Naust (skipsbygging)", CAT_BUILDINGS),

	# Game
	Binding.new("SPACE", "Pause / Fortsett", CAT_GAME),
	Binding.new("ENTER", "Neste tur", CAT_GAME),
	Binding.new("Ctrl+S", "Lagre spill", CAT_GAME),

	# Events
	Binding.new("Y", "Ja (godta tilbud)", CAT_EVENTS),
	Binding.new("N", "Nei (avslå tilbud)", CAT_EVENTS),

	# View
	Binding.new("F1", "Vis/skjul hjelp", CAT_VIEW),
	Binding.new("F3", "Vis/skjul observatørlogg", CAT_VIEW),
	Binding.new("F4", "Vis/skjul FPS-måler (debug)", CAT_VIEW),
	Binding.new("T", "Vis/skjul terreng-grid", CAT_VIEW),
	Binding.new("G", "Gå til bosetting", CAT_VIEW),
	Binding.new("M", "Vis/skjul minikart", CAT_VIEW),
	Binding.new("P", "Skjermdump", CAT_VIEW),
	Binding.new("ESC", "Lukk / tilbake; fra bakke-førsteperson → oversikt (fri mus)", CAT_VIEW),
]


static func generate_help_bbcode() -> String:
	var text := ""
	for cat in _category_order:
		text += "\n[b]%s[/b]\n" % cat
		for b in _bindings:
			if b.category == cat:
				text += "  %s — %s\n" % [b.key_label, b.description]
	return text
