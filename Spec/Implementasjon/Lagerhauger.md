# Lagerhauger ved arbeidsplasser

Issue #120. Hver synlig arbeidsplass kan vise en fysisk haug av det den produserer.

## Trinn

| Lager | Trinn | Antall mesh-biter |
|------:|------:|------------------:|
| 0 | 0 | 0 |
| 1–5 | 1 | 1 |
| 6–20 | 2 | 3 |
| 21–60 | 3 | 6 |
| 61+ | 4 | 10 |

Rebuild skjer bare når trinnet endres (`WorkplaceStockpiles`). Ankerpunkt er
arbeidsplassens posisjon foran bygningen; seed er stabil per spiller + workplace-id.

## Ressurser

tømmer, planker, myrmalm, korn, ull, jern, stoff, skipsdeler, seil. Ære vises ikke.
