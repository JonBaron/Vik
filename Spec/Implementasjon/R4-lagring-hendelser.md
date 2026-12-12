# R4 – Lagring og hendelser uten felles lister (#159)

Utkast. Plan:

- `SaveSystem._serialize_game_state` / `GameState.apply_loaded_state` blir en liste med seksjoner
  (tur, lokal spiller, flåte, utforskning, settlementer) som skriver/leser eksisterende nøkler.
- `Events` videresender til `trade_event.gd`, `raid_event.gd`, `work_seekers_event.gd`.
- Lagringsformat og hendelses-RNG uendret; sim-CSV seed 1,2,3 × 400 turer skal være byte-identisk.
