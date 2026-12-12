# Rom, bygging, alder og treverk

## Rom er enheten

Alt om et skip følger av antall **rom** (#47). Motoren eier tallene; rendering leser dem.

| Rom | Klasse | Lengde | Årepar | Mannskap | Lasterom | Last | Kostnad (planker/jern/skipsdeler/seil) |
|---|---|---|---|---|---|---|---|
| 1 | robåt | 4,7 m | 1 | 3 | 1 | 10 | 8 / 6 / 4 / 0 |
| 2 | robåt | 5,9 m | 2 | 5 | 2 | 28 | 16 / 12 / 8 / 0 |
| 3 | seilskip | 7,1 m | 3 | 7 | 3 | 52 | 24 / 18 / 12 / 18 |
| 4 | seilskip | 8,3 m | 4 | 9 | 4 | 80 | 32 / 24 / 16 / 24 |
| 6 | seilskip | 10,7 m | 6 | 13 | 6 | 147 | 48 / 36 / 24 / 36 |
| 8 | seilskip | 13,1 m | 8 | 17 | 8 | 226 | 64 / 48 / 32 / 48 |

- Skrog: `ShipDesignParams.calculate_dimensions` (lengde `3,5 + 1,2 × rom`, 2 spant per rom).
  Stavnhøyden, og dermed ripa, følger lengden (`ShipCurveData.calculate`: laveste stavn opp til
  ca. 10 m, høyeste fra 38,5 m), ikke antall spant. Åregaflene ligger under 1,7 m over vannet opp
  til 10 rom.
- Årer: ett årepar per rom, ca. 1 m mellom parene rundt midtskips (`ShipAccessoryGenerator.oar_ship_t`).
  Roerne sitter på egen kiste med føttene på dekk, så åren går flatt fra hendene gjennom
  åregaffelen (under 50°, i praksis 10–43°).
- Mannskap: `ShipCrewSpec` (`2 × rom + 1`), hentet fra husholdningene (`FamilyCrew`). Se `Mannskap.md`.
- Last: `ShipUnit.cargo_capacity_for(rom)` = round(10 × rom^1,5). Færingen er 10, 2 rom er 28,
  4 er 80 og 8 er 226. Fisk, handel og AI leser `cargo_capacity` på skipet. Dekket har fortsatt
  ett tønnefeste per rom; synlige tønner følger fyllingsgraden (`cargo_holds`), ikke én node per
  vare (#114). Synlige tønner oppdateres hver tur (`WorldShipPresenter.sync_all_cargo`, #136).
- Klasse (#116/#136): 1–2 rom er robåt (uten mast/`has_rig`), 3+ er seilskip. Startfæringen er uten
  rigg. Naust-forhåndsvisning følger samme regel. Seilskip betaler og monterer `6 × rom`
  seilenheter (`ResourceConstants.Id.SAIL`), ikke duk.
- Kostnad: `BuildingConstants.get_ship_cost(rom, with_sail)`, lineær i rom. Robåt er bare skrog;
  seilskip med `with_sail` trekker seilenheter. Riggstatus lagres på `ShipUnit` (`has_rig`,
  `mounted_sails`).

**Avvik fra issue-teksten:** issue #11 nevner 1–20 rom, ca. 5 personer per mannskapsrom og
10 duk per lasterom. Implementert er 2 personer per rom pluss styrmann, 10 lastenheter (uansett vare)
per lasterom, og spillet handler foreløpig om skip opp til ca. 10 rom (naustet tilbyr 2–8).

## Hvordan et skip blir til i dag

1. Husholdningene produserer materialer i langhuset (`SlotShipbuilder` → skipsdeler, snekker, smed,
   vever). AI-en flytter folk til disse plassene når den vil bygge (`AiDecisionEngine`).
2. Menneskespilleren velger størrelse i naustet (`naust_overlay.gd`); AI-en velger med
   `BuildingConstants.choose_ai_ship_rom` (første betalte båt er robåt; seilskip krever ære
   `10 + 5×(rom−3)` uten at æren brukes, maks 8 rom i denne runden; ved matknapphet prioriteres
   fiskebåt). Hele flåten, det nye skipet medregnet, skal kunne bemannes samtidig: summen av
   mannskapet må ikke overstige personene over 13 år som kan ro (`FamilyCrew.crew_households`).
   Ellers velges et mindre skip, eller ingen. AI-en kan hugge et dokket betalt seilskip for
   materialer til fiskebåt når maten er knapp (#118/#119).
3. Det sjekkes at det finnes nok ressurser og folk som kan ro (`GameState.can_crew_ship`). Skipet lages
   **umiddelbart** med `GameState.spawn_ship`, mannskapet tas fra husholdningene og materialene trekkes.
4. Skipet eies av gården (`Player.ships`, `ShipFleet`), har eget utseende fra frø (`ShipLook`) og
   lagres med spillet (`serialize_fleet` / `ShipUnit.to_dict`).

## Testscener

- «Skipstest» (`dev_tools/ship_test.tscn`): ett skip i detalj, med kurver, trådmodell og knapper
  for rom, farger, pynt, årer, seil og mannskap.
- «Skipsgenerator» (`dev_tools/ship_gallery.tscn`) viser frem generatoren, som bygningstesten og
  figurtesten. Den har fire visninger: «Størrelser» (1–25 rom side om side, roende og fullt lastet),
  «Tilfeldige» (4×4 skip med tilfeldig størrelse, alder og utseende, som skip i et AI-spill), «Alder»
  (samme skip fra 0 til 25 år) og «Treverk» (samme 4-roms skip i alle ni treverktyper). Seed-knappene
  gir nye varianter.

## Alder og treverk

Issue #59. Alle nye skip bygges med lyseste treverk (`ShipLook.NEW_WOOD_TYPE`, lys lakkert furu) og
blir mørkere for hvert år (`ShipAppearance.apply_hull_age`). Skrog, kjøl, stavner og dekk mørkner
mot tjærebrunt over 25 år. Malt øverste bordgang og malt stavnpynt beholder fargen. Spillerne har
ikke lenger noe eget foretrukket treverk. Testscenene kan fortsatt vise alle treverktypene.

## Tester

- Opphugging (#118): `scrap_ship` på eget dokket skip. Last losses, mannskap frigjøres, skipet
  fjernes. Betalt skrog gir 40 % (avrundet ned) av `hull_invested` tilbake; startfæringen (`is_gift`)
  gir ingen skrogmaterialer. Monterte seilenheter returneres 100 %.
- `test_ship_rig`: robåt vs seilskip, seilkostnad (ikke duk), fart, montering ved bygg, save/load.
- `test_ship_scrap`: refusjon, gave, avslag ute/fremmed, ingen positiv bygg/opphugg-sløyfe, save/load.
- `test_ship_crew`, `test_ship_cargo`: rom → lengde, årepar, mannskap, lasterom og tønner.
- `test_ship_rom_model`: flate årer, ripa ikke for høy, stavnhøyde etter lengde, samme tall i
  testscenen og naustet, og at verdensskipene viser én tønne per lasterom i bruk.
- `test_sea_chest`: sittende figurer har egen kiste, og mannskapet står på dekk.
- `test_ship_gallery`: alle visningene i skipsgeneratoren bygges, skipene overlapper ikke, og samme
  seed gir samme skip.
- `test_ship_age`: nye skip er lyse, og skrog og dekk mørkner med alderen.
- `test_ship_progression`: ære-terskler, AI-valg uten årslås, mannskap og byggekommando.
- `test_engine_ships`, `test_simulation`: AI bygger, seiler og handler.
- `test_ship_age`, `test_family_crew`: skip lagres og lastes med alder og mannskap.
