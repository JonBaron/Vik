# Simulering (AI-only, headless)

Issue #6. `GameSimulation` (`prototype/game_engine/simulation/game_simulation.gd`) spiller et helt
AI-only-spill uten verdensscene: verdensgenerering, AI-turer, økonomi, familier og skip kjører bare i
motoren. Den brukes av `tests/test_simulation*.gd` og av konsollmodus.

## Konsollmodus

```bash
GODOT=/sti/til/Godot_v4.7.2-stable tools/simulate.sh --seed 1,2,3 --turns 600 \
    --players 4 --csv logs/sim/run.csv --events logs/sim/run.jsonl
```

| Valg | Betydning |
|---|---|
| `--seed N[,N...]` | Verdensseed; flere seeds gir én tabell per seed og en sammendragstabell |
| `--turns N` | Turer per spill (12 turer per år, én tur = én måned; standard 240) |
| `--grid N` | Kartstørrelse |
| `--players N` | Antall AI-bosetninger (standard: kart / 10 − 1; færre om kartet ikke har plass) |
| `--csv PATH` | Én rad per spiller og tur |
| `--events PATH` | Hendelser og oppsummering per bosetning som JSON-linjer |
| `--log` | Skriver observatørloggen (alle AI-handlinger) til konsollen |

Med flere seeds får filene seeden i navnet (`run_1.jsonl`). Exit-koden er 1 hvis en motorregel ble
brutt.

Etter tabellen per år skrives én linje per bosetning: folk ved start, slutt og minimum, familier
(tapt og fått), skip bygd og igjen, forlis, utforskede ruter, kontakter, tur for første kontakt, og
`STILLE` hvis ingenting har endret seg de siste 5 årene (60 turer, fastlåst AI). To linjer under
den gir første nye skip, største rom, flåten, mannskap, ferder, ære, ekteskap, sult og byggeavslag.

## Hendelsesfil (JSONL)

Hver linje er ett JSON-objekt med `type`. Første linje beskriver spillet, siste linjer oppsummerer
hver bosetning:

| `type` | Felt |
|---|---|
| `game` | `seed`, `grid`, `players`, `turns`, `year`, `ships_spawned`, `ships_wrecked`, `violations`, `game_over` |
| `ship_built` | `player` (eller `outside` for fremmede skip), `ship`, `rom` |
| `shipwrecked` | `player`, `ship`, `rom`, og `died`/`survived` når forlisloggen sa hvor mange som omkom |
| `voyage` | `player`, `ship`, `rom`, `task`, `kind` (`fish`/`trade`/`explore`), `fresh` – ett avgangstidspunkt. `explore` betyr at det ikke fantes en kjent fremmed bygd å seile til |
| `honor` | `player`, `amount`, `source`, `kind` (`fish`/`discovery`/`trade`/`contact`/`other`). Lest fra `[Ære]`-linjen; hjemkomst skiller fisk, oppdagelse og handel på beløpet 1, 2 og 3 |
| `family` | `player`, `kind` (`marriage`/`birth`/`death`), `person_id`. Lest fra `[Familie]` |
| `starvation` | `player`. Én familie døde av sult |
| `build_refused` | `player`, `reason` (`resources`/`crew`/`berth`) |
| `population` | `player`, `change` (familier), `families`, `crops` etter turen |
| `contact` | `player`, `other` – første kontakt, én gang per retning |
| `game_over` | `reason` |
| `log` | `text` – linje fra observatørloggen, med AI-beslutninger og begrunnelser |
| `summary` | raden under, pluss `resources_end` og `resources_max` |

`summary` per bygd har i tillegg til folketall, familier, skip, kart og kontakt:

| Felt | Betydning |
|---|---|
| `first_ship_tick` / `first_ship_rom` | Første skip bygd etter startfæringen (`tick > 0`). `-1` / `0` om ingen ble bygd |
| `max_rom` | Største rom blant skip som ble bygd, færingen medregnet |
| `fleet_roms` / `ships_at_sea` | Romtallene som ligger igjen, og hvor mange av dem som er ute |
| `voyages` | Avgangene, fordelt på `fish`, `trade` og `explore` |
| `voyage_months` | Skips-måneder ute: `fish`, `trade`, `explore`, `return` |
| `crew_aboard_end` / `crew_seats_end` / `rowers_end` | Mannskap ute, seter ute, og roere i bygda ved slutt |
| `crew_use_end` / `crew_use_mean` | Roere ute delt på roere tilgjengelig, ved slutt og som snitt over turer med minst én roer |
| `build_refusals` | `resources`, `crew`, `berth` |
| `honor` | `fish`, `discovery`, `trade`, `contact`, `other` – summen skal være æresbeholdningen |
| `marriages` / `births` / `deaths` | Ekteskap, fødsler og naturlige dødsfall |
| `starvation` / `wreck_deaths` | Familier døde av sult, og personer omkommet i forlis |
| `food_min` / `food_end` | Mat (alt i `FOOD_IDS`) på det laveste og ved slutt |
| `resources_min` | Laveste beholdning av hver ressurs. Negativ verdi er et regelbrudd |

CSV-raden har i tillegg `ships_at_sea`, `crew_aboard`, `crew_seats` og `rowers`.

Målingen leser tilstand og logglinjer som allerede finnes. Den endrer ikke spillregler. Noe telles likevel ikke rent:

- En ferd som starter som handel og siden legger om til utforskning, forblir `trade` i `voyages`. Månedene den seiler mot et utforskningsmål, ligger i `voyage_months.explore`.
- Hjemkomst-æren sier «hjemkomst» i loggen. Fisk, oppdagelse og handel skilles bare fordi beløpet er 1, 2 eller 3.
- Setene er fulle når skipet er ute, fordi utsetting krever fullt mannskap. `crew_use_*` er andelen av roerne som er ute, ikke ledig plass om bord.
- Et byggeavslag som ikke logger ressurser, mannskap eller manglende kaiplass, blir ikke telt.

Alle hendelser har `tick`, `year` og `season`.

## Slik analyserer en agent en kjøring

1. Kjør flere seeds med samme antall turer, før og etter en endring, og sammenlign sammendragene.
2. Se på `summary`-linjene først: synker `people_end` mot 0, eller vokser `resources_max` uten grense?
   Er `first_contact_tick` `-1`? Står noen `STILLE`?
3. Gå til hendelsene rundt problemet. For eksempel hører `population` med negativ `change` og lav
   `crops` til sult, og `log`-linjene samme tur forklarer hva AI-en valgte.
4. Med `jq`:

   ```bash
   jq -c 'select(.type=="summary")' logs/sim/run.jsonl
   jq -c 'select(.type=="population" and .change<0) | [.tick,.player,.crops]' logs/sim/run.jsonl
   jq -r 'select(.type=="log" and .tick==120) | .text' logs/sim/run.jsonl
   ```

5. Endre AI-policy eller regler i motoren (`game_ai/`, `game_engine/`), ikke ved å gi gratis
   ressurser. Lås forbedringen med en sjekk i `test_simulation.gd`.

## Kommandoer (#132)

Menneske og AI bruker `GameState.perform_action`. `PlayerCommand` avviser ugyldig eier, ukjent id,
stengt slot, negativt beløp, duplikat, for lite ressurser og for lite mannskap, og endrer ikke
tilstanden når den sier nei. Betalt skipsbygging og utsetting går samme vei. Byttehandel (#112) og
opphugging (#118) blir i sine egne operasjoner.

## Baseline (#113)

Tallene under er kjørt med målingen i `96f01f1` på reglene i `0a1f032` (main etter #141). Del A av
#103 er allerede med. Commit før del A er `1a989fb`. Denne baseline er grunnlaget senere oppgaver
sammenligner mot, ikke en kjøring fra før æren ble innført.

Kartet er 60×60 med fem bygder, standarden når `--players` utelates. 12 turer er ett år.
Kalenderåret ved slutt er 51 etter 600 turer og 101 etter 1200, fordi år 1 er det første året.
Motorreglene holdt i alle ti kjøringene, og ingen ressurs gikk under 0.

```bash
tools/simulate.sh --seed 1,2,3,42,777 --turns 600 \
    --csv logs/sim/y50.csv --events logs/sim/y50.jsonl
tools/simulate.sh --seed 1,2,3,42,777 --turns 1200 \
    --csv logs/sim/y100.csv --events logs/sim/y100.jsonl
```

Rå CSV og JSONL er kjørefiler. Sammendraget som skal sammenlignes, ligger i
`Spec/Implementasjon/baseline-113.json`.

| Turer | Seed | Folk | Skip | Bygd | Forlis | Sult | Største rom | Uten kontakt |
|---|---|---|---|---|---|---|---|---|
| 600 | 1 | 322 | 50 | 183 | 25 | 0 | 3 | 0 |
| 600 | 2 | 305 | 33 | 138 | 19 | 0 | 4 | 2 |
| 600 | 3 | 452 | 59 | 159 | 22 | 1 | 4 | 0 |
| 600 | 42 | 422 | 55 | 161 | 21 | 0 | 4 | 1 |
| 600 | 777 | 756 | 93 | 216 | 28 | 0 | 3 | 0 |
| 1200 | 1 | 594 | 80 | 431 | 147 | 14 | 4 | 0 |
| 1200 | 2 | 598 | 73 | 351 | 100 | 11 | 5 | 0 |
| 1200 | 3 | 690 | 66 | 374 | 115 | 19 | 6 | 0 |
| 1200 | 42 | 802 | 91 | 414 | 137 | 9 | 5 | 0 |
| 1200 | 777 | 911 | 101 | 488 | 195 | 29 | 6 | 0 |

«Bygd» teller også startfæringen og fremmede skip. Første *nye* skip, etter færingen, er alltid et
2-roms skip, mellom tur 60 og 289, der en bygd i det hele tatt får bygget.

Dårligste seed etter folketall er seed 2 ved 600 turer (305) og seed 1 ved 1200 (594). Seed 3
mister bygder: Hallvarðr dør av sult uten å bygge et nytt skip, og Helgi, som først bygger på tur
289, er også borte ved 1200 turer. De andre seedene har folk igjen i alle fem bygdene.
Kontakt som mangler ved 600 turer (Ketill og Flóki på seed 2, Ragnarr på seed 42) er på plass ved
1200.

Mannskap er det som stopper bygging: 8360 mannskapsavslag og 2537 ressursavslag på 600 turer, 18210
og 3268 på 1200. Ingen avslag skyldes manglende kaiplass. Av roerne er typisk rundt 60 % ute
(median 0,59 etter 600 turer og 0,66 etter 1200). Setene på skip som er ute, er fulle.
Hjemreise utgjør de fleste skips-månedene. Æren stemmer med beholdningen. `other` er 0, så
beløpene 1, 2, 3 og 5 lot seg lese som fiske, oppdagelse, handel og første kontakt.

## Tester

`test_simulation.gd` spiller tre seeds i 20 år (240 turer) og sjekker motorregler hver tur (ingen negative
beholdninger, unike skip-id-er, skip på vann, last innenfor kapasitet, gjensidige kontakter), at
spillet ikke er over, at skip bygges og frakter last, at ingen AI står stille i 10 år, og at samme
seed gir samme spill. Den sjekker også `--players`, at hendelsene stemmer med tellerne, at
JSONL-filen kan leses, og at målingen for flåte, ære og ressurser stemmer med hendelsene.
