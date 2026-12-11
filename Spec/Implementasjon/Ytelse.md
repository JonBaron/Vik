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
