# Grunnleggelse – visuell presentasjon (#171)

Utkast. Planlagt rekkefølge når en gård grunnlegges midt i spillet:

1. Motoren flatterer høydekartet (`WorldGrid.place_founded_settlement`).
2. Rendering bygger terrengmesh (og vann) på nytt fra høydekartet.
3. Terrengvegetasjon på 3×3-tunet fjernes (hogstplassens WorkArea-trær beholdes).
4. `WorldSettlementMarkers` og landsbyfolk bygges på den ferdige overflaten.

Save/load er allerede OK: meshet bygges én gang med gårdene på plass.
