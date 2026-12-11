# Skip: størrelse, bygging og flåte

Status for issue #11 («Skipsbygging, skipsrom og flåte som økonomisk progresjon»). Dokumentet
beskriver modellen slik den er implementert, avvik fra `Spec/Planer/Plan2-Naust-og-Skipsbygging.md`
og fra issue-teksten, og hva som gjenstår, delt i egne oppgaver.

## Rom er enheten

Alt om et skip følger av antall **rom** (#47). Motoren eier tallene; rendering leser dem.

| Rom | Lengde | Årepar | Mannskap | Lasterom | Last (enheter) | Kostnad (planker/jern/skipsdeler/duk) |
|---|---|---|---|---|---|---|
| 1 | 4,7 m | 1 | 3 | 1 | 10 | 8 / 6 / 4 / 3 |
| 2 | 5,9 m | 2 | 5 | 2 | 28 | 16 / 12 / 8 / 6 |
| 4 | 8,3 m | 4 | 9 | 4 | 80 | 32 / 24 / 16 / 12 |
| 6 | 10,7 m | 6 | 13 | 6 | 147 | 48 / 36 / 24 / 18 |
| 8 | 13,1 m | 8 | 17 | 8 | 226 | 64 / 48 / 32 / 24 |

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
  vare (#114). Den fulle 3D-visningen av last hører til #136.
- Kostnad: `BuildingConstants.get_ship_cost(rom, with_sail)`, lineær i rom. Seil koster duk.

**Avvik fra issue-teksten:** issue #11 nevner 1–20 rom, ca. 5 personer per mannskapsrom og
10 duk per lasterom. Implementert er 2 personer per rom pluss styrmann, 10 lastenheter (uansett vare)
per lasterom, og spillet handler foreløpig om skip opp til ca. 10 rom (naustet tilbyr 2–8).

## Hvordan et skip blir til i dag

1. Husholdningene produserer materialer i langhuset (`SlotShipbuilder` → skipsdeler, snekker, smed,
   vever). AI-en flytter folk til disse plassene når den vil bygge (`AiDecisionEngine`).
2. Menneskespilleren velger størrelse i naustet (`naust_overlay.gd`); AI-en velger med
   `BuildingConstants.choose_ai_ship_rom` (første båt 2 rom, større skip låses opp med årene og
   når gården allerede har båter). Hele flåten, det nye skipet medregnet, skal kunne bemannes
   samtidig: summen av mannskapet må ikke overstige personene over 13 år som kan ro
   (`FamilyCrew.crew_households`). Ellers velges et mindre skip, eller ingen.
3. Det sjekkes at det finnes nok ressurser og folk som kan ro (`GameState.can_crew_ship`). Skipet lages
   **umiddelbart** med `GameState.spawn_ship`, mannskapet tas fra husholdningene og materialene trekkes.
4. Skipet eies av gården (`Player.ships`, `ShipFleet`), har eget utseende fra frø (`ShipLook`) og
   lagres med spillet (`serialize_fleet` / `ShipUnit.to_dict`).

## Status for sjekklisten i #11

| Punkt | Status | Merknad |
|---|---|---|
| Bygges i naust via gårdens logistikk; ressurser og arbeid bundet i et prosjekt over flere turer | Delvis | Materialene kommer fra langhuset, men skipet blir til på én tur. Ingen byggekø, ingen byggetid, arbeid reserveres ikke. |
| Samme autoritative modell for AI og menneske | Delvis | Kostnad, kapasitet, mannskap og skrog er felles. Byggetid finnes ikke. Seil/årer-valget (`with_sail`) brukes ikke (alltid seil). Naustet har egen grense 2–8 og bruker ikke `unlocked_ship_rom` som AI-en. |
| Parametrisk skrog og frøbaserte varianter; rendering leser designparametre | Ferdig | `ShipDesignParams` → `ShipCurveData` → `ShipGenerator`; variasjon via `ShipLook`. |
| Mannskap og last adskilt; materialer reservert og forbrukt; ferdigstillelse og eierskap; flere skip per gård | Delvis | Mannskap/last, eierskap og flere skip er på plass. Materialer forbrukes ved bygging, men reserveres ikke i et prosjekt. |
| Små båter først; store krever mer; tydelig dyphavsegnethet | Delvis | Progresjonen fra små båter finnes for AI. Det finnes ingen regel for hvilke skip som tåler dyphav (`deep_sea` er bare terreng). |
| AI velger og ferdigstiller med legitim produksjon; tester | Delvis | AI bygger skip i simuleringen (`test_simulation`, `test_engine_ships`, `test_ship_progression`), kapasitet testes (`test_ship_cargo`), lagring av skip testes. Mangler tester for kostnadstabellen og for byggekø (finnes ikke). |
| Byggestatus og flåte i eksisterende UI/3D | Delvis | Naustet viser størrelse, kostnad og forhåndsvisning; flåten vises i 3D, på minikartet og som antall i langhuset. Ingen byggestatus, ingen flåteliste. |

## Avvik fra Plan2

Plan2 beskriver at spilleren plasserer et naust på en strandflis (`place_naust`), og at skip bygges i
en kø som teller ned per tur (`ship_constructions`, `get_ship_build_turns`), med ære som kostnad og
årer som krever korn. Ingenting av dette er implementert. Naustet står ferdig ved gården
(`SettlementGenerator`), kostnaden er planker/jern/skipsdeler/duk, og skipet blir til med en gang.
Plan2s `generate_ship_variant` (±1 spant) er erstattet av `ShipLook`-frø.

Det finnes også to navnelister for skipstyper: `BuildingConstants.get_ship_type_name(rom)` (Færing,
Snekke, Knarr, Langskip) og `ShipGenerator.get_ship_type_name(lengde)` (Sjun … Stórskip). Infoboksene
bruker den siste.

## Forslag til oppdeling av #11

Det som er ferdig (skrog, felles kostnad/kapasitet/mannskap, eierskap, flere skip, lagring, AI-progresjon)
kan krysses av. Resten deles i egne oppgaver:

1. **Bygging over flere turer i naustet.** Byggeprosjekt per gård: materialer reserveres ved start,
   byggetid per rom (for eksempel ett kvartal per 2 rom), fremdrift per tur, skipet blir til når
   prosjektet er ferdig. Felles for AI og menneske. Naustet viser fremdrift. Tester for kø,
   ferdigstillelse og lagring av prosjekt under bygging.
2. **Dyphavsegnethet.** Spilleregel for hvilke skip som kan gå ut på `deep_sea` (for eksempel fra
   4 rom og med seil), og at mindre båter holder seg til kysten. Påvirker utforskning (#8) og forlis
   (#17), så det bør avklares sammen med dem.
3. **Felles størrelsesgrense og seil/årer.** Naustet bruker samme opplåsing som AI-en
   (`unlocked_ship_rom`), `with_sail` blir et valg i naustet (årer uten seil er billigere), og én
   navneliste for skipstyper.
4. **Flåteoversikt.** Liste over gårdens skip (navn, rom, mannskap, last, hvor de er) i langhuset
   eller naustet.

## Seiling og utforskning

Gjelder spillernes egne skip, styrt av AI-en. Utenlandske skip bruker fortsatt den gamle
nabosøkingen.

- Et skip seiler `ShipUnit.SAIL_TILES_PER_TURN` (6) ruter per tur (måned), målt langs ruten. En rute
  kan svinge, så skipet kommer seg rundt nes og ut av fjorder på én tur.
- Ruten planlegges bare over vann eieren kjenner (`ExplorationNavigation.plan_route`), og strammes inn
  til så få rette etapper som mulig. Skipet oppdager alt det passerer, ikke bare der det stopper.
  Etappene ligger i `ShipUnit.last_route`, og visningen seiler skipet gjennom hjørnene.
- Et skip eieren ser, eller et eget skip, kan gjøre at ruten stopper før. Et skip utenfor synsvidde
  er ikke med i planleggingen. Ligger det likevel på stoppet, avvises turen. Ruten søkes ikke på
  nytt i det ekte kartet, og avvisningen skrives ikke inn i kunnskapen. Samme regel gjelder
  avgangsruten ved gården og valg av fiskefelt. Et ukjent samfunn er ikke et seilingsmål. Kontakt
  gir identitet og oppgitt hjem, ikke den andres kart.

### Kontaktdekning (#133)

`tools/simulate.sh --seed 1,2,3,42,777 --turns 600` på denne endringen. Motorreglene holdt.
#113 har ikke et innskrevet baseline ennå. Tabellen i `Fiske.md` hadde i snitt 0,6 av 5 bygder
uten kontakt etter 50 år. Her er snittet 0,2. Seed 42 er den dårligste: Ragnarr utforsker 1352
ruter og møter ingen. Seed 3 møtes alt i de første turene, fordi bygdene ligger nær hverandre.
Blant bygder som møter noen, er første kontakt i snitt tur 194 og senest tur 541. Geografien
kan fortsatt hindre kontakt. Fremmede skip beholder den gamle navigasjonen (#116).
- Mål for utforskning (`choose_frontier`): kjent vann der skipet vil se ukjente ruter. Skipet holder
  på målet (`ShipUnit.explore_target`) til det er utforsket, i stedet for å velge nærmeste kant på
  nytt hver tur. Mål langt fra hjemmet foretrekkes (`OUTWARD_WEIGHT`), og skip fra samme bygd unngår
  hverandres mål (`SPREAD_PENALTY`), så de sprer seg.

### Visning av oppdagelse (#81)

`WorldExplorationFog` lager én tekstur med én tekstel per rute: 0 = uoppdaget, 0,5 = oppdaget og
1 = synlig nå. Terreng, vann og trebillboards leser den gjennom `shaders/exploration_fog.gdshaderinc`:

- Uoppdaget land og sjø dekkes av et ubelyst skydekke som er generert med støy og driver sakte. Det
  skjuler både relieff og silhuett, og erstatter den svarte flaten.
- Skymønsteret ligger på et flatt dekke i havnivå (#86). Hver piksel henter mønster og opasitet der
  synslinjen fra kameraet krysser dekket, ikke der den treffer bakken. En ås og havet bak den får
  dermed nøyaktig samme farge, så verken åsrygger, kystlinje eller skråninger med strukket støy
  vises. Dekket tones ut i himmelen mellom 1700 og 2300 m fra kameraet, før kameraets `far` på 2500 m,
  og fjerne åser står derfor ikke som silhuett mot himmelen.
- Støyen bruker en hash uten `sin()`, som ellers mister presisjon på noen GPU-er og gir striper. Hver
  oktav er rotert, så rutenettet i verdistøyen ikke danner firkanter.
- Oppdagede ruter som ingen ser nå, er dempet til 55 % lysstyrke og litt avfarget.
- Teksturen filtreres lineært mellom rutene, og kanten forskyves med skystøyen. Overgangene blir
  derfor myke og ujevne i stedet for firkantede. Skykanten ligger på den uoppdagede siden, så
  oppdagede ruter holdes klare.
- Observatørmodus slår tåken av. Den velges bare eksplisitt i perspektivvelgeren (#85). Følger man et
  skip med 1–9 eller 0 i et AI-spill, byttes det til eierens perspektiv. Fremmede skip og skip uten
  kjent eier beholder perspektivet, og et fremmed skip som perspektivet ikke ser, kan ikke følges.
  ESC avslutter følging og førsteperson uten å bytte perspektiv. `tests/test_world_perspective_fog.gd`
  trykker alle skipstastene og ESC i verden og sjekker at tåken holdes på.
- Et AI-spill starter i perspektivet til spiller 1 med kameraet over gården (#87). Valget holdes
  over turer, og når skip bygges eller forsvinner, til man velger en annen spiller eller observatør.
  Velger man en spiller i velgeren, flyr kameraet til gården. G går til gården i perspektivet, også
  når spilleren ikke har skip. Kameraet følger et skip bare når man trykker skipstasten, og da
  følger det det skipet; det velges ikke automatisk blant eierens skip.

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

- `test_ship_crew`, `test_ship_cargo`: rom → lengde, årepar, mannskap, lasterom og tønner.
- `test_ship_rom_model`: flate årer, ripa ikke for høy, stavnhøyde etter lengde, samme tall i
  testscenen og naustet, og at verdensskipene viser én tønne per lasterom i bruk.
- `test_sea_chest`: sittende figurer har egen kiste, og mannskapet står på dekk.
- `test_ship_gallery`: alle visningene i skipsgeneratoren bygges, skipene overlapper ikke, og samme
  seed gir samme skip.
- `test_ship_age`: nye skip er lyse, og skrog og dekk mørkner med alderen.
- `test_ship_progression`: AI-ens opplåsing av skipsstørrelser.
- `test_engine_ships`, `test_simulation`: AI bygger, seiler og handler.
- `test_exploration_navigation`: ruter med svinger, fart per tur, stopp før et skip i sikte, at et
  skjult skip ikke forkorter ruten, at en avkortet rute ikke går over land, og valg av utforskningsmål.
- `test_exploration_knowledge`: to isolerte kart, lagring uten å blande dem, kontakt som ikke blir
  terreng, og observatør som ikke endrer noen av kartene.
- `test_ship_age`, `test_family_crew`: skip lagres og lastes med alder og mannskap.
