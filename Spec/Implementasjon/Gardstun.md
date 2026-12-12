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
- Helning under hele grunnflaten, samme grense som tunet: under 30° fra horisontalen. Naustet kan stå brattere i strandkanten, inntil 75°. Fundamentet tar høydeforskjellen.
- Tørr grunn under veggene.

Hver bygning får RNG fra `(seed, id)`. `layout(seed, n + k, existing = layout(seed, n))` beholder
derfor de første n bygningene uendret. Får en bygning ikke plass etter 40 forsøk, returneres den
med `ok = false` og grunn i `reason`. Det skjer deterministisk.

`layout_tiles(seed, plan, ground, water_level, center, tile_size, front)` setter én bygning i hver rute
av et 3 × 3-tun (`plan`: `[{function, tile}]`). Midtbygningen står midt i midtruta med døra mot
`front`. De andre står på siden av ruta nærmest midten, med døra mot tunet, slik at de til sammen
lukker et tun rundt midtbygningen. Et naust står på yttersiden av sin rute med gavldøra utover.
Plasser prøves i et rutenett med 2 m mellomrom, nærmest ønsket side først, og døra kan dreies
±0,3 rad. Gårdsrutene kan helle inntil 30°. Gulvet legges på det høyeste punktet under grunnflaten, og fundamentet føres ned til det laveste.

`GameState` og `GameSession` er ikke endret. Tunet er bare grafikk; det gir ingen nye bygge- eller
økonomiregler.

Ved dynamisk grunnleggelse remeshes terrenget før tunet bygges, og terrengvegetasjon på 3×3 ryddes
(#171). Motoren endrer ikke høydekartet, og meshet flater heller ikke ut tunet eller en apron
utenfor 3×3 (#210). Bygninger leser den ferdige overflaten (glatting og støymønster), ikke et
raycast hver ramme. Trær som hører til hogstplassen (`WorkArea`) står under `Farmstead_*` og blir værende.

## Gårdstun i verden

`WorldSettlementMarkers` bygger et gårdstun ved hver boplass:

- Seed er `world_seed + 101 × boplassindeks`. Variant-seed per bygning er `hash([seed, workplace])`,
  så en ny fasilitet flytter ikke de som allerede står (#124).
- Synlige bygninger kommer fra `SettlementWorkView.building_plan(sea, player)`:
  gratis hogst og langhus alltid; betalte arbeidsplasser bare når `Workplace.is_built` sier det.
  En ny gård har derfor langhus + hogst, ingen åker/naust/smie/vev før de er kjøpt.
  Flere bygde `SlotFarmer*` utvider samme åker (`capacity`). Naust bare ved bygget `SlotShipbuilder`.
  Seilmakerens arbeid bruker langhuset; seil-linjen på hus-skiltet kommer først når `SlotSailmaker` er bygget.
  Fast rute-kart (`tile_layout`) er uendret, så plassen er stabil når fasiliteter legges til.

  | Arbeidsplass | Bygning | Rute | Synlig når |
  |---|---|---|---|
  | Seilmaker | langhus | midten | alltid (nivå styrer lengde, #125) |
  | Båtbygger | naust (kjøl/planker mot tunet, gavldør mot sjø) | mot sjøen | `SlotShipbuilder` bygget |
  | Åker | `WorkArea` åker | med klokka fra naustet | minst én `SlotFarmer*` bygget |
  | Skog | hogstplass | | alltid (gratis) |
  | Sauekve / Myr / Smie / Vev / Snekker | kve / myr / smie / stue | | respektive slot bygget |

  Åker, hogst, sauekve og myr bygges av `WorkArea`. Kapasitet følger bygde slots (åker 1–4 steg).
  Samme seed gir samme grunnflate. `GameState.settlement_facilities_changed` (etter
  `build_workplace` / `upgrade_longhouse`) bygger tunet på nytt.
  Akseptanse: `test_world_farm_work` (åker → naust, stabile posisjoner, save/load).

  Langhuslengde: `LonghouseAppearance` — nivå 1 er 14 m, hvert ekstra nivå +2 m seksjon. Bredde,
  metode og materialer styres av seed; bare lengden følger `longhouse_level`. Befolkningsfall
  endrer ikke lengden.

  Hver bygning har metadata `workplace` og `settlement_index`.
- Langhuset er den klikkbare markøren (`LanghusMarker` / `LanghusMarkerAI_<i>`) med røyk. Det kan
  være laftet eller stolpebygd. Med menneskespiller åpner klikket langhus-UI-et. Uten
  menneskespiller flytter klikket kameraet til den gården og lar kunnskapsperspektivet stå.
  En gård tåken skjuler, flyttes det ikke til. `K` viser navn, folk, skip, mat og ære over
  gårdene som allerede er synlige. Sult og forlis viser et kort skilt over gården
  (`FarmEventNotices`) når gården er synlig og kameraet er i nærheten. Skiltet varer to runder,
  fryser mens spillet er pauset, og følger med i lagringen. Uten menneskespiller åpnes ingen modal.
  Observatørloggen er som før.
- Spillerens naust er `NaustMarker` bare når båtbyggeren er bygget. Får det ikke plass i ruta,
  settes det ved siden av langhuset. Starterbåten kan ligge på stranden uten naust.
- De andre bygningene ligger i `Farmstead_<i>`. De er i gruppen `farmstead_buildings` og er ikke
  klikkbare.
- `WorldVillagePeople` plasserer ikke folk innenfor 1,5 m av noen bygning i tunet. Ledige familier står utenfor 3×3-tunet, på den naturlige overflaten. Landet utenfor gården jevnes ikke.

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
