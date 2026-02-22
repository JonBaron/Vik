# Developer setup (optional)

## Ship test scene – all wood textures (Wood1–15)

Ship test (`dev_tools/ship_test.tscn`) uses textures from `wip_graphics/textures` (YogeTextures Vol182) so you can cycle hull/keel/deck woods. That folder lives outside the Godot project.

To enable it locally, create a **directory junction** so Godot can load those textures (no admin rights needed):

**Windows (PowerShell or cmd, run from repo root):**

```cmd
mklink /J "prototype\game_rendering\ship\assets\textures\wip_graphics" "c:\Source\JonTech\Vik-code\wip_graphics\textures"
```

Adjust the second path if your repo is elsewhere. After this, `res://game_rendering/ship/assets/textures/wip_graphics/` will point at `wip_graphics/textures` and ship_test can use Wood1–15.

- **Export:** `wip_graphics` is excluded from export. `export_web.ps1` removes the junction before running the Web export so the .pck stays small. For other presets, set `exclude_filter="*wip_graphics*"` (see `export_presets.cfg.example`). The shipped game does not include these textures; ship_test is for local use only.
