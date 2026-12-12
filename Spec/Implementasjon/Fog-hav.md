# Fog-of-war og evig hav (#174)

Utkast. Spor: terreng.

## Problem

`exploration_known()` i `exploration_fog.gdshaderinc` gir 0 utenfor kartet, altså samme verdi som uoppdagede tiles.
Fog er også slått på for `ocean_expanse` og `seabed_expanse`, så skydekket fortsetter ut over spillkartet.

## Plan

- Kartgrense og tile-kunnskap skilles: `exploration_known()` gir bare kunnskap (kanttexel utenfor kartet), og en egen
  kartkant-avstand styrer hvor mye av fog som slippes igjennom.
- Skydekket tones ut over en myk, støyforskjøvet sone like utenfor kartkanten, til åpent hav.
- Minnedemping (oppdaget, ikke synlig nå) tones ut mot kartkanten, slik at oppdaget vann glir sømløst over i havet uten synlig kant.
- Fog forblir på `ocean_expanse`/`seabed_expanse` (de dekker også området rundt kartet og hjørnene), men skjerming skjer bare inne på kartet.
- Observer (uten fog) er uendret. Ingen nye tiles og ingen motorendringer.

## Berørte filer

- `prototype/game_rendering/shaders/exploration_fog.gdshaderinc`
- `prototype/game_rendering/shaders/terrain.gdshader`, `water.gdshader`
- `prototype/tests/test_world_perspective_fog.gd` (eller ny `test_exploration_fog_edge.gd`)
