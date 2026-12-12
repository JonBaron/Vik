# Langhus-logg ved hover (#173)

Utkast. Plan:

- Fjern global Logg-knapp, ObserverLogPanel og F3-snarvei.
- Ved hover på langhus (etter `can_inspect_world_node`) vis `ObserverLog.recent(player_id)` i eksisterende hover-tooltip.
- Oppdater ved `player_message_logged` mens panelet vises; skjul når musen forlater langhuset.
- Ingen motor-/diskendring; lesekontrakt fra #172.
