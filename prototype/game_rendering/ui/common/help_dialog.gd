extends Window
## In-game help dialog: shows game concept and design (from README).
## Used by world scene via a Help button.

const HELP_BBCODE: String = """[center][b]VIK[/b][/center]

[i]Millom Bakkar og Berg ut med Havet
heve Nordmannen fenget sin Heim,
der han sjølv heve Tufterna gravet
og sett sjølv sine Hus uppaa deim.[/i]

— Ivar Aasen, [i]Nordmannen[/i] (1863)

[b]═══════════════════════════════[/b]
[b]  HURTIGTASTER[/b]
[b]═══════════════════════════════[/b]

[b]Kamera (verdensutsikt)[/b]
  W A S D / Piltaster — Flytt kamera
  Q / E — Roter kamera venstre / høyre
  Z / X — Vipp kamera opp / ned
  R / F — Zoom inn / ut
  Musehjul — Zoom inn / ut
  Høyre/midtre mus — Roter kamera

[b]Skip (førsteperson)[/b]
  1–9, 0 — Velg skip 1–10 (førstepersonmodus)
  Q / E — Roter blikk venstre / høyre
  Z / X — Se opp / ned
  R / F — Zoom inn / ut (synsfelt)
  Mus — Se rundt
  ESC — Gå tilbake til verdenskamera

[b]Bygninger[/b]
  L — Åpne/lukke Langhus
  N — Åpne Naust (skipsbygging)

[b]Spill[/b]
  SPACE — Pause / Fortsett
  ENTER — Neste tur
  Ctrl+S — Lagre spill

[b]Hendelser[/b]
  Y — Ja (godta tilbud)
  N — Nei (avslå tilbud)

[b]Visning[/b]
  F1 — Vis/skjul denne hjelpen
  F3 — Vis/skjul observatørlogg
  T — Vis/skjul terreng-grid
  G — Gå til bosetting (senter kamera)
  M — Vis/skjul minikart
  P — Skjermdump

[b]═══════════════════════════════[/b]

[b]Konsept[/b]

VIK er et tur-basert spill der du styrer en nordisk landsby rundt år 700. Du spiller høvding og leder en liten bosettning.

Spillmekanismen ligner Sid Meier's Colonization fra 1994, men er satt i vikingtida, da skipene fikk seil og virkelig ble havgående.

Du ankommer fra det store havet med din lille knarr til kysten av et ubebodd landskap: små øyer, skog, åser, myr, enger og fjell. Alt er klart for å slå seg ned.

[b]Kjerneprinsipper[/b]

[b]1. Tur-basert spill[/b]
• Spilleren setter arbeidere til oppgaver; de fortsetter til nye ordre gis.

[b]2. Historisk forankring[/b]
• Basert på arkeologi og historiske kilder
• Periode: 500–1000 e.Kr. (Vendeltid til Vikingtid)

[b]3. Skipsbygging som hovedmål[/b]
• Hele landsbyens økonomi retter seg mot skipsbygging
• Teknologitrase: tretyper, jernnagler, seil (ull → spinneri → veving)

[b]4. Ekspedisjoner og handel[/b]
• Med skip sender du ekspedisjoner til fjerne steder
• Handel på markeder; raids med risiko og belønning

[b]Skipene er kjernen[/b]

Skip genereres fra enkle parametere (spant, årer, seil, farge) med troverdig form og proporsjon. Skip er kapital, transport, risiko og signal.

[b]Langhuset er alt[/b]

Langhuset er hjem, lager, verksted, fjøs og sosial struktur. Størrelse er kapasitet.

[b]Lisens[/b]

Prosjekt under utvikling."""


@onready var _scroll: ScrollContainer = $MarginContainer/VBox/ScrollContainer
@onready var _rich_label: RichTextLabel = $MarginContainer/VBox/ScrollContainer/RichTextLabel
@onready var _close_btn: Button = $MarginContainer/VBox/CloseButton


func _ready() -> void:
	_rich_label.bbcode_enabled = true
	_rich_label.text = HELP_BBCODE
	_rich_label.fit_content = true
	_close_btn.pressed.connect(_on_close)
	close_requested.connect(_on_close)
	# Scroll to top when opened
	visibility_changed.connect(_on_visibility_changed)


func _on_visibility_changed() -> void:
	if visible and _scroll:
		_scroll.set_deferred("scroll_vertical", 0)


func _on_close() -> void:
	hide()


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		_on_close()
		get_viewport().set_input_as_handled()
