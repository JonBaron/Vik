# Plan 8 – Dynamisk himmel

> Løsningsbeskrivelse for [#61](https://github.com/JonBaron/Vik/issues/61).
> Status: plan (ikke implementert). Etter implementasjon: `Spec/Implementasjon/Himmel.md`.

## Avhengigheter

Ingen blokkerende planavhengigheter. Bygger på eksisterende sesong-pipeline
(`GameState.turn_advanced` → `world.gd` → `terrain_renderer.apply_season`) og på
`prototype/game_rendering/shaders/sky_multistep.gdshader` (brukes i dag kun i
`dev_tools/terrain_gen_test_scene.gd`).

## Problem

`world.tscn` og `teaser_world.tscn` bruker `PanoramaSkyMaterial` med fast
`game_rendering/world/assets/skybox.png` (equirectangular 4096×2048). Solen er en
statisk `DirectionalLight3D`. Det finnes ingen skyer, ingen solhøyde-variasjon og
ingen kobling til årstid. Vannshaderen har egen hardkodet `sun_direction` /
`sky_tint` som ikke følger lyset.

## Mål

Erstatte den faste panorama-skyboxen med en **prosedyral `shader_type sky`-himmel**
som tegnes i lag mens spillet kjører:

1. **Himmelgradient** – farge fra horisont til zenith (og under horisont for
   refleksjon/kamera under vannlinjen).
2. **Sol-lag** – synlig solskive + drive av `DirectionalLight3D` (variabel høyde).
3. **Sky-lag** – én eller flere lag med sakte drivende skyer over gradienten.

Himmel er **rent visuelt** i V1: ingen vær-spillogikk, ingen lagring, ingen AI.

## Ikke-mål (V1)

- Døgnsyklus / natt (turmodellen er halvsesong; «dag» er stilvalg, ikke klokke).
- Volumetriske skyer, lightning, regnpartikler.
- Sky refleksjon i vannets planar SubViewport (den speiler ikke himmel i dag).
- Procedural IBL / radiance-map regenerering hvert frame (for dyrt).

---

## Arkitektur

```
game_engine/          # Uendret i V1
  TurnClock / SeasonPhase  → fase 0–7 (allerede eksponert)

game_rendering/
  shaders/sky_dynamic.gdshader     # Ny: gradient + sol + skyer
  world/sky_controller.gd          # Ny: uniforms + DirectionalLight + vann-sync
  world/world.tscn                 # Bytt PanoramaSky → ShaderMaterial(sky)
  start_screen/teaser_world.tscn   # Samme himmel
  terrain/water_renderer.gd        # Motta solretning / sky_tint fra sky_controller
  assets/skybox.png                # Fjernes når dynamisk himmel er default

dev_tools/
  sky_test_scene.tscn/.gd          # Visuell sandkasse (solhøyde, skyer, fase)
```

**Skille:** `game_engine/` eier ikke himmel. Rendering leser `GameState.get_phase()`
(som terreng allerede gjør). Først hvis vær blir spillmekanikk (f.eks. seilingsrisiko)
hører tilstand hjemme i engine – utenfor denne planen.

```
GameState.turn_advanced
  → world.gd
      → terrain_renderer.apply_season(phase)
      → sky_controller.apply_season(phase)   # ny

_process (kontinuerlig)
  → sky_controller.tick(delta)               # sky-drift / TIME
```

---

## Del 1: Himmel-shader

### Ny fil: `prototype/game_rendering/shaders/sky_dynamic.gdshader`

Utvid mønsteret fra `sky_multistep.gdshader` (`shader_type sky`, `EYEDIR`) med sol og
skyer i samme pass. Godot sky-shaders kjører på bakgrunnskuppelen; lag komponeres i
`sky()`-funksjonen (bak → foran).

```gdscript
shader_type sky;

// --- Lag 1: gradient (samme band-idé som sky_multistep) ---
uniform vec3 color_zenith : source_color;
uniform vec3 color_mid : source_color;
uniform vec3 color_horizon : source_color;
uniform vec3 color_nadir : source_color;

// --- Lag 2: sol ---
uniform vec3 sun_direction;           // world-space, normalisert, peker MOT solen
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.85);
uniform float sun_size : hint_range(0.001, 0.05) = 0.02;
uniform float sun_softness : hint_range(0.001, 0.1) = 0.01;
uniform float sun_intensity : hint_range(0.0, 4.0) = 1.5;

// --- Lag 3: skyer (2D noise på himmelretning) ---
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.45;
uniform float cloud_softness : hint_range(0.01, 0.5) = 0.15;
uniform float cloud_scale = 2.5;
uniform float cloud_speed = 0.015;
uniform vec3 cloud_color : source_color = vec3(0.92, 0.94, 0.97);
uniform vec3 cloud_shadow : source_color = vec3(0.55, 0.58, 0.65);
uniform float cloud_opacity : hint_range(0.0, 1.0) = 0.85;
uniform float cloud_horizon_fade : hint_range(0.0, 1.0) = 0.12; // skjul skyer nær horisont

void sky() {
	vec3 dir = normalize(EYEDIR);
	float elev = dir.y;

	// 1) Gradient
	vec3 col = /* smoothstep-mix zenith↔mid↔horizon↔nadir */;

	// 2) Skyer (kun over horisont)
	if (elev > 0.0) {
		vec2 uv = dir.xz / max(elev, 0.05); // enkel gnomonic-lignende projeksjon
		uv = uv * cloud_scale + vec2(TIME * cloud_speed, TIME * cloud_speed * 0.37);
		float n = /* fbm / layered noise */;
		float mask = smoothstep(1.0 - cloud_cover - cloud_softness, 1.0 - cloud_cover + cloud_softness, n);
		mask *= smoothstep(0.0, cloud_horizon_fade, elev);
		vec3 ccol = mix(cloud_shadow, cloud_color, mask);
		col = mix(col, ccol, mask * cloud_opacity);
	}

	// 3) Sol foran skyer (glød dempes av sky-maske valgfritt i V2)
	float sun_dot = clamp(dot(dir, normalize(sun_direction)), 0.0, 1.0);
	float sun_disk = smoothstep(1.0 - sun_size - sun_softness, 1.0 - sun_size, sun_dot);
	col += sun_color * sun_disk * sun_intensity;

	COLOR = col;
}
```

**Noise:** start med innebygd `godot`/hash-basert fbm i shaderen (ingen ekstra tekstur).
Hvis det blir for stripete: valgfri `NoiseTexture2D` som uniform senere.

**Behold** `sky_multistep.gdshader` til terreng-testscenen til `sky_dynamic` er stabil;
deretter kan testscenen peke på den nye shaderen og multistep slettes eller bli en
tunn wrapper.

---

## Del 2: SkyController

### Ny fil: `prototype/game_rendering/world/sky_controller.gd`

```gdscript
extends Node
class_name SkyController
## Drives WorldEnvironment sky uniforms and DirectionalLight from season phase.
## Visual only — no game state.

@export var world_environment_path: NodePath
@export var sun_light_path: NodePath

var _env: Environment
var _sky_mat: ShaderMaterial
var _sun: DirectionalLight3D
var _water: WaterRenderer  # optional; set from world.gd

## Approximate sun elevation (degrees above horizon) per primary season 0–3.
## Winter low, summer high — nordisk kyststemning, ikke astronomisk nøyaktig.
const SUN_ELEVATION_DEG: Array[float] = [18.0, 35.0, 52.0, 28.0]  # vinter, vår, sommer, høst
const SUN_AZIMUTH_DEG: float = 35.0  # fast «sørøst»-ish for stabile skygger

## Palette per season (zenith, mid, horizon). Tunable constants — tweak in sky_test.
const SKY_PALETTES: Array = [
	# winter
	{"zenith": Color(0.45, 0.55, 0.70), "mid": Color(0.62, 0.68, 0.76), "horizon": Color(0.78, 0.80, 0.84), "cloud": 0.55},
	# spring
	{"zenith": Color(0.30, 0.48, 0.78), "mid": Color(0.45, 0.62, 0.88), "horizon": Color(0.70, 0.78, 0.90), "cloud": 0.40},
	# summer
	{"zenith": Color(0.22, 0.42, 0.82), "mid": Color(0.40, 0.60, 0.92), "horizon": Color(0.72, 0.82, 0.95), "cloud": 0.30},
	# autumn
	{"zenith": Color(0.28, 0.40, 0.62), "mid": Color(0.50, 0.55, 0.68), "horizon": Color(0.78, 0.70, 0.58), "cloud": 0.50},
]


func setup(water_renderer: WaterRenderer = null) -> void:
	_env = get_node(world_environment_path).environment
	_sun = get_node(sun_light_path) as DirectionalLight3D
	_water = water_renderer
	_ensure_shader_material()
	apply_season(GameState.get_phase(), false)


func apply_season(phase: int, animate: bool = true) -> void:
	var info := SeasonPhase.get_season_info(phase)
	var a: Dictionary = SKY_PALETTES[info.season_a]
	var b: Dictionary = SKY_PALETTES[info.season_b]
	var t: float = info.blend
	# Lerp colors + cloud_cover; set shader params.
	# Compute sun_direction from lerped elevation; rotate _sun to match.
	# Sync water sun_direction + sky_tint.
	pass


func tick(_delta: float) -> void:
	# Sky-drift uses TIME in shader — no per-frame uniform required in V1.
	pass
```

### Sol ↔ DirectionalLight

- `sun_direction` i shaderen er retningen kameraet ser **mot** solen.
- `DirectionalLight3D` lyser **fra** solen (basis −Z peker mot scenen). Sett
  `look_at(-sun_direction)` / tilsvarende transform slik at skygger og solskive
  er konsistente.
- Energi/farge på lyset kan tones ned litt om vinteren (lav sol, kjøligere ambient).

### Vann-sync

I `water_renderer.gd` (eller via callback fra `SkyController`):

```gdscript
shader_mat.set_shader_parameter("sun_direction", sun_dir)
# Valgfritt: eksponer sky_tint som uniform i water.gdshader i stedet for hardkode
shader_mat.set_shader_parameter("sky_tint", horizon_color)
```

---

## Del 3: Scene-wiring

### `world.tscn` / `teaser_world.tscn`

1. Fjern `ext_resource` til `skybox.png` og `PanoramaSkyMaterial`.
2. Sett `Sky.sky_material` til `ShaderMaterial` med `sky_dynamic.gdshader`
   (kan opprettes i editor eller lazy i `SkyController.setup()`).
3. Legg til child-node `SkyController` under `World` med paths til
   `WorldEnvironment` og `DirectionalLight3D`.
4. I `world.gd` / `teaser_world.gd`: kall `sky_controller.setup(terrain_renderer.water_renderer)`
   etter terreng er klart, og `apply_season` i `_on_turn_advanced` sammen med terreng.

### Fjern `skybox.png`

Slett `prototype/game_rendering/world/assets/skybox.png` i samme PR som bytter default,
når visuelle tester er OK. Filen er ~5–6 MB og kommer fra GodotOceanWaves — ingen
annen referanse skal stå igjen (`rg skybox.png`).

---

## Del 4: Sesong uten døgn

Spilltiden er 8 faser/år, ikke timer. Himmel følger **fase**, ikke klokkeslett:

| Fase | Stemning | Solhøyde (ca.) | Skydekke |
|------|----------|----------------|----------|
| 0–1 vinter | blek, høy horisont | lav | mer |
| 2–3 vår | klar blå | middels | middels |
| 4–5 sommer | dyp blå, høy sol | høy | mindre |
| 6–7 høst | varmere horisont | middels-lav | mer |

Overgangsfaser (odd phase) blender palett A→B med `SeasonPhase.phase_blend`, samme
mønster som terreng. Valgfritt: kort tween (1–2 s) ved faseskifte for å unngå hard cut
— speil `terrain_renderer`-sesong-tween hvis den finnes.

**Teaser-verden:** bruk sommerfase (som terrenget allerede gjør) så startsiden får
klar himmel uten tur-logikk.

---

## Del 5: Visuell sandkasse

### Ny: `prototype/dev_tools/sky_test.tscn` + `sky_test_scene.gd`

Enkel scene med `WorldEnvironment`, terreng-stub eller flat bakke, UI-sliders:

- sol elevation / azimuth
- cloud_cover, cloud_speed, cloud_scale
- fase 0–7 (anvender palett)
- toggle: skjul skyer / skjul sol

Screenshots fra denne scenen festes til implementasjons-PR (krav i AGENTS.md for
visuelt arbeid).

---

## Del 6: Tester

Himmel er GPU/visuelt; enhetstester dekker **ren data-ut ↔ inn**:

### Ny: `prototype/tests/test_sky_controller.gd`

```gdscript
extends "res://tests/test_suite.gd"

func _run_tests() -> void:
	# Pure helpers (legg static funcs på SkyController eller egen SkyMath):
	var dir: Vector3 = SkyController.sun_direction_from_angles(52.0, 35.0)
	check(dir.y > 0.5, "summer sun is high")
	check_eq(dir.normalized().length(), 1.0, 0.001)

	var winter: Vector3 = SkyController.sun_direction_from_angles(18.0, 35.0)
	check(winter.y < dir.y, "winter sun lower than summer")

	var p0: Dictionary = SkyController.palette_for_phase(0)
	var p4: Dictionary = SkyController.palette_for_phase(4)
	check(p4.zenith.b > p0.zenith.b, "summer zenith bluer than winter")
```

`test_load_all` vil plukke opp ny shader/scene automatisk. Ingen endring i
`test_architecture` så lenge `game_engine/` ikke importerer rendering.

**CI:** unngå runtime-generert panorama-tekstur hvert frame (kan feile/headless-tungt).
Hold deg til `shader_type sky` som Godot allerede støtter i import/test.

---

## Implementasjonsrekkefølge

| Steg | Leveranse | Ferdig når |
|------|-----------|------------|
| **A** | `sky_dynamic.gdshader` med gradient + sol (uten skyer); bytt `world.tscn` + teaser; sync `DirectionalLight` + vann `sun_direction` | Fast PNG borte; solskive følger lyset |
| **B** | Sky-lag (fbm) + sesongpalett via `SkyController.apply_season` | Fase skifter himmel/skydekke |
| **C** | `sky_test` + screenshots; fjern `skybox.png`; `Spec/Implementasjon/Himmel.md` | Visuelt godkjent |

Hver steg = egen PR om ønskelig; A alene løser «fjern fast bilde».

---

## Risiko og fallgruver

1. **Ambient / look endres** når panorama-IBL forsvinner. Sett
   `ambient_light_source` bevisst (COLOR eller SKY) og juster energi mot dagens
   `Color(0.6, 0.65, 0.7) @ 0.5`.
2. **Vannhorisont:** `water.gdshader` blander mot hardkodet `sky_tint` og fade mot
   transparent. Oppdater tint når gradienten endres, ellers synlig «stripe» mellom
   vann og himmel.
3. **Planar reflection SubViewport** inkluderer ikke himmel — dynamisk sol/skyer synes
   ikke i skip-refleksjoner. Akseptabelt i V1; dokumenter i Implementasjon/Himmel.md.
4. **Ytelse:** to lag fbm i sky-shader er billig vs. terreng. Unngå store
   `NoiseTexture2D`-oppdateringer per frame.
5. **Arkitekturtesten:** ingen `game_engine` → `game_rendering`-referanser.

---

## Referanser for stemning

- `Spec/Referanser/Landskap/` (Vestland, lav sol, granittkyst)
- Eksisterende `sky_multistep.gdshader`-farger som sommer-utgangspunkt
- Issue [#61](https://github.com/JonBaron/Vik/issues/61)

## Åpne valg (avklares i implementasjons-PR / review)

1. Én sky-shader vs. Godot `PhysicalSkyMaterial` + eget sky-mesh foran (anbefaling:
   **én `shader_type sky`**, enklere sync).
2. Om ambient skal komme fra `AMBIENT_SOURCE_SKY` etter byttet (kan se bedre ut, men
   endrer hele scenen — A/B i sky_test).
3. Om skydekke skal være rent sesongdrevet eller også få en seedet «vær-offset» per
   spill (fortsatt uten engine-state: hash av world seed + år).
