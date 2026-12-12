# Prosedyregenererte bygninger

Kode: `prototype/game_rendering/buildings/`. Alle generatorer lager én `Node3D` med ett
`MeshInstance3D` og noen få surfaces (tre, tak, dekke, stein, tørrmur). Det er ingen node per stokk
eller stein, og ingen eksterne modeller eller teksturer. Teksturene lages i kode og caches.

## Koordinater

Alt er i meter med Y opp. X går langs mønet og Z på tvers. Origo ligger på bakkenivå midt i
bygningen, i det høyeste bakkepunktet under veggene. Døra sitter i langveggen mot +Z, eller i
gavlen mot +X når `door_wall = "gable"` (naust).

## Moduler

| Fil | Innhold |
| --- | --- |
| `log_building_generator.gd` | Laft (`LogBuildingGenerator`) |
| `post_building_generator.gd` | Stolpe-/stavbygg (`PostBuildingGenerator`) |
| `gable_roof.gd` | Felles saltak: torv, bord og strå (`GableRoof`) |
| `building_foundation.gd` | Tørrmur-ringmur, steinpunkter og dørtrinn (`BuildingFoundation`) |
| `building_site.gd` | Byggeplass mot terreng (`BuildingSite`) |
| `dry_stone_texture_generator.gd` | Sømløs tørrmurtekstur med seed (`DryStoneTextureGenerator`) |
| `building_validation.gd` | Felles parameterkontroll (`BuildingValidation`) |
| `building_generator.gd` | Funksjon kontra byggemetode, seed-varianter (`BuildingGenerator`) |
| `settlement_generator.gd` | Gårdstun-layout (`SettlementGenerator`) |
| `building_mesh_utils.gd` | Geometrihjelpere og teksturer (tre, torv, strå, leire) |

## Metadata

Alle generatorer setter disse metadataene på bygningsnoden:

- `footprint`: Vector2, ytre mål inkludert takutstikk.
- `ridge_height`: høyden på ytre takflate ved mønet.
- `door_position`: bakkenivå utenfor døra.
- `smoke_position`: røykåpningen.
- `wall_size`: Vector2, vegglinjene.
- `floor_height`: gulvnivå, det vil si toppen av fundament eller svill.
- `generator`: `"laft"` eller `"post"`.
- `warnings`: rettelser som `validate()` gjorde.

Laft setter i tillegg `longest_log` og `logs` (`[a, b, radius]` per stokk). Stolpebygg setter
`longest_timber` og `posts` (fotpunktet til hver stolpe).

## Validering

`validate(params)` returnerer `{"params", "warnings"}`, og `build()` kaller den alltid. Ugyldige
verdier avvises ikke:

- Tall utenfor grensene klemmes inn.
- NaN, ±INF, feil type og ukjente enum-verdier erstattes med standardverdien.
- Hver rettelse gir en tekstlig advarsel.

Avhengige grenser:

- Bredden begrenses slik at gavl- og tverrveggstokker (laft: `width + 2 × corner_overhang`) og
  bjelker på tvers (stolpe: `width + 0.4`) holder seg innenfor maks stokk-/tømmerlengde.
- Dørhøyden må gi plass til en stokk eller bjelke over døra. En naustport kan gå opp i gavlen så
  lenge det står igjen stokker ved siden av og over den.
- Døra holdes minst 0,5 m fra hjørner og tverrvegger (laft) og fra stolper (stolpebygg).

## Laft (`LogBuildingGenerator`)

Presets: `langhus`, `stue`, `bu`, `naust`. Viktige parametere:

- `length` og `width`: vegglinjer, X og Z.
- `wall_height`, `log_diameter`, `corner_overhang`.
- `max_log_length`: standard 9 m.
- `roof_type`: `turf`, `board` eller `thatch`.
- `door_wall`, `door_width`, `door_height`, `door_offset`.
- `foundation`: `drystone` eller `pads`. `foundation_height` er synlig murhøyde, 0,25–0,6 m for
  tørrmur. `foundation_width` er 0,35–0,6 m.
- `smoke_louvre`.

Hvordan stokklengden holdes under `max_log_length`:

- Langvegger, takåser, raftestokker og torvvoll deles i seksjoner som skjøtes ved tverrveggene.
  Hver seksjon går én radius inn i skjøten.
- Bygningen får så mange tverrvegger som trengs. Langhus-preseten på 17 m får derfor to
  tverrvegger (tre seksjoner) og ingen stokk over 9 m.

Kursavstanden regnes fra den faktiske høyden på den flattrykte åttekantprofilen og den minste
radiusen. Kursene blir derfor tette uten glipe.

Døråpninger sjekker hele stokkens høyde, ikke bare senterlinjen. Det gjelder også gavltrekanten.
Over en høy naustport ligger en overligger.

## Stolpe-/stavbygg (`PostBuildingGenerator`)

Konstruksjon:

- Stolper står i hjørnene og langs veggene med `post_spacing` (2–3 m som spillverdi).
- Stavlegje (veggrem) ligger på stolpetoppene, og bindbjelker går på tvers.
- Mønsås og takåser deles over bindbjelker eller indre stolper, med stikk der seksjonene møtes.
- Gavltrekanten er kledd med bord.
- Brede hus (`inner_posts = "auto"` over 6,5 m, eller `"yes"`) får to indre rader takbærende
  stolper med egne åser. Dette er hall- og langhusvarianten.

Veggfyll (`fill`):

- `planks`: loddrette planker mellom stolpene, litt tilbaketrukket så stolpene synes.
- `wattle`: én flate per felt med leirkliningstekstur. Flettverket vises bare i teksturen.

Fot (`base`):

- `earthfast`: jordgravde stolper uten fundament. Vegger og stolper følger terrenget ned.
- `sill`: svill på fundament, enten `drystone` eller `pads`.

Døra har ekte åpning, karmstolper og overligger. Stolper som ville stått i åpningen flyttes ut.

Presets: `stolpehus`, `langhus` (hall, jordgravd, leirklint), `bur`, `naust`. Dimensjonene er
spillparametere, ikke arkeologiske standardmål.

## Tak (`GableRoof`)

- **Bord:** takbord med lekter over skjøtene, krysslagte vindskier.
- **Torv:** bord (som også står for never-sjiktet), et torvlag og torvvoll langs raftet.
- **Strå:** tykt stråsjikt som stikker litt ut over raft og gavl, med en stråvase på mønet.
  Stråretningen følger fallet.

## Fundament og terreng

`BuildingSite.evaluate(ground, length, width, max_drop = 1.2)` sjekker byggeplassen:

- Den måler høyeste og laveste bakkepunkt langs vegglinjene, med maks 0,5 m mellom målepunktene.
- Byggeplassen avvises (`ok = false`) hvis høydeforskjellen overstiger `max_drop`, eller hvis
  bakken ikke er endelig.
- Origo legges i det høyeste punktet, så ingen trevegg graves ned.

Generatorene tar `ground` som en `Callable(x, z)` i lokale koordinater, relativt til origo. Bruk
`BuildingSite.relative()`. Ringmur, steinpunkter, dørtrinn og jordgravde vegger føres ned til og
litt under bakken.

Tørrmur (`BuildingFoundation.drystone_ring`) bygges som en sammenhengende lav mur i biter på
0,5 m. Underkanten følger terrenget. Innenfor muren ligger et jordgulv. Teksturen kommer fra
`DryStoneTextureGenerator`:

- Cellestøy (Voronoi), sømløs.
- Klemt 2:1 slik at steinene ligger flatt i forskjøvede skift.
- Grå og brune steiner med mørke, smale fuger og et enkelt normalkart.
- Metrisk triplanar UV: én tile er 1,6 × 0,8 m.
- Cachet per seed.

## Funksjon og byggemetode (`BuildingGenerator`)

Funksjonene er `langhus`, `stue`, `bur`, `smie`, `fjos` og `naust`. Hver funksjon har
størrelsesintervaller, dørvegg, røykåpning og sannsynligheter for byggemetode og taktype.

`BuildingGenerator.params(function, seed, overrides)` gir en seed-variant innenfor intervallene.
Mål, metode og materialer trekkes fra hver sin RNG-strøm. Derfor endrer ikke målene seg om du
overstyrer metoden. Eksplisitte `overrides` vinner alltid. `BuildingGenerator.build()` bygger
bygningen.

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

## Gårdstun i verden

`WorldSettlementMarkers` bygger et gårdstun ved hver boplass:

- Seed er `world_seed + 101 × boplassindeks`.
- Tunet har 9 bygninger, én i hver av gårdens 3 × 3 ruter og én for hver arbeidsplass
  (`SettlementWorkView.building_plan`, `SettlementGenerator.layout_tiles`):

  | Arbeidsplass | Bygning | Rute |
  |---|---|---|
  | Seilmaker | langhus | midten |
  | Båtbygger | naust, med kjøl på bukker og plankestabel på innsiden (mot tunet). Gavldøra mot sjøen er fortsatt der båtene ligger. | mot sjøen (`WorldGrid.sea_ring_index`: neste rute ut er åpent hav). Gården ligger på en lav terrasse, og vannet foran er hevet til en strand, så naustet står på slak grunn. |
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

`tests/test_world_farmsteads.gd` laster verden og sjekker at alle boplasser har et tun innenfor de
ryddede rutene, at bygningene ikke overlapper og at ingen står inne i et hus. Den sjekker også at
hver arbeidsplass har sin bygning i riktig rute med skiltet over taket, at skiltet over langhuset
stemmer, at det står folk i arbeid ved bygningene,
at en familie som mister arbeidet flytter ut av gårdsområdet, og at skiltene bare vises når man er
zoomet inn.
`tests/test_settlement_work_view.gd` tester arbeidsplassene, tekstene og hvem som går på arbeid.

## Testscene

Start spillet, velg **Bygningstest** på startskjermen. Scenen ligger i
`prototype/dev_tools/building_test.tscn`. Den har fire moduser:

- **Byggemåter:** laftet stue, stolpebygd langhus, plankestavhus, leirklint hus, naust og bur på
  steinpunkter. Raden foran står på flat grunn, raden bak på skrånende grunn.
- **Tilfeldige:** 4 × 4 tilfeldige bygninger.
- **Gårdstun:** tun på en skråning ned mot sjøen. «+ bygning» og «− bygning» endrer tunet og
  beholder de eksisterende bygningene.
- **Arbeidsområder:** åker, hogstplass, sauekve, myrmalm og båtbyggerens plass ved naustet.
  Raden foran er det lille steget, raden bak det store. Den lille åkeren er sommergrønn, den
  store er stubb etter innhøsting. En tredje rad viser samme åker som vinterstubb, sommer og
  innhøsting.

◀/▶ bytter seed og «Regenerer» velger en tilfeldig seed. Kameraet styres som i verden.

## Tester

```
GODOT=/sti/til/godot tools/ci/run_godot_tests.sh test_buildings
```

Testene kjører også i CI (`godot-tests`) på hver PR. De skriver `TEST test_buildings.gd ok N` eller én
`TEST test_buildings.gd FAIL ...` per feil, med exit-kode 1 ved feil. De dekker:

- Maks stokk- og tømmerlengde for presets og tilfeldige parametere.
- At ingen stokk eller stolpe står i døråpninger, inkludert gavl og naustport.
- Ugyldige parametere, og at det ikke oppstår NaN.
- Determinisme og variasjon.
- Vindingsrekkefølge mot normaler for alle tak- og fylltyper.
- Byggeplass og terreng: ingen tre under bakken og ingen svevende fundament.
- Fasaden: at overrides vinner og at metoden ikke påvirker målene.
- Gårdstun: determinisme, ingen overlapp, dører mot tunet, naust ved sjøen, utvidelse som beholder
  eksisterende bygninger, og at ingenting havner i sjøen.
