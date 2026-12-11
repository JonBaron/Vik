# Mannskap på skip

Mannskapet er knyttet til **rom**. Regelen ligger i `game_engine/ship/ship_crew_spec.gd` (`ShipCrewSpec`). Både spillogikken og
fremstillingen bruker den, så tallene i UI, krav ved avreise og figurene på skipet henger sammen.

## Fullt mannskap

Fullt mannskap er hvor mange som er om bord når alle plasser er besatt:

| Rom | Årehull | Styrmenn | Roere (årepar) | Forut | Ved masten | Totalt |
|---|---|---|---|---|---|---|
| 1 | 2 | 1 | 4 (2) | 0 | 0 | 5 |
| 2 | 3 | 1 | 6 (3) | 0 | 0 | 7 |
| 3 | 8 | 1 | 12 (6) | 0 | 0 | 13 |
| 4 | 10 | 1 | 14 (7) | 1 | 1 | 17 |
| 5 | 12 | 1 | 18 (9) | 1 | 2 | 22 |
| 6 | 14 | 1 | 20 (10) | 1 | 3 | 25 |
| 7 | 16 | 2 | 24 (12) | 2 | 4 | 32 |
| 8 | 17 | 2 | 26 (13) | 2 | 5 | 35 |

Generelt:

- Styrmenn: `1 + rom / 7`.
- Årepar med roere: midt mellom ett per rom og alle årehullene, `rom + ⌈(årehull − rom) / 2⌉`.
  Skroget har flere årehull enn rom (`ShipDesignParams.oar_pairs_for_rom`). Med alle besatt (som
  før) ble skipet overfylt, og med bare ett par per rom (første versjon av #28) ble det for glissent.
- Forut: ingen under 4 rom, ellers `1 + rom / 7`.
- Ved masten: `rom − 3`, aldri under 0.

Seilet trenger folk fra 4 rom. Mindre båter ros, eller seiles av roerne selv.

## Minste mannskap

Et skip trenger **minste mannskap** for å legge ut: én styrmann og én mann per rom, altså
`rom + 1`. Da ror de med færre årer, eller seiler. Mannskapet hentes fra husholdningene
(`FamilyCrew`, #16/#24):

- Én voksen mann (18–65 år) per husholdning, på tvers av alle skip som er ute.
- Mennene er borte mens skipet er ute og frigjøres når det kommer hjem. Produksjonen på gården går
  som før.
- Mangler det menn, blir ikke skipet bygget av AI-en, og menneskespilleren kan ikke bygge det i
  naustet. Det sjekkes før ressursene trekkes.

**Ferder og vinter** (`VoyageRules`, #10): skip settes ikke ut om vinteren. En ferd kan vare gjennom
én vinter; når høsten kommer igjen, snur skipet hjem. Mannskapet er altså aldri borte to vintre. En
mann som har vært borte et helt år, gifter seg ikke og får ikke barn det året
(`FamilyCrew.away_all_year_ids`). Se `Mat-og-befolkning.md`.

Det er altså antall husholdninger som begrenser hvor mange skip som kan være ute samtidig. En landsby
med 6 husholdninger kan ha to båter på 2 rom ute samtidig (3 + 3), eller én på 5 rom.

**Hvorfor ikke fullt mannskap som krav:** Med én mann per husholdning ville et skip på 2 rom (7 mann)
bruke hele landsbyen, og et skip på 8 rom (35 mann) ville være umulig for alle samfunn i
spillet. Fullt mannskap viser hva skipet *kan* ta. Minste mannskap er det samfunnet *må* stille.

## Hva som vises

`ShipCrewPlacer` plasserer hele mannskapet:

- **Styrmann** akter ved styreåra. En eventuell andre styrmann står ved siden av.
- **Roere** sitter på de midterste åreplassene. Plassene lengst akter og lengst forut står tomme,
  og bare årer med roer stikkes ut.
- **Forut**: den første peker fremover, den neste står like akter for ham.
- **Ved masten**: på midtlinjen, vekselvis foran og bak masten.

Hver figur har en `crew_priority`, som er rekkefølgen plassene fylles i: styrmann, roerne par for
par fra midten og utover, forut, mast, og til slutt andre styrmann.

Skip med familiemannskap, det vil si spillerens og AI-spillernes skip, viser bare de faktiske mennene
(`apply_family_roster`). De settes på plassene i prioritert rekkefølge, og `man_stations` skjuler
resten av figurene med kister og årer, så årene følger de synlige roerne. Et skip på 4 rom med minste
mannskap viser altså styrmann og fire roere på de to midterste årparene. Fremmede skip viser fullt
mannskap.

Skipstestscenen (`dev_tools/ship_test.tscn`) bruker samme `man_stations` (issue #47). Knappen
«Mannskap» veksler mellom `Fullt` (alle plasser, standard), `Spill` (som et husholdningsskip i
spillet, `FamilyCrew.required_count`) og `AV`. Infopanelet viser `Mannskap: N i spillet (fullt: M)`.

Naustet viser årepar med roere og `Mannskap: minste (fullt …)`.

## Videre (ikke implementert)

- Flere menn enn minstemannskapet, opp til fullt, når landsbyen har ledige menn. Mer mannskap gir
  raskere roing og bedre forsvar.
- Forlis: utfall for mannskapet hører til #17. I dag kommer mennene hjem igjen.
- Båter på 1 rom har ennå ingen årer i modellen (årer lages fra 2 rom).

## Tester

`prototype/tests/test_ship_crew.gd` sjekker:

- tabellen over;
- at minste mannskap ikke er større enn fullt;
- antall figurer per rolle for 1–8 rom;
- at roerne sitter midt i skipet og at det er én åre ute per roer;
- at et skip med familiemannskap bare viser de faktiske mennene.

`test_family_crew.gd` sjekker uttaket fra husholdningene.

`test_ship_test_scene_crew.gd` bygger testscenen og et skip med familiemannskap for 1–13 rom og
sjekker at de viser de samme plassene, roerne og årene.
