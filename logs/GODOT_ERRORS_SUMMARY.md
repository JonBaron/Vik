# Godot-feil – oppsummering

Kjørt: `Godot_v4.6.1-stable_win64_console.exe --headless -e --quit-after 100`

## Prototype (Vik)

**Status: Ingen feil.** Prosjektet laster uten SCRIPT ERROR.

## GodotOceanWaves-main

**Status: Mange feil.** Alle feilene skyldes at `RenderingDevice` er `null` i headless-modus.

### Rotårsak

`RenderingServer.create_local_rendering_device()` returnerer `null` når Godot kjører uten display (headless). GodotOceanWaves bruker `RenderingDevice` for compute shadere (FFT-bølgesimulering), og uten GPU-kontekst feiler alle kall.

### Feiltyper (unike)

| Feil | Fil | Årsak |
|------|-----|-------|
| `Cannot call method 'shader_create_from_spirv' on a null value` | render_context.gd:60 | device er null |
| `Cannot call method 'texture_create' on a null value` | render_context.gd:85 | device er null |
| `Cannot call method 'storage_buffer_create' on a null value` | render_context.gd:67 | device er null |
| `Invalid access to property or key 'type' on a base object of type 'Nil'` | render_context.gd:93 | descriptor feilet (device null) |
| `Cannot call method 'compute_pipeline_create' on a null value` | render_context.gd:103 | device er null |
| `Cannot call method 'compute_list_begin' on a null value` | render_context.gd:51 | device er null |
| `Invalid access to property or key 'rid' on a base object of type 'Nil'` | water.gd:112, 194 | wave_generator feilet |

### Løsning

GodotOceanWaves **må kjøres med display** (ikke headless) fordi den bruker GPU compute shadere. Feilene er forventet i headless og betyr ikke at prosjektet er ødelagt – åpne prosjektet normalt i Godot-editor (med GUI) for å bruke det.

### Kommando for å fange feil

```powershell
.\scripts\run_godot_capture_errors.ps1 "c:\Source\JonTech\Vik-code\GodotOceanWaves-main"
```

Logg lagres i: `logs/godot_GodotOceanWaves-main_errors.txt`
