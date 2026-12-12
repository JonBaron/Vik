# R6 – Del de store testfilene (#161)

## World-scene

| Fil | Innhold |
|---|---|
| `tests/support/world_farmstead_harness.gd` | Felles boot/founding og geometri (kjøres ikke av CI) |
| `tests/test_world_farmsteads.gd` | Tun-plassering, ferdig overflate, foliage, naust, overlapp |
| `tests/test_world_farm_work.gd` | Arbeidsplasser, tegn, idle, rebuild |

To world-loads (ikke mange små filer). Setup-asserts bare i plasseringsfilen, så sjekkantallet er uendret.

## Simulering

| Fil | Innhold |
|---|---|
| `tests/test_simulation.gd` | Motorregler hver tur + balanse (3 seeds × 20 år) |
| `tests/test_simulation_reproducible.gd` | Samme seed → like snapshots |
| `tests/test_simulation_events.gd` | Events/JSONL + lang utforskning |

## AGENTS.md

Nye funksjoner får `test_<område>.gd`. Hotspot-listen er oppdatert etter R1–R6.
