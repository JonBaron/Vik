<!-- SPEC_TILSTANDER.md -->
# Tilstander og livssyklus (v0.1)

## App-fokus (kritisk)
Spillet må reagere på disse hendelsene (navn varierer per plattform):
- `FOCUS_GAINED` (app blir aktiv i forgrunn)
- `FOCUS_LOST` (app mister fokus / går i bakgrunn)
- `TICK` (periodisk intern oppdatering mens app er i fokus, f.eks. hver 1s)

### Regel: Produksjon
- Produksjon kan bare foregå under `IN_FOCUS`.
- Når `FOCUS_LOST` skjer: produksjon settes til 0 umiddelbart.

### Regel: Sløving og forfall
Når `FOCUS_LOST` skjer, starter en “fraværsperiode” som måles i sekunder.

Parametre (kan tunes):
- `GRACE_SECONDS = 15`
- `SLOTH_START_SECONDS = 15`
- `DECAY_START_SECONDS = 120` (2 min)
- `DECAY_HEAVY_SECONDS = 1200` (20 min)

Ved `FOCUS_GAINED` beregnes `absence = now - last_focus_lost_time` og følgende effekter brukes:

#### Nivå 0: Ingen effekt
- Hvis `absence <= GRACE_SECONDS`: ingen sløving, ingen forfall.

#### Nivå 1: Sløving
- Hvis `GRACE_SECONDS < absence < DECAY_START_SECONDS`:
  - Ressursproduksjon har vært 0 (uansett).
  - Moral reduseres litt (se moral-regler).

#### Nivå 2: Lett forfall
- Hvis `DECAY_START_SECONDS <= absence < DECAY_HEAVY_SECONDS`:
  - Moral faller merkbart.
  - Bygninger får “slitasje”.
  - Åkrer får “ugress”.
  - Lager får “svinn” av mat (litt).

#### Nivå 3: Tungt forfall
- Hvis `absence >= DECAY_HEAVY_SECONDS`:
  - Stor moralsk knekk.
  - Bygninger kan få “skade” som krever reparasjon før full drift.
  - Skip/prosjekter “stopper opp” og må “restartes”.
  - Mat-svinn øker.

## Verdens-tilstander
- `VILLAGE_STATE = {HEALTHY, TIRED, CHAOTIC, COLLAPSING}`
Dette er en avledet tilstand basert på moral + slitasje + matstatus, og brukes for visuelt uttrykk.

## Visuell feedback (krav)
Ved retur til spillet skal spilleren alltid se:
1) En kort “rapport” (maks 2–3 linjer) om hva som skjedde under fravær.
2) En tydelig visuell endring i landsbyen (folk sløver / bygg slitt / vær mørkere).
