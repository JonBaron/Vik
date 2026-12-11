# Åpningsskjerm

Issue #23. Åpningsskjermen viser en liten levende spillverden bak menyen i stedet for et stillbilde: en
gård ved kysten med langhus, naust, røyk, folk, skog og hav. Kameraet sirkler sakte rundt langhuset.
Verden er bare kulisse: ingen tekst, ingen meny og ingenting klikkbart fra spillet.

## Bygging

Issue #48: det lages en ny verden hver gang man går inn i åpningsmenyen.

`start_screen/teaser_world.gd` (`TeaserWorld`) bruker spillets egne byggere:

- `WorldGrid` med tilfeldig seed og et lite kart (`GRID_SIZE` 16×16 ruter). Mange seeds gir gården
  nær kartkanten; da prøves en ny seed (`build_random`, opptil `MAX_SEED_ATTEMPTS`), og til slutt
  `FALLBACK_SEED`
- `TerrainRenderer` med terreng, vann og vegetasjon, i tidlig sommer
- `WorldSettlementMarkers` (langhus, naust, røyk) og `WorldVillagePeople` (familiene)

Etterpå fjernes alt som ikke tegnes: skript, kollisjon og klikkflater, tekst (`Label3D`), kamera,
lyd og refleksjons-viewport. Byggingen tar ca. 2 s per forsøk.

En himmelblå side med bare teksten «Laster...» vises til verden er klar, og tones så ut. Menyen er
skjult så lenge byggingen pågår, fordi den låner `GameSession` (spillere og rutekart). Etter
byggingen er `GameSession` tom igjen, slik startskjermen fant den.

### Cache (av for nå)

`USE_CACHE` er `false`. Med `true` lagres første gård komprimert i
`user://teaser/teaser_world_v<N>.scn` og lastes ved senere oppstart (ca. 0,4 s). Endres utseendet på
terreng, bygninger eller folk, øk `CACHE_VERSION`; eldre cachefiler slettes.

## Lasteskjerm

Når man velger «Nytt spill», «Auto AI-play» eller laster et spill, skjules menyen og det tas et
stillbilde av landskapet (`_capture_landscape`). Bildet legges i `LoadingOverlay.next_background`
og brukes én gang som bakgrunn for lasteskjermen i spillet. Uten stillbilde (f.eks. headless) er
lasteskjermen himmelblå (`LoadingOverlay.SKY_COLOR`).

## Meny

- Hovedknappene har mørk, halvgjennomsiktig bakgrunn og lys tekst, så de er lesbare over 3D-scenen.
- Dev-knappene oppe til venstre er usynlige til musen er over dem.

## Test

`tests/test_teaser_world.gd` bygger gården headless og sjekker:

- cachen er av, og `FALLBACK_SEED` og tre tilfeldige verdener gir gården inne på kartet;
- det finnes mesher, men ingen klikkbare noder, tekst eller skript;
- `GameSession` er tømt etterpå;
- scenen kan pakkes og pakkes ut med alle mesher og kamerafokus.

`tests/test_loading_overlay.gd` sjekker at det gamle stillbildet er borte, at lasteskjermen er
himmelblå uten stillbilde, og at stillbildet fra startskjermen brukes én gang.
