# Fog-of-war og evig hav (#174)

Spor: terreng. Bare rendering; ingen motorendring.

## Problem

`exploration_known()` i `exploration_fog.gdshaderinc` ga 0 utenfor kartet, altså samme verdi som uoppdagede tiles.
Fog er også slått på for `ocean_expanse` og `seabed_expanse`, så skydekket fortsatte ut over spillkartet.

## Løsning

- Kartgrensen er ikke en tile. `exploration_known()` gir bare tile-kunnskap; utenfor kartet fortsetter nærmeste kanttile.
- `exploration_open_sea(xz, cloud)` gir hvor mye av fog som slippes igjennom (x = skydekke, y = minnedemping):
  - Skydekket er uendret inne på kartet (`max(d, 0)`), så uoppdaget land forblir skjermet.
  - Utenfor kanten tones skydekket ut over `EXPLORATION_EDGE_FADE` (160 m = 5 tiles). Skystøyen strekker overgangen
    med ±40 %, så grensen følger skyene og ikke den firkantede kartkanten. Skyer og fade bruker samme dekke som før, så
    ingen terrengrelieff skinner gjennom (utenfor kartet er det bare skråningen ned til havbunnen under vann).
  - Minnedemping (oppdaget, ikke synlig nå) tones ut over de siste `EXPLORATION_MEMORY_EDGE_FADE` (64 m) inne på kartet,
    så oppdaget vann møter det evige havet i full lysstyrke uten synlig kant.
- `exploration_map_amounts()` kombinerer tile-kunnskap og kartkant; `terrain.gdshader` og `water.gdshader` bruker den.
  Trebillboards ligger alltid inne på kartet og bruker fortsatt `exploration_known()`.
- Fog beholdes på `ocean_expanse`/`seabed_expanse`: vannmeshet dekker også selve spillområdet, og hjørnene trenger fade.
  `WorldExplorationFog` er uendret (`exploration_extent` er kartstørrelsen).
- Observer (`exploration_enabled = false`) er uendret. Det ytre havet er rent visuelt: ingen nye tiles.

## Skjermbilder

Mappe `fog-hav/` (før = `_for`, etter = `_etter`). Tatt med `dev_tools/fog_edge.tscn` (spiller 1, delvis oppdaget
sør- og østkant, flere kameravinkler og zoomnivåer; programvare-GL i skymiljø, så fargene avviker fra et GPU-oppsett).
`observer.jpg` viser observer uten fog (uendret).

Kjør: `godot --path prototype res://dev_tools/fog_edge.tscn -- --out=/tmp/fog`.

## Tester

- `tests/test_exploration_fog_edge.gd`: shaderinkluderingen skiller kartkant fra kunnskap; terreng og vann bruker den.
- `tests/test_world_perspective_fog.gd`: havmeshet bærer fog-kartet (kartstørrelse) med fog, og er av for observer.
