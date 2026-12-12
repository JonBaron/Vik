# Spiller-fargeidentitet

Issue #218. Hver spiller har to palettindekser **A** (hoved) og **B** (sekundær) som
preger malt dekor på skip og gårdsbygninger.

## Kontrakt

- Felt: `Player.paint_color_a` / `paint_color_b` (0–11, `ShipLook.PAINT_COLOR_COUNT`).
- Tilordning via `PlayerPaintIdentity` (hash av spiller-ID + `color_index`); ingen
  spill-RNG. Eldre saves uten A/B fylles fra `top_strake_color` / `stem_ornament_color`.
- Skip: `FleetService.make_ship_look` bruker A på øvre bordgang og B på stavn/flagg
  (eksplisitte naust-overrides vinner). Lagret `ShipLook` er autoritativt.
- Bygninger: `BuildingPaint.overrides_for` setter dempet `board_color`/`trim_color` fra
  A/B; `SettlementWorkView.building_plan` sender dem inn sammen med langhuslengde.
