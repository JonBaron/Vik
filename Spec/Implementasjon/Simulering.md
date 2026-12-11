# Simulering (AI-only, headless)

Issue #6. `GameSimulation` (`prototype/game_engine/simulation/game_simulation.gd`) spiller et helt
AI-only-spill uten verdensscene: verdensgenerering, AI-turer, økonomi, familier og skip kjører bare i
motoren. Den brukes av `tests/test_simulation.gd` og av konsollmodus.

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
`STILLE` hvis ingenting har endret seg de siste 5 årene (60 turer, fastlåst AI).

## Hendelsesfil (JSONL)

Hver linje er ett JSON-objekt med `type`. Første linje beskriver spillet, siste linjer oppsummerer
hver bosetning:

| `type` | Felt |
|---|---|
| `game` | `seed`, `grid`, `players`, `turns`, `year`, `ships_spawned`, `ships_wrecked`, `violations`, `game_over` |
| `ship_built` | `player` (eller `outside` for fremmede skip), `ship`, `rom` |
| `shipwrecked` | `player`, `ship`, `rom` |
| `population` | `player`, `change` (familier), `families`, `crops` etter turen |
| `contact` | `player`, `other` – første kontakt, én gang per retning |
| `game_over` | `reason` |
| `log` | `text` – linje fra observatørloggen, med AI-beslutninger og begrunnelser |
| `summary` | `player`, `name`, `people_start/end/min`, `families_end/lost/gained`, `ships_built/wrecked/end`, `explored_tiles`, `contacts`, `first_contact_tick`, `resources_end`, `resources_max` |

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

## Tester

`test_simulation.gd` spiller tre seeds i 20 år (240 turer) og sjekker motorregler hver tur (ingen negative
beholdninger, unike skip-id-er, skip på vann, last innenfor kapasitet, gjensidige kontakter), at
spillet ikke er over, at skip bygges og frakter last, at ingen AI står stille i 10 år, og at samme
seed gir samme spill. Den sjekker også `--players`, at hendelsene stemmer med tellerne og at
JSONL-filen kan leses.
