# Fiske

Skip har tre oppgaver: handel, oppdagelse og fiske. Fiske gir mat ut over det gårdene kan gi.
Gårdene har et tak på åtte (24 familier, se `Mat-og-befolkning.md`).

## Regler (`FishingRules`)

- Fisk (`ResourceConstants.Id.FISH`) er mat. Familiene spiser fisk først og så avling
  (`ResourceConstants.FOOD_IDS`). Mat handles ikke.
- Et fiskeskip seiler til et fiskefelt mellom 3 og 8 ruter fra bygda (`MIN_DISTANCE`, `MAX_DISTANCE`)
  og fisker der i 3 måneder (`FISHING_TURNS`). Det fanger 2 fisk per rom per måned
  (`FISH_PER_ROM_PER_TURN`), men aldri mer enn det er plass til i lasten.
- Skipet seiler hjem når tiden er ute eller lasten er full, losser fangsten og hviler 1 måned
  (`REST_TURNS`) før neste tur. Et handelsskip hviler 4 måneder.
- Fiskeskip følger de samme reglene for sesong og vinter som andre skip (`VoyageRules`).

## AI (`AiFishing`)

- Når et skip skal ut, velger AI-en fiske hvis maten på lager pluss det skipene som alt fisker
  fanger på et år, er mindre enn ett års forbruk (`choose_task`). Robåter fortsetter å fiske
  også med litt overskudd (under to års mat); seilskip går til handel/utforskning når maten
  er dekket (#119).
- Fiskefeltet (`choose_ground`) er det nærmeste kjente vannet innen avstanden. Åpent hav
  foretrekkes framfor kyst, og et felt et synlig skip ligger på, velges ikke. Et skjult skip
  flytter ikke feltet. Skipet holder på feltet (`ShipUnit.explore_target`) gjennom turen.

## Målt effekt

`tools/simulate.sh`, seed 1, 2, 3, 42 og 777, 50 år (600 turer), snitt over seedene.

| | Uten fiske | Med fiske |
|---|---|---|
| Døde av sult | 9,6 | 0 |
| Folk etter 50 år (start 136) | 373 | 375 |
| Bygder uten kontakt (av 5) | 0,6 | 0,6 |
| Besøk av egne skip hos andre | 121 | 79 |

## Tester

- `test_fishing.gd`: fangst per rom, hjemreise etter tre måneder eller med full last, at oppgaven
  lagres, valg av oppgave og fiskefelt, og at fisk spises før avling.
