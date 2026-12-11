# Mannskap på skip

Mannskapet er knyttet til **rom**, og det er det eneste tallet spilleren trenger (#47):

    ett rom = ett årepar = to roere

Regelen ligger i `game_engine/ship/ship_crew_spec.gd` (`ShipCrewSpec`), skrogmålene i
`ShipDesignParams.calculate_dimensions`. Spillogikken, naustet, verdensskipene og skipstestscenen
bruker de samme tallene.

## Skrog

Et rom er omtrent en meter skrog med ett årepar. Lengden er `3,5 + 1,2 × rom` meter (stavnene
kommer i tillegg til rommene). Det treffer færingen (2 rom ≈ 5,9 m) og Osebergskipet
(15 rom ≈ 21,5 m). Bredden er 27 % av lengden opp til 2 rom og 23,3 % (Oseberg) for 3–4 rom. Deretter smalnes den lineært til 18,6 % (20 % smalere) fra og med 9 rom (#73), slik at 15 rom er ca. 21,5 × 4,0 m.

Skroget har akkurat `rom` årehull på hver side, ca. 1 m fra hverandre rundt midtskips. Alle skip
har årer, også på 1 rom.

## Mannskap

Mannskapet er roerne og en styrmann:

    mannskap = 2 × rom + 1

| Rom | Lengde | Årepar | Roere | Styrmann | Mannskap |
|---|---|---|---|---|---|
| 1 | 4,7 m | 1 | 2 | 1 | 3 |
| 2 | 5,9 m | 2 | 4 | 1 | 5 |
| 3 | 7,1 m | 3 | 6 | 1 | 7 |
| 4 | 8,3 m | 4 | 8 | 1 | 9 |
| 5 | 9,5 m | 5 | 10 | 1 | 11 |
| 6 | 10,7 m | 6 | 12 | 1 | 13 |
| 8 | 13,1 m | 8 | 16 | 1 | 17 |
| 10 | 15,5 m | 10 | 20 | 1 | 21 |

Spillet handler foreløpig om små skip, neppe over 10 rom. Det er ingen øvre grense i regelen.

Seilet håndteres av roerne. Det finnes ingen egne plasser forut eller ved masten.

## Fra husholdningene

Et skip legger ut med hele mannskapet. Folk hentes fra husholdningene (`FamilyCrew`, #16/#24):

- Alle over 13 år kan ro, kvinner og menn, flere fra samme husholdning. Det er ingen øvre alder.
- En person som allerede er ute, eller på vei hjem etter forlis, tas ikke ut på nytt. De frigjøres
  når skipet kommer hjem. Produksjonen på gården går som før.
- En færing (1 rom) seiles av én person. Større skip bruker fortsatt `2 × rom + 1`.
- Mangler det folk som kan ro, blir ikke skipet bygget av AI-en, og menneskespilleren kan ikke bygge
  det i naustet. Det sjekkes før ressursene trekkes.

**Ferder og vinter** (`VoyageRules`, #10): skip settes ikke ut om vinteren. En ferd kan vare gjennom
én vinter; når høsten kommer igjen, snur skipet hjem. Mannskapet er altså aldri borte to vintre. En
person som har vært borte et helt år, gifter seg ikke det året, og en mor som er borte føder ikke
(`FamilyCrew.away_all_year_ids`). Se `Mat-og-befolkning.md`.

Det er altså antall personer over 13 år som begrenser hvor mange skip som kan være ute samtidig. Ti
slike personer kan ha to båter på 2 rom ute samtidig (5 + 5), eller én på 4 rom (9).

## Hva som vises

`ShipCrewPlacer` plasserer mannskapet:

- **Roere** sitter ved hvert årepar, med ansiktet akterover.
- **Styrmann** står akter ved styreåra.

Alle figurer står med fotsålene på dekk. En sittende figur sitter på sin egen kiste («Seat» i
`HumanGenerator`), som går fra fotsålene til setet og bare vises i sittende positurer. Roerne heves
ikke, så årene ligger flatt fra hendene gjennom åregaffelen.

Hver figur har en `crew_priority`: roerne par for par fra midten og utover, så styrmannen. Er det
færre menn om bord enn plasser (for eksempel etter forlis), er det folk ved årene som prioriteres.

Skip med familiemannskap, det vil si spillerens og AI-spillernes skip, viser de faktiske mennene
(`apply_family_roster`). `man_stations` skjuler plasser uten mann, med årene, så årene følger
de synlige roerne. Fremmede skip viser anonyme figurer.

Skipstestscenen (`dev_tools/ship_test.tscn`) viser samme mannskap som et husholdningsskip i spillet.
Knappen «Mannskap» slår figurene PÅ/AV. Infopanelet viser rom, årepar og mannskap, og naustet viser
de samme tallene.

## Videre (ikke implementert)

- Forlis: utfall for mannskapet hører til #17. I dag kommer mennene hjem igjen.

## Tester

`prototype/tests/test_ship_crew.gd` sjekker:

- ett årepar og to roere per rom, mannskap `2 × rom + 1`, roerne først;
- skroglengden (`3,5 + 1,2 × rom`, 15 rom = Oseberg);
- at hvert årepar har roere, at alle årer er ute, og at årene står ca. 1 m fra hverandre (1–10 rom);
- at et skip med familiemannskap bare viser de faktiske mennene.

`test_sea_chest.gd` sjekker at sittende figurer har egen kiste fra fotsålene til setet, og at alle står
på dekk. `test_ship_rom_model.gd` sjekker at årene ligger flatt (under 50°) og at testscenen og naustet
viser samme rom, årepar og mannskap.

`test_family_crew.gd` og `test_shipwreck_crew.gd` sjekker uttaket fra husholdningene.

`test_ship_test_scene_crew.gd` bygger testscenen og et skip med familiemannskap for 1–13 rom og
sjekker at de viser de samme plassene, roerne og årene.
