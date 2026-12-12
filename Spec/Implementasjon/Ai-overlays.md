# AI-only overlays (#123)

AI-only og observatør åpner ikke 2D-langhus. Gårdsinspeksjon er kamera + `K`-skilt (#121),
hendelser som 3D-skilt (#122) og logg ved hover (#173). `open_langhus` flytter bare kameraet.

I menneskespill åpnes interaktivt langhus bare for egen gård. Fremmede gårder får kamerafly
uten read-only modal. Naust, hendelsesvalg, tid/pause og spiller-HUD er uendret.

Test: `test_farm_inspection.gd`.
