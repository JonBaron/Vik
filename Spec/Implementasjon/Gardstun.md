## Gårdstun (`SettlementGenerator`)

`layout(seed, count, ground, water_level, center, existing)` returnerer bare data. Selve nodene
bygges med `build_nodes()`.

Plassering:

- 2–10 bygninger står rundt et åpent tun med dørene mot tunet.
- Langhuset er id 0.
- Et naust settes i strandkanten med gavldøra mot sjøen, når `water_level` er satt.

For hver bygning kontrolleres:

- Roterte grunnflater inkludert takutstikk og 1,5 m klaring.
- Fri inngangssone på 3 m foran hver dør.
- Helning, med maks 1,2 m fall under veggene. Naustet tillater 2,0 m.
- Tørr grunn under veggene.

Hver bygning får RNG fra `(seed, id)`. `layout(seed, n + k, existing = layout(seed, n))` beholder
derfor de første n bygningene uendret. Får en bygning ikke plass etter 40 forsøk, returneres den
med `ok = false` og grunn i `reason`. Det skjer deterministisk.

`layout_tiles(seed, plan, ground, water_level, center, tile_size, front)` setter én bygning i hver rute
av et 3 × 3-tun (`plan`: `[{function, tile}]`). Midtbygningen står midt i midtruta med døra mot
`front`. De andre står på siden av ruta nærmest midten, med døra mot tunet, slik at de til sammen
lukker et tun rundt midtbygningen. Et naust står på yttersiden av sin rute med gavldøra utover.
Plasser prøves i et rutenett med 2 m mellomrom, nærmest ønsket side først, og døra kan dreies
±0,3 rad. Siden gårdsrutene kan helle, tillates 2,5 m fall under veggene (`TILE_MAX_DROP`).

`GameState` og `GameSession` er ikke endret. Tunet er bare grafikk; det gir ingen nye bygge- eller
økonomiregler.

Ved dynamisk grunnleggelse remeshes terrenget før tunet bygges, og terrengvegetasjon på 3×3 ryddes
(#171). Gårdsterrassen i meshet holdes flat (uten overflatenoise / etter Laplacian), med en kort
apron utenfor 3×3 så ledige familier får slak grunn. Trær som hører til hogstplassen (`WorkArea`)
står under `Farmstead_*` og blir værende.

## Gårdstun i verden

`WorldSettlementMarkers` bygger et gårdstun ved hver boplass:

- Seed er `world_seed + 101 × boplassindeks`.
- Tunet har 9 bygninger, én i hver av gårdens 3 × 3 ruter og én for hver arbeidsplass
  (`SettlementWorkView.building_plan`, `SettlementGenerator.layout_tiles`):

  | Arbeidsplass | Bygning | Rute |
  |---|---|---|
  | Seilmaker | langhus | midten |
  | Båtbygger | naust, med kjøl på bukker og plankestabel på innsiden (mot tunet). Gavldøra mot sjøen er fortsatt der båtene ligger. | mot sjøen (`WorldGrid.sea_ring_index`: neste rute ut er åpent hav). Gården ligger på en terrasse (`SETTLEMENT_TERRACE` = 2,0 m over sjøens referansenivå, over normalt bølgetopp), og vannet foran er hevet til en strand, så naustet står på slak grunn. |
  | Åker | åker (`WorkArea`, rader og furer som følger bakken, vekst etter årstid; stubb om vinteren og etter innhøsting) | med klokka fra naustet |
  | Skog | hogstplass (trær, stubber, stokker, tømmerstabel) | |
  | Sauekve | kve med gjerde, sauer og et lite fjøs | |
  | Myr | myrmalmplass (groper og malmhaug, ikke et smiehus) | |
  | Smie | smie | |
  | Vevstue, Snekker | stue | |

  Åker, hogst, sauekve og myr bygges av `WorkArea`. Kapasitet 1 er det lille steget, 2 det store
  (flere rader, trær, sauer eller groper). Samme seed gir samme grunnflate og arbeidsposisjoner.
  Arbeidsposisjonene ligger i kanten mot tunet, og folk står der. Åkeren bygges på nytt når
  årstiden skifter: stubb om vinteren og etter innhøsting, høyere og grønnere utover sommeren.

  Hver bygning har metadata `workplace` og `settlement_index`.
- Langhuset er den klikkbare markøren (`LanghusMarker` / `LanghusMarkerAI_<i>`) med røyk. Det kan
  være laftet eller stolpebygd. Med menneskespiller åpner klikket langhus-UI-et. Uten
  menneskespiller flytter klikket kameraet til den gården og lar kunnskapsperspektivet stå.
  En gård tåken skjuler, flyttes det ikke til. `K` viser navn, folk, skip, mat og ære over
  gårdene som allerede er synlige. Sult og forlis viser et kort skilt over gården
  (`FarmEventNotices`) når gården er synlig og kameraet er i nærheten. Skiltet varer to runder,
  fryser mens spillet er pauset, og følger med i lagringen. Uten menneskespiller åpnes ingen modal.
  Observatørloggen er som før.
- Spillerens naust (båtbyggerens bygning) er `NaustMarker`, som åpner naust-UI-et. Får det ikke plass
  i ruta, settes det ved siden av langhuset, og hus som står i veien fjernes.
- De andre bygningene ligger i `Farmstead_<i>`. De er i gruppen `farmstead_buildings` og er ikke
  klikkbare.
- `WorldVillagePeople` plasserer ikke folk innenfor 1,5 m av noen bygning i tunet. Ledige familier står utenfor 3×3-tunet. Landet like utenfor gården jevnes til samme terrasse, så det finnes tørr og slak grunn der selv om kysten er bratt.

### Arbeid i tunet (#71)

Gården viser arbeidet sitt i 3D i stedet for i 2D-paneler. Hover-panelet over langhuset er fjernet.

- Hver arbeidsplass er tunet foran sin bygning (se tabellen over). Åker, hogst, sauekve og myr
  har egne arbeidsposisjoner like foran området. Båtbyggeren står bak naustet, mot tunet,
  utenfor gavlveggen og ved kjølen. De andre står 4 m foran veggen mot midten.
- Over taket på hver bygning står et skilt (`Label3D`) med hvor mange som er i arbeid og hva gården
  har på lager av det som lages der, for eksempel «Åker · 2 i arbeid / Avling 9». Tomme arbeidsplasser
  er grå. Over langhuset står høvdingen, antall familier, hvor mange av dem som er ledige, og høysetet.
- Skiltene vises bare når kameraet er zoomet inn på gården, nærmere enn 70 m fra midten
  (`SIGN_SHOW_DISTANCE`). De tegnes over alt annet, som `?`-merket.
- Hver familie med en aktiv yrkesplass (`Family.slot_id`) sender én voksen til bygningen sin: den eldste mannen
  hjemme over 15 år, ellers den eldste kvinnen (`SettlementWorkView.worker`). Resten av familien står
  på tunet rundt langhuset.
- Ledige familier står samlet i ringer like utenfor gårdens 3 × 3 ruter (`IDLE_RINGS`). Mister en
  familie arbeidet, flytter den ut. Får den arbeid, flytter den inn.
- Skilt og folk oppdateres ved `langhus_slots_changed` og hver tur.
- Lageret vises foreløpig bare som tekst. Hauger ved husene kommer senere.

`tests/test_world_farmsteads.gd` / `test_world_farm_work.gd` laster verden og sjekker at alle boplasser har et tun innenfor de
ryddede rutene, at bygningene ikke overlapper og at ingen står inne i et hus. Den sjekker også at
hver arbeidsplass har sin bygning i riktig rute med skiltet over taket, at skiltet over langhuset
stemmer, at det står folk i arbeid ved bygningene,
at en familie som mister arbeidet flytter ut av gårdsområdet, og at skiltene bare vises når man er
zoomet inn.
`tests/test_settlement_work_view.gd` tester arbeidsplassene, tekstene og hvem som går på arbeid.

Bygningstestens gårdstun- og arbeidsområdemodus står i [Bygninger-generator.md](Bygninger-generator.md#testscene).

## Tester

- Gårdstun: determinisme, ingen overlapp, dører mot tunet, naust ved sjøen, utvidelse som beholder
  eksisterende bygninger, og at ingenting havner i sjøen.
