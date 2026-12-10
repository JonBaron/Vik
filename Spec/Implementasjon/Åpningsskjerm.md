# Åpningsskjerm

Issue #23. Åpningsskjermen viser en liten levende spillverden bak menyen i stedet for et stillbilde: en
gård ved kysten med langhus, naust, røyk, folk, skog og hav. Kameraet sirkler sakte rundt langhuset.
Verden er bare kulisse: ingen tekst, ingen meny og ingenting klikkbart fra spillet.

## Bygging og cache

`start_screen/teaser_world.gd` (`TeaserWorld`) bruker spillets egne byggere:

- `WorldGrid` med fast seed (`WORLD_SEED`) og et lite kart (`GRID_SIZE` 16×16 ruter)
- `TerrainRenderer` med terreng, vann og vegetasjon, i tidlig sommer
- `WorldSettlementMarkers` (langhus, naust, røyk) og `WorldVillagePeople` (familiene)

Etterpå fjernes alt som ikke tegnes: skript, kollisjon og klikkflater, tekst (`Label3D`), kamera,
lyd og refleksjons-viewport. Resten lagres komprimert i `user://teaser/teaser_world_v<N>.scn`.

| Oppstart | Hva skjer | Tid (målt) |
|---|---|---|
| Første gang | Bygger og lagrer gården, «Forbereder åpningsscenen...» | ca. 2 s |
| Senere | Laster cachen i bakgrunnstråd | ca. 0,4 s |

Stillbildet `vik_start.jpg` vises til verden er klar, og tones så ut. Menyen er skjult så lenge
byggingen pågår, fordi den låner `GameSession` (spillere og rutekart). Etter byggingen er
`GameSession` tom igjen, slik startskjermen fant den.

**Endres utseendet** på terreng, bygninger eller folk, øk `CACHE_VERSION`. Da bygges cachen på nytt
ved neste oppstart. Eldre cachefiler slettes.

## Meny

- Hovedknappene har mørk, halvgjennomsiktig bakgrunn og lys tekst, så de er lesbare over 3D-scenen.
- Dev-knappene oppe til venstre er usynlige til musen er over dem.

## Test

`tests/test_teaser_world.gd` bygger gården headless og sjekker:

- gården ligger inne på kartet;
- det finnes mesher, men ingen klikkbare noder, tekst eller skript;
- `GameSession` er tømt etterpå;
- scenen kan pakkes og pakkes ut med alle mesher og kamerafokus.
