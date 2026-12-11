# Ytelse og FPS-måling

Issue #60. Når spillet kjører som debug-bygg, for eksempel startet fra Godot-editoren, måler
autoloaden `FpsMonitor` (`system/fps_monitor.gd`) bildefrekvensen og skriver til Godot-utdataene.

- **Rapport hvert 10. sekund:** snitt- og minimums-FPS, tregeste frame og antall heng, i tillegg til
  scenen og Godots egne `Performance`-målinger (prosess- og fysikktid, draw calls, objekter, noder,
  minne).
- **Heng:** En frame på minst 100 ms (`FrameStats.HITCH_MS`) skrives med en gang, sammen med de samme
  målingene. Det skrives høyst én slik linje per sekund. Resten telles i neste rapport.
- **Frametid:** Tiden måles med veggklokke. Godot begrenser `delta` i `_process`
  (`max_physics_steps_per_frame`), og det ville skjult lange heng.
- **F4:** viser eller skjuler en FPS-måler oppe til høyre.
- **Av:** i release-eksport og i headless-kjøringer (tester og konsollsimulering).

Godot-editoren viser de samme `Performance`-målingene som grafer under Debugger > Monitors.

Eksempel fra åpningsskjermen. Bygging av verden gir frames på 1–2 s på en treg maskin:

```
FPS: heng 2072 ms i StartScreen (prosess 1819.3 ms, fysikk 538.0 ms, 15 draw calls, 31 objekter, 1016 noder, 70 MB)
```

Test: `tests/test_fps_monitor.gd` (beregningene i `FrameStats`, av i headless, F4 i hjelpen).

## Heng ved turbytte (#91)

Målt headless i et AI-spill med verden-scenen over 60 turer. Turtiden er `GameState.advance_turn()`
inkludert de synkrone signalhåndtererne. Grafikken telles ikke med, siden den kjører på GPU-en og
ikke blokkerer hovedtråden.

| | Turtid, median | p95 | maks | Tregeste frame etter turen |
|---|---|---|---|---|
| Før | 4,8 s | 21,7 s | 40,8 s | 49 ms |
| Etter | 50 ms | 338 ms | 433 ms | 42 ms (p95 37 ms) |

Selve motoren (økonomi, AI, skip og familier) brukte 15–120 ms per tur. Resten gikk til
`World._on_turn_advanced` → `WorldVillagePeople.refresh_families()`:

- **Rydding av vegetasjon (ca. 75 %).** Hver gang en familie ble bygd på nytt, ryddet den plassen sin
  med `TerrainDetails.add_clear_zone()`. Den la sonen til i en liste som aldri ble mindre, og sjekket
  så hvert vegetasjonsobjekt på kartet mot alle sonene. Tiden vokste derfor jo lenger spillet varte.
  - Rettet: en sone som allerede finnes, legges ikke til på nytt.
  - Rettet: bare vegetasjon i chunker nær den nye sonen sjekkes, og bare mot den nye sonen.
- **Familier bygd på nytt for ofte.** Familiens signatur inneholdt alderen i hele år. Hver bursdag
  bygde derfor hele familien på nytt, og hver figur koster ca. 10 ms å generere. Nå brukes en
  «visuell alder» (`_visual_age`): hvert år til 18, samme verdi fra 18 til 40, deretter trinn på 5 år.
  Det følger hvordan `HumanBodyParams.for_lifecycle` endrer figuren.
- **Alt ble bygd i samme frame.** `refresh_families()` legger nå familier som skal endres, i kø.
  `process_pending()` bygger dem fra `World._process` med 4 ms budsjett per frame
  (`PENDING_BUDGET_USEC`), én person om gangen og minst én per frame. Den nye familien bygges skjult
  og erstatter de gamle figurene først når alle er ferdige. Første oppbygging og testene bruker
  `flush()`. Folk som er borte (på sjøen eller ikke hjemme ennå), genereres ikke lenger bare for å
  kastes.
- **Loggpanelet.** Det la hver linje til med `text +=`, og hele teksten ble da tolket på nytt hver
  gang uten noen grense. Nå brukes `append_text`, og panelet beholder bare de siste linjene.

Gjenstår. Turen selv blokkerer i median 50 ms, med p95 på ca. 340 ms. Det fordeler seg slik:

- AI-ens `on_turn_start` tar ca. 130 ms. Det er motor og AI, som også kjører headless.
- Et nytt skip bygges synkront i `WorldShipPresenter.on_ship_spawned`. Det tar ca. 175 ms og skjer
  sjelden, omtrent hver 6. tur.
- `on_unit_moved` tar opptil 60 ms.
- Foreslått budsjett: under 50 ms blokkering av hovedtråden per frame. Byggingen av folk holder det
  nå. Neste steg er å bygge skip over flere frames og profilere AI-en.

Test: `test_world_farmsteads` (kø og budsjett, visuell alder) og `test_tile_foliage` (rydding uten
duplikater og bare lokalt).
