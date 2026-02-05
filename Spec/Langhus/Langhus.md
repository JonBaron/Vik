# langhus_spec.md — Vik (Godot 4.6) — LanghusScreen (Spatial/Area-based MVP)

> **Formål:** Denne spesifikasjonen skal brukes av en AI-agent i Cursor til å generere en fungerende **Godot 4.6**-scene for Langhus-logistikk.  
> **Ny design:** Ingen tiles. Hele øvre del er én sammenhengende “gårdsplass” rundt langhuset med **arbeidsområder** som har **drop-punkter** (silhuetter).  
> Spilleren drar **Figurer** (familier/arbeidere) til arbeidsområder / inn i langhuset / i skip (crew).  
> En enkel **tick**-loop produserer råvarer og foredler dem.

---

## 0) MVP-scope

### Inkludert
- Scene `LanghusScreen.tscn` (Control-basert UI) med:
  - Øvre “verden”: bakgrunn + flere **WorkAreas** (ute og inne) med drop-punkter
  - Nedre panel:
    - Skip (1–2) med crew-slots (drop)
    - Idle-rad med figur-brikker (drag)
    - Lager (resource slots) med tall
- Tick-basert produksjon og foredling
- Enkel skip-bygging som **prosjekt med progress** som bruker planker
- Ingen marked, ingen sølv

### Ikke inkludert (senere)
- Bygging/oppgradering av bygninger
- Sult/forbruk av mat
- Drag/drop av varer (MVP bruker knapper for “last +10”, “loss alt”)
- Faktisk reise på kartet

---

## 1) Ressurser (MVP)

Start med 7 goods (lett å utvide til 16 senere).

**Råvarer**
- `TIMBER` (tømmer)
- `FOOD` (mat)
- `WOOL` (ull)
- `ORE` (jernmalm)

**Foredlet**
- `PLANKS` (planker) — fra tømmer
- `IRON` (jern) — fra malm

**High-grade**
- `TOOLS` (verktøy) — fra jern + planker

> Mat produseres i MVP men konsumeres ikke.

---

## 2) Figur (worker/family) — definisjon

En **Figur** er en “dukke”-brikke i UI som representerer en familie/arbeidskraft.

### Rollen (MVP)
Roller gir bonus på riktig arbeid (output * 1.5).

- `FARMER` (bonde) → `FIELD`
- `LUMBERJACK` (tømmerhogger) → `FOREST`, `SAWBENCH`
- `SHEPHERD` (gjeter) → `PASTURE`
- `MINER` (gruvekar) → `BOG`
- `SMITH` (smed) → `SMELTER`
- `CRAFTER` (håndverker) → `WORKSHOP`
- `SHIPWRIGHT` (båtbygger) → `SHIPYARD`

> MVP kan starte med 8 figurer, én av hver + 1–2 ekstra generalister.

### Assignment (tilstand)
- `IDLE`
- `WORKAREA` (ute eller inne)
- `SHIP_CREW` (skip crew-slot)

---

## 3) WorkAreas (ingen tiles)

### Prinsipp
I stedet for 5×5 tiles har vi **navngitte arbeidsområder** plassert visuelt i øvre “verdens”-panelet.
Hvert område har:
- en tydelig illustrert lokasjon (skogkant, åker, smie, verft, osv.)
- en **silhuett** / drop-punkt (ett worker-slot i MVP)
- en `work_area_id` som brukes i kode

### WorkArea-typer (MVP)
Ute:
- `FOREST` → produserer `TIMBER`
- `FIELD` → produserer `FOOD`
- `PASTURE` → produserer `WOOL`
- `BOG` → produserer `ORE`
- `SMITHY_OUTDOOR` (valgfritt visuell) → (kan peke til SMELTER hvis du vil)

Inne i langhus (WorkAreas plassert over cut-out interiør):
- `SAWBENCH` → foredler `TIMBER` → `PLANKS`
- `SMELTER` → foredler `ORE` → `IRON`
- `WORKSHOP` → foredler `IRON + PLANKS` → `TOOLS`

Kyst / strand:
- `SHIPYARD` → bygger skip-prosjekt ved å konsumere `PLANKS` og øke `ship_project_progress`

> MVP: 1 figur per WorkArea (enkelt og stabilt). Senere kan dette utvides.

---

## 4) Tick-logikk (produksjon)

### Tick cadence
- `TickTimer.wait_time = 2.0` sek
- `process_tick()` på timeout

### Utendørs produksjon (per figur per tick)
- `FOREST` : +2 `TIMBER`
- `FIELD` : +2 `FOOD`
- `PASTURE` : +1 `WOOL`
- `BOG` : +1 `ORE`

### Innendørs foredling (krever input i stock)
- `SAWBENCH`:
  - input: 2 `TIMBER`
  - output: 1 `PLANKS`
- `SMELTER`:
  - input: 2 `ORE`
  - output: 1 `IRON`
- `WORKSHOP`:
  - input: 1 `IRON` + 1 `PLANKS`
  - output: 1 `TOOLS`

### Shipyard (skip-prosjekt)
`SHIPYARD` har et prosjekt med:
- `ship_project_type = "SmallTrader"` (MVP)
- `ship_project_progress` (0..100)
- planke-kost per tick når bemannet:

Regel (MVP):
- Hvis `PLANKS >= 2` per tick:
  - trekk 2 planker
  - progress += 10
- Når progress >= 100:
  - spawn et nytt skip i `ShipsPanel` (eller merk “New ship ready” og legg til ved trykk)
  - reset progress til 0 (eller sett prosjekt = none)

### Rollebonus
Hvis figurens rolle matcher WorkArea:
- output * 1.5 (avrund ned eller opp, men vær konsekvent)
- For foredling: bonus gjelder output (ikke input)

---

## 5) Skip (MVP)

Skip i nederste panel er logistikk-konteinere:
- har `capacity` (f.eks 100)
- har `cargo` dictionary (good → amount)
- har crew slots (drop soner for figurer)
- lastes med knapper (MVP, ikke drag/drop av varer)

**Loading rules**
- “Load +10 TIMBER/FOOD/WOOL/…”:
  - sjekk `stock[good] >= 10`
  - sjekk `used_capacity + 10 <= capacity`
  - flytt 10 fra stock til cargo

**Unload all**
- flytt alt cargo tilbake til stock

**Sail out (MVP)**
- Tillat hvis: crew >= 1 og cargo ikke tom
- Effekt: logg event + tøm cargo
- Crew: velg én policy og hold konsekvent:
  - A) crew blir i skip (for “klar til reise”)
  - B) crew går tilbake til idle (for enkelhet)
MVP anbefaling: **B** (crew tilbake til idle) for å unngå “fastlåste” figurer.

---

## 6) Godot Scene: `LanghusScreen.tscn`

### Overordnet krav
- Skal fungere i Godot 4.6
- Skal bruke `Control`-basert UI (ikke Node2D) for enkel layout og drag/drop
- Verdensdelen (øverst) kan være en `TextureRect` med overlay-drop-soner

### Anbefalt node-tree
LanghusScreen (Control)
├─ Script: res://scripts/ui/LanghusScreen.gd
├─ WorldTop (Control)
│ ├─ WorldBackground (TextureRect) # illustrasjon: langhus + omgivelser
│ ├─ WorkAreas (Control)
│ │ ├─ WA_Forest (DropZoneWorkArea) # work_area_id="FOREST"
│ │ ├─ WA_Field (DropZoneWorkArea) # work_area_id="FIELD"
│ │ ├─ WA_Pasture (DropZoneWorkArea) # work_area_id="PASTURE"
│ │ ├─ WA_Bog (DropZoneWorkArea) # work_area_id="BOG"
│ │ ├─ WA_Sawbench (DropZoneWorkArea) # work_area_id="SAWBENCH" (inne)
│ │ ├─ WA_Smelter (DropZoneWorkArea) # work_area_id="SMELTER" (inne)
│ │ ├─ WA_Workshop (DropZoneWorkArea) # work_area_id="WORKSHOP" (inne)
│ │ └─ WA_Shipyard (DropZoneWorkArea) # work_area_id="SHIPYARD" (strand)
│ └─ ShipyardProgress (TextureProgressBar) # viser ship_project_progress
├─ BottomPanel (Control)
│ ├─ ShipsPanel (Control)
│ │ ├─ ShipWidget_0 (ShipWidget)
│ │ └─ ShipWidget_1 (ShipWidget) # valgfri
│ ├─ FiguresPanel (Control)
│ │ ├─ IdleDrop (DropZoneIdle) # drop for idle
│ │ └─ IdleRow (HBoxContainer) # figur-brikker ligger her når idle
│ └─ StockPanel (Control)
│ ├─ StockGrid (GridContainer) # 16 slots (MVP fyller 7, resten tom)
│ │ ├─ Slot_TIMBER (ResourceSlot)
│ │ ├─ Slot_FOOD (ResourceSlot)
│ │ ├─ Slot_WOOL (ResourceSlot)
│ │ ├─ Slot_ORE (ResourceSlot)
│ │ ├─ Slot_PLANKS (ResourceSlot)
│ │ ├─ Slot_IRON (ResourceSlot)
│ │ ├─ Slot_TOOLS (ResourceSlot)
│ │ └─ Slot_Empty_... (ResourceSlot) x9
└─ TickTimer (Timer)


### DropZoneWorkArea: krav
- Skal vise en “silhuett” (TextureRect) når tom
- Skal vise en plassert figur-ikon på toppen når bemannet
- 1 slot i MVP:
  - har `assigned_figure_id: int = -1`

---

## 7) Prefabs / scripts (krav til AI-agent)

### Filer som skal opprettes
- `res://scripts/ui/LanghusScreen.gd`
- `res://scripts/ui/FigureToken.gd`
- `res://scripts/ui/DropZoneWorkArea.gd`
- `res://scripts/ui/DropZoneIdle.gd`
- `res://scripts/ui/ShipWidget.gd`
- `res://scripts/ui/DropZoneShipCrew.gd`
- `res://scripts/ui/ResourceSlot.gd`
- (valgfritt) `res://scripts/model/GameEnums.gd` (for enums)
- (valgfritt) `res://scripts/model/GameState.gd` (for state)

### Stylekrav
- Hold alt i én scene for MVP
- Bruk signaler og rene funksjoner; unngå overdesign
- Ikke bruk JSON eller eksterne datafiler; alt kan ligge i GDScript

---

## 8) Drag & drop-kontrakt (Figurer)

### FigureToken (Control)
Payload ved drag:
```gdscript
{ "type": "figure", "figure_id": id }
Drop zones
can_drop_data(position, data):

data.type == "figure"

sjekk kapasitet (ledig slot)

drop_data(position, data):

LanghusScreen.assign_figure_to_zone(figure_id, zone_type, zone_id)

Zone types:

IDLE (zone_id="IDLE")

WORKAREA (zone_id = work_area_id)

SHIP_CREW (zone_id = "ShipWidget_0:CrewSlot_0" etc.)

9) Data/state (MVP)
Enums (anbefalt)
Good: TIMBER, FOOD, WOOL, ORE, PLANKS, IRON, TOOLS

Role: FARMER, LUMBERJACK, SHEPHERD, MINER, SMITH, CRAFTER, SHIPWRIGHT

AssignmentType: IDLE, WORKAREA, SHIP_CREW

WorkAreaId: FOREST, FIELD, PASTURE, BOG, SAWBENCH, SMELTER, WORKSHOP, SHIPYARD

State i LanghusScreen (minstekrav)
var stock: Dictionary (Good → int)

var figures: Dictionary (figure_id → Figure struct)

var workareas: Dictionary (work_area_id → assigned_figure_id)

var ships: Array (Ship structs)

var ship_project_progress: int

var ship_project_active: bool

Figure struct:

id, role, assignment_type, assignment_id

Ship struct:

id, capacity, cargo, crew_slots, crew

10) Produksjon: implementasjonsdetaljer (pseudo)
process_tick()
For hver work_area som er bemannet:

hvis type er utendørs (FOREST/FIELD/PASTURE/BOG):

add yield til stock (med rollebonus)

hvis type er foredling (SAWBENCH/SMELTER/WORKSHOP):

hvis stock har inputs:

trekk input

legg output (med rollebonus)

hvis type er SHIPYARD:

hvis PLANKS >= 2:

stock[PLANKS] -= 2

ship_project_progress += 10 (rollebonus kan øke progress, f.eks +50% progress)

hvis progress >= 100:

spawn_new_ship()

progress = 0

refresh UI:

resource slots

workarea occupancy visuals

shipyard progress bar

11) Two scene states: “tom” vs “populert”
AI-agent skal lage støtte for å kunne starte scenen i to modi:

Mode A: TOM (layout/testing)
ingen figurer plassert (alle idle)

stock = 0 på alle goods

ship_project_progress = 0

skip har tom cargo, ingen crew

Mode B: POPULERT (demo)
2–4 figurer plassert i utendørs areas (f.eks FOREST, FIELD, BOG)

1 figur i SAWBENCH

shipyard har 1 figur (SHIPWRIGHT)

stock har noen start-verdier (for at foredling og shipyard kan jobbe)

f.eks TIMBER=20, ORE=10, PLANKS=8

ett skip har litt cargo og 1 crew

Implementasjon:

LanghusScreen.gd har @export var start_mode: int = 0 (0=Tom, 1=Populert)

apply_start_mode() i _ready()

12) Ferdigkriterier (MVP)
MVP er ferdig når:

Figurer kan dras og slippes på alle WorkAreas, i skip crew slots, og tilbake til idle

Tick øker lageret når figurer står i utendørs workareas

Foredling virker når input finnes

Shipyard øker progress og kan generere et nytt skip

Skip kan lastes/losse med knapper, og “Sail out” tømmer cargo (MVP-simulert)

UI oppdateres korrekt og stabilt