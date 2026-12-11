# Mannskap på skip

Mannskapet er knyttet til **rom**. Regelen ligger i `game_engine/ship/ship_crew_spec.gd` (`ShipCrewSpec`). Både spillogikken og
fremstillingen bruker den, så tallene i UI, krav ved avreise og figurene på skipet henger sammen.

## Fullt mannskap

Fullt mannskap er hvor mange som er om bord når alle plasser er besatt:

| Rom | Årehull | Styrmenn | Roere (årepar) | Forut | Ved masten | Totalt |
|---|---|---|---|---|---|---|
| 1 | 2 | 1 | 2 (1) | 0 | 0 | 3 |
| 2 | 3 | 1 | 4 (2) | 0 | 0 | 5 |
| 3 | 8 | 1 | 6 (3) | 0 | 0 | 7 |
| 4 | 10 | 1 | 8 (4) | 1 | 1 | 11 |
| 5 | 12 | 1 | 10 (5) | 1 | 2 | 14 |
| 6 | 14 | 1 | 12 (6) | 1 | 3 | 17 |
| 7 | 16 | 2 | 14 (7) | 2 | 4 | 22 |
| 8 | 17 | 2 | 16 (8) | 2 | 5 | 25 |

Generelt:

- Styrmenn: `1 + rom / 7`.
- Årepar med roere: ett per rom (#47). Skroget har flere årehull enn rom
  (`ShipDesignParams.oar_pairs_for_rom`); de øvrige står tomme. Spillet handler foreløpig om små
  skip, neppe over 10 rom og 10 bemannede årepar.
- Forut: ingen under 4 rom, ellers `1 + rom / 7`.
- Ved masten: `rom − 3`, aldri under 0.

Seilet trenger folk fra 4 rom. Mindre båter ros, eller seiles av roerne selv.

## Minste mannskap

Et skip trenger **minste mannskap** for å legge ut: alle årepar besatt og en styrmann, altså
`2 × rom + 1`. Det er samme mannskap som husholdningsskipene seiler med. Mannskapet hentes fra husholdningene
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
med 10 husholdninger kan ha to båter på 2 rom ute samtidig (5 + 5), eller én på 4 rom (9).

**Hvorfor ikke fullt mannskap som krav:** Forut og ved masten er ikke nødvendig for å ro skipet.
Fullt mannskap viser hva skipet *kan* ta. Minste mannskap er det samfunnet *må* stille.

## Hva som vises

`ShipCrewPlacer` plasserer hele mannskapet:

- **Styrmann** akter ved styreåra. En eventuell andre styrmann står ved siden av.
- **Roere** sitter på de midterste åreplassene. Plassene lengst akter og lengst forut står tomme,
  og bare årer med roer stikkes ut.
- **Forut**: den første peker fremover, den neste står like akter for ham.
- **Ved masten**: på midtlinjen, vekselvis foran og bak masten.

Hver figur har en `crew_priority`, som er rekkefølgen plassene fylles i: roerne par for par fra
midten og utover, så styrmannen, forut, mast, og til slutt andre styrmann. Folk ved årene kommer
altså først.

Skip med familiemannskap, det vil si spillerens og AI-spillernes skip, viser bare de faktiske mennene
(`apply_family_roster`). De settes på plassene i prioritert rekkefølge, og `man_stations` skjuler
resten av figurene med kister og årer, så årene følger de synlige roerne. Et skip på 4 rom med minste
mannskap viser altså åtte roere på de fire midterste årparene og styrmannen. Fremmede skip viser fullt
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
- at minste mannskap ikke er større enn fullt, og at det bemanner alle årepar (roerne først);
- antall figurer per rolle for 1–8 rom;
- at roerne sitter midt i skipet og at det er én åre ute per roer;
- at et skip med familiemannskap bare viser de faktiske mennene.

`test_family_crew.gd` sjekker uttaket fra husholdningene.

`test_ship_test_scene_crew.gd` bygger testscenen og et skip med familiemannskap for 1–13 rom og
sjekker at de viser de samme plassene, roerne og årene.
