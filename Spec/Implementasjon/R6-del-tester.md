# R6 – Del de store testfilene (#161)

Utkast. Plan:

- `test_simulation.gd` → motorregler/balanse, reproduserbarhet, events/utforskning (få filer, samme sjekker).
- `test_world_farmsteads.gd` → plassering/tun og arbeidsplasser/tegn (to world-scene-grupper, ikke mange små).
- Felles hjelpere i base-script som ikke kjøres av CI.
- Oppdater AGENTS.md: nye funksjoner får `test_<område>.gd`; fjern de gamle hotspotene etter split.
