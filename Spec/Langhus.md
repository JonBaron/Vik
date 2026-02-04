# Vik — LanghusScreen MVP (Godot) — Implementasjonsspec

> **Filnavn:** `docs/langhus_screen_mvp.md`  
> **Mål:** Implementere en MVP av Langhus-skjermen i Godot (GDScript) med drag&drop av **Figurer** (familier/folk) til **utmark-tiles**, **arbeidsstasjoner i langhuset**, **skip (crew)** eller **idle**.  
> Skjermen skal ha en enkel **game tick/turn**-loop som produserer råvarer og foredler dem til høyere varer.

---

## 1) MVP-omfang

### Inkludert
- Én scene: `LanghusScreen.tscn`
- 5×5 utmark-grid med noen tile-typer (skog/åker/beite/myr)
- Langhus-interiør med 3 arbeidsstasjoner: sagbenk, smie, verksted
- 1–2 skip med **crew slots** (figurer kan dras inn) + enkel lastelogikk via knapper
- Lager/stock for et lite sett varer (7 stk)
- Tick-basert produksjon og foredling
- Figurer (familier/folk) med rolle (bonde, smed, tømmerhogger, osv.) som gir bonus på riktig arbeid

### Ikke inkludert (kommer senere)
- Bygging/oppgraderinger av langhuset (alt er tilgjengelig fra start)
- Kaupang/marked og priser
- Sølv/økonomi
- Reisen til sjøs / faktisk kartbevegelse
- Sult/forbruk av mat (mat produseres, men konsumeres ikke i MVP)
- Avansert logistikk (drag av varer); MVP bruker knapper for lasting/losse

---

## 2) Ressurser (MVP)

### Goods (7 stk)
Råvarer (utmark):
- `TIMBER` (Tømmer)
- `FOOD` (Mat)
- `WOOL` (Ull)
- `ORE` (Malm)

Foredlet (langhus):
- `PLANKS` (Planker) — fra tømmer
- `IRON` (Jern) — fra malm

High-grade:
- `TOOLS` (Verktøy) — fra jern + planker

> **Merk:** Dette er bevisst et lite sett som kan utvides til 16 senere.

---

## 3) Figur (worker/family) — definisjon

### Konsept
En **Figur** er en “dukke” i UI som symboliserer en **familie/arbeidskraft-enhet**.
- Spilleren drar figurer mellom drop-punkter for å styre produksjon.
- Figuren kan være:
  - `IDLE` (ledig)
  - på `TILE` (utmark)
  - på `STATION` (langhus)
  - på `SHIP_CREW` (skip)

### Rolle / yrke (MVP)
Hver figur har en `role` som gir bonus når den gjør “riktig” arbeid.

Rolleliste (MVP):
- `FARMER` (bonde) — bonus på åker (mat)
- `LUMBERJACK` (tømmerhugger) — bonus på skog (tømmer) og sagbenk
- `SHEPHERD` (gjeter) — bonus på beite (ull)
- `MINER` (gruvekar) — bonus på malm-tile
- `SMITH` (smed) — bonus på smie (jern)
- `CRAFTER` (håndverker) — bonus på verksted (verktøy)

> For MVP kan du starte med 6 figurer med faste roller, eller alle som `GENERALIST` og legge roller inn senere.

### Bonusregel (MVP)
- Hvis `role` matcher jobben: **+50% output** (avrundes ned eller opp etter ønske)
- Hvis ikke match: normal output

---

## 4) Scene: `LanghusScreen.tscn` (node-tre)

> Alt under er forslag til navn. Navnene skal være **stabile ID-er** for enkel scripting.

