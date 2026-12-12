# HUD

Tekstlinjene i verdensscenen (`WorldHudController`). Ingen ikoner og ingen nye modaler. Visningen er skrivebeskyttet og følger kunnskapsperspektivet (`ExplorationPerspective.player_id`), ikke spilleren som utløser turen.

Øverst, i det ledige feltet ved siden av minimap og knappene, står kalenderen og tastaturhjelpen. Kalenderen er motorens måned, årstid, år og tur. Tur 0 er mars i år 1. På et smalt vindu flyttes linjene ned under minimap og perspektivvelgeren, så de ikke dekker dem.

Nederst står den valgte bygda: spillernummer og navn, levende personer, familier, kollektiv ære, og deretter hver fysisk ressurs i registeret, også når beholdningen er 0. Ære er status, ikke en vare. Observatør viser bare «Observer». Et menneskeperspektiv viser den spilleren, ikke en annen bygd.

Linjene oppdateres ved tur, perspektivbytte, skipstast, innlasting og ressursendring, også mens spillet er pauset. De tar ikke muse- eller kameratreff.
