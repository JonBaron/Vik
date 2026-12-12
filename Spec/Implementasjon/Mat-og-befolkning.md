# Mat og befolkning

Issue #10. To regler gjør at bosetningene kan vokse i stedet for å dø ut.

## Bondeplassene følger befolkningen

Én tur er én måned (12 turer per år, `TurnClock`). Hver familie spiser `FOOD_PER_FAMILY_PER_YEAR` (8)
korn per år, fordelt jevnt på månedene (`SettlementEconomy.food_needed`), og en bondeplass gir
`RESOURCES_PER_SLOT_PER_TURN` (2) per måned, 24 per år. Én gård føder altså tre familier.

Før fantes bare tre bondeplasser, altså mat til 9 familier. Når giftemål ga flere familier, sultet én
familie i hjel per runde til de var under 9 igjen.

Nå åpnes en ny gård for hver tredje familie (`SettlementEconomy.farmer_slots`): minst 3
(`BASE_FARMER_SLOTS`), opptil 8 (`ResourceConstants.FARMER_SLOTS`, `SlotFarmer` … `SlotFarmer8`).

| Familier | Åpne gårder | Mat per år |
|---|---|---|
| 1–9 | 3 | 72 |
| 10–12 | 4 | 96 |
| 13–15 | 5 | 120 |
| 22–24 | 8 | 192 |

Krymper bosetningen, stenges gårdene som ikke lenger er åpne. AI-en legger til en gård når matlageret
er under et halvt års forbruk (`FOOD_BUFFER_PER_FAMILY`), og velger blant de åpne gårdene. Langhus-UI-et viser foreløpig bare de tre
første.

## Mannskap borte høyst én vinter

Bare menn som er hjemme kan gifte seg og få barn (`FamilyDemographics`). Før holdt AI-skipene seg ute
nesten hele tiden, så de fleste fedrene var borte, og det ble født for få barn.

Nå gjelder `VoyageRules`:

- Skip settes ikke ut, og AI-en bygger ikke nye skip, om vinteren.
- En ferd kan vare gjennom én vinter. Når høsten kommer igjen, snur skipet hjem.
- En person over 13 år som har vært borte et helt år (`FamilyCrew.away_all_year_ids`), gifter seg ikke
  det året. En mor som er borte, føder ikke. Er de hjemme en del av året, teller de som hjemme.

## Målt effekt

Seed 1, 2 og 3, fem AI-bosetninger, 400 turer (50 år, da med 8 turer per år), `tools/simulate.sh`.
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
- `test_simulation.gd`: bosetningene krymper ikke over 20 år (sum folk ved slutt ≥ ved start).

Taket på åtte gårder løses ikke med flere gårder, men med fiske: se `Fiske.md`.

## Start med én familie

Hver spiller starter med én familie (`SettlementEconomy.START_FAMILIES`) om bord i en færing
(`GameState.spawn_starter_boats`). Gården finnes ikke ennå. Se `Grunnleggelse.md`. Det gjelder også spilleren.

- En færing seiles av én person (`FamilyCrew.STARTER_BOAT_ROM`), så familien kan fiske og lete etter
  naboer. Alle over 13 år kan ro, flere fra samme husstand. Større skip krever fortsatt `2 × rom + 1`.
- Søsken og søskenbarn gifter seg ikke, så en bygd vokser bare med folk utenfra. Halvparten av
  besøkene fra fremmede skip har med nybyggere (`Events.SETTLER_CHANCE`, hendelsen «Folk søker ly»),
  også når bygda ikke har noe å betale med. AI-en tar imot dem når den har mat for et halvt år til
  alle familiene, nybyggerne medregnet, og minst 3 ære. Æren brukes ikke opp. Uten æren blir de
  avvist, også om maten strekker til, og et ja fra spilleren legger ikke til en familie.

Målt med `tools/simulate.sh`, seed 1, 2, 3, 42 og 777, 50 år: folk går fra 22 til 504 i snitt (mellom 385
og 561), alle bygder vokser, og ingen sulter. Det første skipet ut over færingen bygges i år 7–23.
Bygdene har da flere båter. De fleste er 2 rom, og noen når 3 eller 4 rom.

Med terskelen på 3, samme seeds og 600 måneder: 24 av 25 bygder vokser. I seed 3 dør Yngvarr (4 → 0 innen år 5) etter at æren allerede er 4–8, så terskelen var åpen. På main uten terskelen dør Hallvarðr i samme seed. Terskelen beholdes.
