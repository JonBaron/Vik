---
name: Vann-sammenligning og sky-prompt
overview: Sammenligning GodotOceanWaves vs Vik-vann, oppdatert veikart for bedre hav (uten FFT)—sjøspray, foam-tekstur, subsurface—plus storm-sekvens koblet til eksisterende analytiske bølger. Inkluderer skybox-analyse og AI-prompt.
todos:
  - id: storm-state
    content: Innfør sea_state / storm-intensitet i WaterRenderer; lerp wave_* + roughness + foam; hold shader og get_water_height_at synket
    status: pending
  - id: foam-texture
    content: Erstatt/utfyll foam-noise med seamless NoiseTexture2D i water.gdshader
    status: pending
  - id: subsurface
    content: Legg til enkel subsurface-term i water.gdshader (lys fra bunn/himmel-inscatter)
    status: pending
  - id: sea-spray
    content: GPUParticles3D sjøspray; emission og vind fra samme storm-intensitet som vannflaten
    status: pending
isProject: false
---

# Vann-sammenligning og sky-prompt

## Del 1: Sammenligning GodotOceanWaves vs game_rendering

### Arkitektur

```mermaid
flowchart TB
    subgraph Vik [Vik game_rendering]
        WR[water_renderer.gd]
        WS[water.gdshader]
        WR --> WS
        WS --> |Analytisk| Sinus[10 sinusbølger]
        WS --> |Depth| Foam1[Strandskum + bølgetopp]
        WS --> |Planar| Refl1[SubViewport skip-refleksjon]
    end
    
    subgraph Ocean [GodotOceanWaves]
        WG[wave_generator.gd]
        RC[render_context.gd]
        WS2[water.gdshader]
        WG --> |Compute| FFT[JONSWAP FFT]
        FFT --> Displacement[Displacement maps]
        WS2 --> |Sample| Displacement
        WS2 --> |Jacobian| Foam2[Whitecap foam]
    end
```



### Ideer som kan tas fra GodotOceanWaves til game_rendering


| Idee                                  | GodotOceanWaves                                                   | Vik i dag                                                                                   | Anbefaling                                                                                                                                             |
| ------------------------------------- | ----------------------------------------------------------------- | ------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------ |
| **Bicubic normal-filtering**          | `texture_bicubic()` – B-spline for å redusere aliasing på normals | Bilinear                                                                                    | Kan kopieres – mindre aliasing ved lavere oppløsning. Kode i [water.gdshader](GodotOceanWaves-main/assets/shaders/spatial/water.gdshader) linje 57–85. |
| **Foam fra Jacobian**                 | Whitecap når Jacobian < 0 (bølgetopp krøller)                     | Kun gradientstyrke + noise                                                                  | Mer fysikkbasert. Krever displacement-derivater – vanskelig uten FFT, men kan tilnærmes med analytiske derivater.                                      |
| **depth_color_consumption**           | R/G/B absorpsjon (7.5, 22, 38)                                    | Allerede brukt i [water.gdshader](prototype/game_rendering/shaders/water.gdshader) linje 68 | Allerede tatt over.                                                                                                                                    |
| **GGX + Smith**                       | Atlas GDC 2019-modell                                             | Schlick GGX                                                                                 | GodotOceanWaves har mer detaljert specular – kan hente parametere.                                                                                     |
| **Subsurface scattering**             | Lys spredes i vann                                                | Ikke implementert                                                                           | Kan gi mer realistisk dybde/lys i vann.                                                                                                                |
| **Sjøspray-partikler**                | GPUParticles3D + sea_spray.gdshader                               | Ikke implementert                                                                           | Kan legges til for åpent hav.                                                                                                                          |
| **Cascades**                          | Flere bølge-skaler (tile 88m, 57m, 16m)                           | 3 nivåer (large/medium/small) i én formel                                                   | GodotOceanWaves bruker separate cascades for LOD – kan inspirere til mer kontroll.                                                                     |
| **Foam noise texture**                | FastNoiseLite → NoiseTexture2D seamless                           | Simplex i shader                                                                            | Seamless noise-textur kan gi bedre tiling.                                                                                                             |
| **Distance falloff for displacement** | Falloff etter 512 m                                               | Ingen                                                                                       | Kan spare vertex-work langt unna kamera.                                                                                                               |


### Hva Vik allerede gjør bedre / likt

- **Planar reflection** for skip – GodotOceanWaves har ikke skip-refleksjon.
- **Strandskum** fra depth buffer – GodotOceanWaves har ikke strand.
- **Skips-wake** (bow wave, Kelvin V, hull foam) – unikt for Vik.
- **Sesongfarger** – ikke i GodotOceanWaves.
- **Variable LOD-mesh** – Vik har tettere grid i spillområdet.

### Neste steg – bedre hav for skip-spill (oppdatert, **uten FFT**)

Målet er sterkere «åpent hav»-lesning og tydelig kontrast mellom ro og uvær, uten å bytte til spektrum/FFT. Alt bygger på dagens **analytiske sinusbølger** i [water.gdshader](prototype/game_rendering/shaders/water.gdshader) og må holdes i takt med [water_renderer.gd](prototype/game_rendering/terrain/water_renderer.gd) (`get_water_height_at` / `get_water_gradient_at` leser de samme uniformene som shaderen).

#### 1. Storm og ro – én «sjøtilstand» som styrer alt

- **Konsept:** En normalisert intensitet `sea_state` (0 = rolig, 1 = storm), oppdatert over tid av en **sekvens** (ikke bare statiske materialverdier).
- **Sekvens (forslag):** Lang fase rolig → gradvis opptrapping (f.eks. 30–120 s) → stormtopp i X minutter → utglidning til ro. Bruk `Tween`, sinuskurve over spilltid, eller en liten `SeaWeatherController`-node som eksponerer `sea_state` og eventuelt `wind_direction_offset`.
- **Hva som moduleres (alle uten FFT):**
  - `wave_height`, `wave_speed`, `wave_frequency` (høyere/choppete bølger)
  - `wind_direction` med liten **tidssving** eller støy i storm (visuell variasjon)
  - `roughness` (mer matt, mindre skarpe speilhøylys i uvær)
  - `foam_amount`, `ripple_*` (mer skum og småbølger i topp)
  - Valgfritt: mørkere `deep_color` / lavere `water_alpha` i storm for tyngre lesning
  - Valgfritt: samme `sea_state` til [sky_multistep.gdshader](prototype/game_rendering/shaders/sky_multistep.gdshader) eller `Environment` (sky-energi, eksponering) for helhet ro ↔ storm
- **Kritisk:** Samme tall som skrives til `ShaderMaterial` må brukes i GDScript-bølgeformelen slik at **skip fortsatt flyter på det du ser**.

#### 2. Foam med noise-tekstur

- Bytt ut eller **kombiner** inline `snoise` på foam med en **seamless** `NoiseTexture2D` (`seamless = true`) som samples i world-XZ, for jevnere tiling og mindre «mønster» på store flater.
- Behold eksisterende strandskum og skip-skum; teksturen primært for **bølgetopp-/crest-foam** som skaleres med `sea_state`.

#### 3. Subsurface scattering (enkel, shader-vennlig)

- I fragment: lett **translusens** mot sol/himmel-retning (f.eks. `pow(saturate(dot(-V, L)), n) * tint`) pluss svak **fargeforskyvning** mot grønn/blå i tykkere «vann» (fakes med dybde/fresnel du allerede har).
- Målet er volumfølelse ved bølger og kamera nær vannflaten, ikke full fysisk SSS.

#### 4. Sjøspray-partikler

- `GPUParticles3D` (evt. 2D sprite i 3D) over havflaten: emission **skalert med `sea_state`** og gjerne med **høyde/varians fra bølgetopper** (emit mer der vertex-displacement er høy, eller forenklet med avstand til kamera + støy).
- Retning: hovedsakelig med «vind» (samme vinkel som `wind_direction` + storm-jitter).
- Hold partiklene **diskrete** slik at skip og planar-refleksjon forblir hovedfokus.

#### 5. Senere / ikke-blokkerende

- **Bicubic filtering** på normal-/foam-samples (som i GodotOceanWaves) om aliasing plager.
- **Foam fra Jacobian-tilnærming** med eksisterende `wave_sum_derivatives` (sterkere crest der gradienten krøller), fortsatt uten FFT.

---

## Del 2: Skybox-analyse og «kromning»

### Skybox.png – bruk

- **Fil:** [GodotOceanWaves-main/assets/skybox.png](GodotOceanWaves-main/assets/skybox.png)
- **Format:** Ekvirektangulært panorama (360×180°), brukt i `PanoramaSkyMaterial`.
- **Environment:** [main.tscn](GodotOceanWaves-main/main.tscn) linje 38–41:
  - `adjustment_saturation = 1.5`
  - `adjustment_contrast = 1.07`
  - `adjustment_brightness = 0.85`
  - `tonemap_mode = 2` (filmic)

### Visuell analyse

- **Himmel:** Gradient fra kald blå (venstre/øverst) til varm gul/hvit (høyre, mot sol).
- **Skyer:** Stratocumulus/altocumulus, hvite med grå undersider, sterkt belyst av lav sol.
- **Lys:** Golden hour, sol lavt til høyre utenfor bilde.
- **Vannrefleksjon:** Nedre halvdel er speilrefleksjon av himmelen.
- **Horisont:** Skarp linje midt i bildet.

### «Spesiell kromning»

Mulige tolkninger:

1. **Farge/krominans:** Forsterket metning (`adjustment_saturation = 1.5`) som gir mer intense farger.
2. **Ekvirektangulær projeksjon:** Forvrengning mot polene – typisk for 360°-panorama.
3. **Fargeovergang:** Varm–kald gradient (gull → blå) som skaper dybde.

---

## Del 3: AI-prompt for skybox-generering

### Hovedprompt (engelsk, for DALL·E / Midjourney / Stable Diffusion)

```
Seamless 360-degree equirectangular panoramic HDRI skybox, 2:1 aspect ratio. 
Vast open sky above a perfectly still reflective water surface mirroring the sky. 
Golden hour lighting, low sun just outside frame on the right, casting warm golden glow on clouds. 
Stratocumulus and altocumulus clouds, white with gray undersides, some swirling formations. 
Sky gradient: cool blue (left/top) to warm yellow-white (right, toward sun). 
Sharp horizon line centered. 
Mood: serene, expansive, photorealistic. 
Slightly saturated colors, filmic look. 
No visible land, only sky and water reflection. 
--ar 2:1 --style raw
```

### Variant med tydelig «kromning» (farge/krominans)

```
Same as above, but with enhanced color saturation and chromatic character: 
strong warm-cool contrast (golden yellows vs deep blues), 
slightly boosted chroma in cloud highlights and sky gradient, 
filmic color grading with subtle color separation at horizon.
```

### Tekniske krav for Godot

- **Oppløsning:** Minst 4096×2048 for panorama.
- **Format:** PNG eller EXR (EXR for HDR).
- **Projeksjon:** Ekvirektangulær (latitude-longitude).
- **Bruk:** `PanoramaSkyMaterial` → `Sky` → `Environment` med `background_mode = BG_SKY`.

### Vik – bytte fra procedural til panorama

I dag bruker Vik [sky_multistep.gdshader](prototype/game_rendering/shaders/sky_multistep.gdshader) (prosedural gradient). For å bruke et generert panorama:

1. Lag `PanoramaSkyMaterial` med den nye teksturen.
2. Bytt `Sky.sky_material` fra `ShaderMaterial` (sky_multistep) til `PanoramaSkyMaterial`.
3. Vurder `adjustment_saturation` 1.2–1.5 for lignende «kromning».

