# R4 – Lagring og hendelser uten felles lister (#159)

## Lagring

`SaveSystem._serialize_game_state` og `GameState.apply_loaded_state` delegerer til `SaveSections`
(`game_engine/save/`). Hvert område har egen fil:

| Seksjon | Fil | Nøkler |
|---|---|---|
| Tur | `turn_save_section.gd` | `tick_count`, `season` |
| Lokal spiller | `local_player_save_section.gd` | `resources`, `langhus_population`, `active_langhus_slots`, `ship_colors`, `families`, `family_serial` |
| Flåte | `fleet_save_section.gd` | `fleet` |
| Utforskning | `exploration_save_section.gd` | `exploration` |
| Settlementer | `settlements_save_section.gd` | `family_states`, `settlement_honor` |

Skriverekkefølge og innlastingsrekkefølge matcher pre-R4. Nye felt legges bare i områdets fil.
Regresjon: `tests/fixtures/save_pre_r4.json` + `tests/test_save_sections.gd`.

## Hendelser

`Events` (`game_engine/event/events.gd`) velger type og videresender:

- `trade_event.gd` – Handel
- `raid_event.gd` – Plyndrere
- `work_seekers_event.gd` – Arbeidssøkere

Ny hendelsestype = ny fil + én gren i dispatcher. RNG-rekkefølge uendret; sim-CSV seed 1,2,3 × 400 turer skal være byte-identisk.
