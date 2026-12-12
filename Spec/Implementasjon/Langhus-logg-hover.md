# Langhus-logg ved hover (#173)

Global Logg-knapp, ObserverLogPanel og F3 er fjernet. Hover på et langhus (etter
`can_inspect_world_node`) viser `ObserverLog.recent(player_id)` i eksisterende
`HoverTooltipPanel` (`WorldPointerController`).

- Siste 12 linjer; nyeste nederst.
- Oppdateres via `player_message_logged` mens panelet vises.
- Skjules når musen forlater langhuset eller et modal åpnes.
- Klikk på langhus er uendret. Ingen motor-/diskendring (#172 lesekontrakt).
