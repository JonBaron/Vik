# Mat og befolkning

Issue #10. To regler gjør at bosetningene kan vokse i stedet for å dø ut.

## Bondeplassene følger befolkningen

Hver familie spiser `FOOD_PER_FAMILY` (1) korn per tur, og en bondeplass gir
`RESOURCES_PER_SLOT_PER_TURN` (3). Én gård føder altså tre familier.

Før fantes bare tre bondeplasser, altså mat til 9 familier. Når giftemål ga flere familier, sultet én
familie i hjel per tur til de var under 9 igjen.

Nå åpnes en ny gård for hver tredje familie (`SettlementEconomy.farmer_slots`): minst 3
(`BASE_FARMER_SLOTS`), opptil 8 (`ResourceConstants.FARMER_SLOTS`, `SlotFarmer` … `SlotFarmer8`).

| Familier | Åpne gårder | Mat per tur |
|---|---|---|
| 1–9 | 3 | 9 |
| 10–12 | 4 | 12 |
| 13–15 | 5 | 15 |
| 22–24 | 8 | 24 |

Krymper bosetningen, stenges gårdene som ikke lenger er åpne. AI-en legger til en gård når matlageret
er under 4 turers forbruk, og velger blant de åpne gårdene. Langhus-UI-et viser foreløpig bare de tre
første.

## Mannskap borte høyst én vinter

Bare menn som er hjemme kan gifte seg og få barn (`FamilyDemographics`). Før holdt AI-skipene seg ute
nesten hele tiden, så de fleste fedrene var borte, og det ble født for få barn.

Nå gjelder `VoyageRules`:

- Skip settes ikke ut, og AI-en bygger ikke nye skip, om vinteren.
- En ferd kan vare gjennom én vinter. Når høsten kommer igjen, snur skipet hjem.
- En mann som har vært borte et helt år (`FamilyCrew.away_all_year_ids`), gifter seg ikke og får ikke
  barn det året. Er han hjemme en del av året, teller han som hjemme.

## Målt effekt

Seed 1, 2 og 3, fem AI-bosetninger, 400 turer (50 år, 8 turer per år), `tools/simulate.sh`.
Folk per bosetning ved start er 24–29.

| | Folk per bosetning etter 50 år | Familier døde av sult (seed 1) |
|---|---|---|
| Før | 2–13 | 14 |
| Etter | 13–58 (12 av 15 vokser) | 0 |

Kortere ferder gir også mindre utforsket kart og færre kontakter mellom samfunnene innen 50 år.
Bosetninger som ligger lenger unna enn en halv ferd, nås ikke.

## Tester

- `test_voyage_and_farms.gd`: sesonger, når et skip snur hjem, hvem som regnes som borte et helt år,
  at gårdene følger befolkningen og at de stenges når bosetningen krymper.
- `test_simulation.gd`: bosetningene krymper ikke over 160 turer (sum folk ved slutt ≥ ved start).
