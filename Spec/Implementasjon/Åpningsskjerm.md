# Åpningsskjerm

Issue #23. Åpningsskjermen viser en liten levende spillverden bak menyen i stedet for et stillbilde: en
gård ved kysten med langhus, naust, røyk, folk, skog og hav. Kameraet sirkler sakte rundt langhuset. Det går 20 m over gården, eller høyere der landet innenfor
sirkelen stiger, slik at det alltid går klar av høyder og trær (`orbit_camera_y`).
Verden er bare kulisse: ingen tekst, ingen meny og ingenting klikkbart fra spillet.

## Bygging

Issue #48: det lages en ny verden hver gang man går inn i åpningsmenyen.

`start_screen/teaser_world.gd` (`TeaserWorld`) bruker spillets egne byggere:

- `WorldGrid` med tilfeldig seed og et lite kart (`GRID_SIZE` 16×16 ruter). Mange seeds gir gården
  nær kartkanten; da prøves en ny seed (`build_random`, opptil `MAX_SEED_ATTEMPTS`), og til slutt
  `FALLBACK_SEED`
- `TerrainRenderer` med terreng, vann og vegetasjon, i tidlig sommer
- Etter grunnleggelse setter `TeaserFarmFixture` (#211) gården til langhusnivå 5, 5 familier og
  bygde arbeidsplasser (åker, sauekve, snekker, smie, naust) via vanlige kommandoer med teaser-
  ressurser. Dette påvirker ikke nytt spill: `GameSession` tømmes etter bygging, og vanlig start
  er fortsatt én familie, én færing og 5 mat + 5 tømmer
- `WorldSettlementMarkers` (langhus, naust, røyk) og `WorldVillagePeople` (familiene). Kamerabane
  (`ORBIT_RADIUS` / `ORBIT_HEIGHT`) er justert så hele den utbygde gården får plass i bildet
- `TeaserPassingShips` (#58) plasserer noen dekorative seilskip ute på havet som sirkler sakte
  forbi under orbit; bare mesh, ingen spillogikk

Høydene følger kartstørrelsen (`HeightmapGenerator.LAND_RISE`): landet stiger et fast antall meter
per rute innover fra stranden, så øyene på det lille kartet blir lave åser (ca. 25–40 m) og ikke
100 m høye kupler. Etter #210 flater ikke motoren lenger ut en terrasse; teaser velger blant gyldige
steder det tørreste 3×3 over standard bølgetopp (`yard_clearance` / `DRY_YARD_MARGIN`, #168), så
havet ikke ligger inne på tunet bak menyen.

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

Når man velger «Start», «Nytt spill» eller laster et spill, skjules menyen og det tas et
stillbilde av landskapet (`_capture_landscape`). Bildet legges i `LoadingOverlay.next_background`
og brukes én gang som bakgrunn for lasteskjermen i spillet. Uten stillbilde (f.eks. headless) er
lasteskjermen himmelblå (`LoadingOverlay.SKY_COLOR`).

## Meny

Foreløpig er fokus på spill der bare AI-spillere spiller. Det kommer ingen menneskespiller før det
meste av spillet er på plass.

- Logoen «Vik» fra den gamle splash-skjermen (`start_screen/vik_logo.png`) ligger øverst, over
  3D-verdenen. Den skaleres med vinduet og tar ikke imot klikk. Stillbildet til lasteskjermen tas uten
  logo og menyer.
- Hovedmenyen har én knapp, «Start», som starter et AI-spill (`ai_only_game`). Den har mørk,
  halvgjennomsiktig bakgrunn og lys tekst, så den er lesbar over 3D-scenen.
- «Nytt spill» (med menneskespiller) og «Last spill» ligger sammen med dev-knappene oppe til venstre,
  som er usynlige til musen er over dem.

## Test

`tests/test_teaser_world.gd` bygger gården headless og sjekker:

- cachen er av, og `FALLBACK_SEED` og tre tilfeldige verdener gir gården inne på kartet;
- tunet ligger over standard bølgetopp (#168);
- det finnes mesher, men ingen klikkbare noder, tekst eller skript;
- `GameSession` er tømt etterpå;
- scenen kan pakkes og pakkes ut med alle mesher og kamerafokus.

`tests/test_teaser_farm_fixture.gd` sjekker at teaser-fixturen gir nivå 5 / 5 familier / synlige
arbeidsplasser, og at en ny sesjon etterpå ikke arver familier, lager eller bygninger.

`tests/test_start_screen_menu.gd` sjekker at hovedmenyen bare har «Start», at «Nytt spill» og
«Last spill» ligger blant dev-knappene, og at Vik-logoen ligger over scenen uten å ta klikk.

`tests/test_loading_overlay.gd` sjekker at det gamle stillbildet er borte, at lasteskjermen er
himmelblå uten stillbilde, og at stillbildet fra startskjermen brukes én gang.
