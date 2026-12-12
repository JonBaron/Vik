# Grunnleggelse

Ingen gård finnes når spillet starter. Hver spiller, AI og menneske, har én familie om bord i ett skip
på en farbar vannrute langs kartkanten. Første valg er hvor gården skal stå. Etterpå er det den
vanlige gården: de samme slottene, den samme sulten, de samme skipene.

## Start

- `WorldGrid.generate_world` reserverer ett tomt slot per spiller, `(-1, -1)`. Indeksen er spillerens
  og flyttes ikke når noen grunnlegger. Verken generering eller grunnleggelse flater, hever eller
  senker kartet for å lage en plass. Høydekartgeneratoren er uendret.
- `SettlementSite.packed_centers` teller steder som allerede oppfyller de absolutte kravene, med minst
  3 ruters Chebyshev mellom sentrene. Tunet er selve 3×3, så én grunnleggelse skriver ikke om
  naboens tun. Er det færre steder enn spillere, skrives en advarsel, og de som ikke finner et sted
  blir på sjøen. Ingen får en skjult gård.
- Startskipet er den vanlige færingen (`FamilyCrew.STARTER_BOAT_ROM`, lasteevne 10). Den er en gave:
  ingen materialkostnad, og det deles ikke ut en færing til når gården står. Rigg og lokal radius er
  ikke med (#116).
- Lasten er nøyaktig 5 avling og 5 tømmer, og den ligger i skipet. Landlageret er tomt, også stein,
  og ære er 0. Det finnes ingen tilfeldige startvarer. 5 + 5 fyller færingen. Maten om bord spises
  ikke underveis: det finnes ingen gård å sulte, og startfasen skal være kort. Langhuset er nivå 0.
- Familien er mannskapet. Den eldes, gifter seg eller sulter ikke før gården er grunnlagt.
- Kantflisene kommer fra frøet (`SettlementSite.edge_starts`), sortert og spredd, uten overlapp, og
  skrives ikke inn i de andres kart.

## Krav og ønske

Absolutt, i `SettlementSite.assess`: 3×3 på kartet og bare land, bratteste målte helning under
`WorldGrid.SETTLEMENT_MAX_SLOPE_DEG` (30° fra horisontalen), åpent hav ved siden av (ikke en dam), og minst
`MIN_SEPARATION` (3) fra en gård som allerede står. Opptatt senter avvises for seg.

Helningen er `WorldGrid.yard_slope_deg`. Hver rute i 3×3 har én høyde. Alle par av rutesentre
samples. Horisontal avstand er `TILE_SIZE` (32 m) ganger ruteavstanden, og vinkelen er `atan2`
av høydeforskjellen og den avstanden. Det bratteste paret gjelder. Et snitt kan ikke skjule ett
bratt trinn. Akkurat 30° og brattere er `too_steep`. Samme mål brukes i `assess`, `known_report`
og `packed_centers`.

Ønske, bare blant steder som allerede er gyldige: slakere helning, mer kjent sjø rett utenfor, og mer
land rundt den sjøen (en vik). Et gyldig ulendt sted tas med en gang det er det beste kjente.
Lik score brytes med minst x, deretter minst y.

AI-en rangerer bare fliser den har sett (`known_report`). Helning leses bare for en 3×3 som allerede
er oppdaget. En kommando mot et usett sted svarer `unknown` og legger ikke til fliser. En avvisning
er en kode (`too_steep`, `no_sea`, `too_close`, `occupied`, `not_land`, `ship_absent`), ikke et kart.
Et sted som er avvist for godt, huskes. Et skip som ikke er fremme ennå, prøver igjen.

## Kommando

`found_settlement` går gjennom `PlayerCommand` for både AI og menneske. Den krever at spilleren ikke
har gård, at eget startskip med mannskap ligger på åpent hav rett utenfor 3×3, og at stedet fortsatt
er gyldig og ledig, og at skipet har minst 5 tømmer. Da trekkes de 5 tømmerne fra lasten, langhuset
settes til nivå 1, senteret blir åker og ringen eng, familien blir, resten av lasten (5 avling)
losses én gang, og skipet trekkes opp som gårdens første båt. Høydekart, kyst og farbarhet er
de samme etterpå. Hogsten bemannes. Åkeren kjøpes
etterpå (#185). Startseilasen gir ikke hjemkomstære. Æren er den de hadde,
normalt 0. Tømmeret havner ikke på land.

Avvist eller gjentatt kommando endrer ingenting. Hver spiller grunnlegger én gård. Nye kolonier er
senere.

Inntil det finnes en velger for mennesket, styres menneskets startskip av den samme søkeren som AI-en.

## Måneden

Én kalender. En grunnlagt gård produserer og spiser med en gang. En spiller på sjøen har ingen
produksjon, ingen arbeidsplass og ingen gårdsvekst. Fremmede skip seiler bare mot gårder som står.
Finner AI-en ingenting, seiler den mot ukjent vann. Før land er sett, er det kanten nærmest
kartets midte. Etterpå holder den ett mål langs kysten til det er nådd, avvist eller dokumentert
utilgjengelig (#167). Den bytter ikke til en marginalt bedre kandidat midtveis, og teller ikke
ukjente ruter utenfor kartet som frontier. Langs kysten foretrekkes fremover i skipets retning og
nærmere mål. Et mål den ikke kommer frem til, legges bort. En kjent, gyldig landing beholdes til
skipet er fremme eller landingen er blokkert.

## Lagring

`family_states` har `founded`, `founded_tick`, `longhouse_level`, `rejected_sites` og
`founding_rejections`. Mangler `founded` i et gammelt spill, blir spilleren stående som grunnlagt når
verden allerede har en gård. Mangler `longhouse_level` på en grunnlagt gård, blir nivået 1. En
søker uten tømmer i lasten får startlasten én gang, og annet landlager enn ære nullstilles. En
lagring som allerede har tømmeret, lastes uendret. Et nytt spill kan lagre spillere som fortsatt
leter, med slot `(-1, -1)` og nivå 0.

Når en gård grunnlegges midt i spillet (#171):

1. Motoren merker tunet uten å endre høydekartet (`place_founded_settlement`).
2. Rendering bygger terreng- og vannmesh på nytt fra høydekartet (`TerrainRenderer.remesh_from_heightmap`).
   Meshet beholder helningen, inkludert overflatestøy. Gulvet ligger på det høyeste punktet under
   grunnflaten, og fundamentet når bakken på den lave siden.
3. Terrengvegetasjon på 3×3-tunet fjernes (`clear_settlement_foliage`); hogstplassens WorkArea-trær beholdes.
4. `WorldSettlementMarkers` og landsbyfolk bygges på den ferdige overflaten.

Save/load er uendret: meshet bygges én gang ved lasting med gårdene allerede på plass.

## Gyldige steder

Uten å flate ut eller senke kysten teller `packed_centers` disse stedene på 60×60 med fem spillere.
Alle er under 30°. Terskelen er ikke senket for å få flere.

| Seed | Steder |
|---|---|
| 1 | 37 |
| 2 | 52 |
| 3 | 31 |
| 42 | 44 |
| 777 | 52 |

`test_founding` sjekker at noen grunnlegger innen 80 måneder på seed 1. En ny 600-måneders kjøring
er ikke tatt i denne endringen.

## 600 måneder (terrassereglene, før #210)

`tools/simulate.sh --seed 1,2,3,42,777 --turns 600`. Kart 60×60, fem spillere. Motorreglene holdt
i alle fem. Tallene er lavere enn baseline i `Simulering.md` (#113), der gårdene stod fra første
måned. Her går de første månedene med til å finne land. «Skip» teller med gave-færingen.
Tallene under er fra da gården ble flatet ut og bratte hyller senket.

| Seed | Grunnlagt (måned) | Folk | Skip bygd | Fast på sjøen | Avvist |
|---|---|---|---|---|---|
| 1 | 9, 15, 5, —, 8 | 293 | 21 | Ketill, forlis, `occupied` 1 | én |
| 2 | 14, 2, 7, 52, 17 | 353 | 24 | ingen | ingen |
| 3 | 53, 98, 46, 60, 8 | 186 | 20 | ingen | `too_close` / `occupied` |
| 42 | 11, 5, 8, 3, 10 | 347 | 21 | ingen | ingen |
| 777 | 5, 6, 26, 160, 3 | 248 | 23 | ingen | Flóki `too_close` 4, `occupied` 2 |

Seed 3 hadde 4 pakkede steder ved generering og likevel fem grunnleggelser. Ketill i seed 1 mistet
startskipet og fikk ingen gård. Det er ett av 25 startløp, ikke et mønster. To gårder døde ut etter
grunnleggelse (Hallvarðr i seed 3, Egill i seed 777). Ingen fikk en skjult gård.
