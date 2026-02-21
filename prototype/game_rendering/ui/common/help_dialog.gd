extends Window
## In-game help dialog: shows game concept and design (from README).
## Used by world scene via a Help button.

const HELP_BBCODE: String = """[center][b]VIK[/b][/center]

[i]Millom Bakkar og Berg ut med Havet
heve Nordmannen fenget sin Heim,
der han sjølv heve Tufterna gravet
og sett sjølv sine Hus uppaa deim.

Han saag ut paa dei steinutte Strender;
det var ingen, som der hadde bygt.
«Lat oss rydja og byggja oss Grender,
og so eiga me Rudningen trygt.»

Han saag ut paa det baarutte Havet;
der var ruskutt aa leggja ut paa;
men der leikade Fisk ned i Kavet,
og den Leiken den vilde han sjaa.[/i]

— Ivar Aasen, [i]Nordmannen[/i] (1863)

[b]Konsept[/b]

VIK er et tur-basert spill der du styrer en nordisk landsby rundt år 700. Du spiller høvding og leder en liten bosettning.

Spillmekanismen ligner Sid Meier's Colonization fra 1994, men er satt i vikingtida, da skipene fikk seil og virkelig ble havgående.

Du ankommer fra det store havet med din lille knarr til kysten av et ubebodd landskap: små øyer, skog, åser, myr, enger og fjell. Alt er klart for å slå seg ned. Du har to figurer i båten som representerer to familier. De kan gå i land. Velg et sted nær sjøen og bygg det første langhuset; den ene figuren etablerer det. I langhuset oppbevares alle varer. Du kan plassere familie-figurene ute i utmarka for å samle råvarer, eller ved arbeidsstasjonene for å lage foredlede varer.

Du kan navigere med skipet i det lokale farvannet for å bli bedre kjent, eller sende en figur til å gå rundt på land. Det kan skje gode eller dårlige hendelser på veien.

Med overskudd kan du laste varer i skipet, seile ut på det store havet og dra til Kaupangen. Det tar noen turer før du kommer dit. Der kan du selge og kjøpe varer for sølv, og ta med flere folk hjem. Folkene kan ha profesjoner, være vanlige bønder eller treller, og gir ulik bonus til produksjon.

Når du har ressurser nok, bygger du større og flere skip for å laste mer og handle mer.

Andre skip kan dukke opp langs kysten. Seiler de forbi? Søker noen ly? Eller er det herjere som kommer for å rane og brenne? Spilleren får et forvarsel og må ta stilling. Det er et spill, som kan gå bra eller dårlig.

[b]Kjerneprinsipper[/b]

[b]1. Tur-basert spill[/b]
• Spilleren setter arbeidere til oppgaver; de fortsetter til nye ordre gis.

[b]2. Historisk forankring[/b]
• Basert på arkeologi og historiske kilder
• Nord-Europa: Norge, Island, Finland, Baltikum, Newfoundland
• Periode: 500–1000 e.Kr. (Vendeltid til Vikingtid)
• Realistiske teknologier og ressurser

[b]3. Skipsbygging som hovedmål[/b]
• Hele landsbyens økonomi retter seg mot skipsbygging
• Fra enkle robåter via knarr til langskip
• Teknologitrase: tretyper, jernnagler, seil (ull → spinneri → veving)
• Skip åpner for senere multiplayer

[b]4. Ekspedisjoner og handel[/b]
• Med skip sender du ekspedisjoner til fjerne steder
• Handel på markeder
• Raids med risiko og belønning
• Ingen direkte spiller-mot-spiller

[b]Game turn[/b]

En [b]game turn[/b] er en tidsperiode (konfigurerbar). I løpet av en tick samler arbeidere ressurser, bygninger produserer, og prosjekter fremskrider.

[b]Skipene er kjernen[/b]

Skip er ikke ferdige modeller. Alle skip genereres fra enkle parametere (spant, årer, seil, farge) med troverdig form og proporsjon, og blir lesbare identiteter.

Skip er kapital, transport, risiko og signal. Et skip i horisonten forteller en historie før én eneste tekst vises.

[b]Langhuset er alt[/b]

Det finnes ingen spesialbygninger, verft eller fabrikker. Langhuset er hjem, lager, verksted, fjøs og sosial struktur.

Størrelse er kapasitet. Kapasitet er spenning. Spenning er valg.

[b]Vold er mulig, men dyrt[/b]

Raid og herjing kan skje. Men folk gjemmer seg, ressurser skjules, sølv går sjelden tapt helt, og samfunnet overlever.

Tap er smertefullt, men sjelden endelig. Ære, rykte og relasjoner teller mer enn styrke.

[b]Målet[/b]

Hvis spilleren etter mange år kan si:

[i]«Denne viken kjenner jeg.»
«Dette er folkene mine.»
«Dette var et godt år.»
«Neste år må vi gjøre noe annet.»[/i]

… da har spillet lyktes.

[b]En siste setning[/b]

Dette er et spill om mennesker som lever på kanten av det mulige, og som bare kan dytte verden litt i riktig retning.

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
