extends Node3D
class_name ShipMotion
## Makes the ship follow the water surface (buoyancy). Uses TerrainRenderer's wave formula
## so the ship rides the same waves as the ocean shader. Optional pitch/roll from wave slope.

const ShipMaterials = preload("res://game_rendering/ship/ship_materials.gd")

# Ship size (affects how much we blend pitch/roll from wave slope)
var rib_count: int = 5

# Smoothing for rotation (lower = snappier, higher = more stable)
var rotation_smoothing: float = 6.0

# Vertical (Y) buoyancy smoothing – heavy ships don't follow every ripple
var y_smoothing: float = 4.0

var _terrain_renderer: Node = null
var _smoothed_y: float = 0.0
var _smoothed_pitch: float = 0.0
var _smoothed_roll: float = 0.0
var _y_initialized: bool = false


func _ready() -> void:
	if has_meta("rib_count"):
		rib_count = get_meta("rib_count")
	_apply_color_overrides()
	_start_audio_loops()
	var parent = get_parent()
	if parent:
		_terrain_renderer = parent.get_node_or_null("TerrainRenderer")


func _process(delta: float) -> void:
	if not _terrain_renderer or not _terrain_renderer.has_method("get_water_height_at"):
		return
	var wx := global_position.x
	var wz := global_position.z
	var water_y: float = _terrain_renderer.get_water_height_at(wx, wz)
	if not _y_initialized:
		_smoothed_y = water_y
		_y_initialized = true
	var size_factor := clampf(float(rib_count - 2) / 28.0, 0.0, 1.0)
	# Heavy ships don't track every ripple – smooth the Y response based on size
	var effective_y_smooth := lerpf(y_smoothing, y_smoothing * 0.5, size_factor)
	_smoothed_y = lerpf(_smoothed_y, water_y, 1.0 - exp(-effective_y_smooth * delta))
	position.y = _smoothed_y
	# Pitch and roll from wave gradient (ship tilts with the slope so it doesn't look static)
	if _terrain_renderer.has_method("get_water_gradient_at"):
		var grad: Vector2 = _terrain_renderer.get_water_gradient_at(wx, wz)
		var tilt_scale := lerpf(0.35, 0.15, size_factor)
		var target_roll := -grad.x * tilt_scale
		var target_pitch := grad.y * tilt_scale
		_smoothed_roll = lerpf(_smoothed_roll, target_roll, delta * rotation_smoothing)
		_smoothed_pitch = lerpf(_smoothed_pitch, target_pitch, delta * rotation_smoothing)
		rotation.x = _smoothed_pitch
		rotation.z = _smoothed_roll


## Set ship size for motion (affects tilt response).
func set_ship_size(ribs: int) -> void:
	rib_count = ribs


## Start audio loops once the ship is in the scene tree (autoplay doesn't work before that).
func _start_audio_loops() -> void:
	for child_name in ["OceanAudio", "WindAudio"]:
		var player = get_node_or_null(child_name) as AudioStreamPlayer3D
		if player and not player.playing:
			player.play()


## Apply hull, sail, flag colors from naust UI overrides (stored as meta "color_overrides").
func _apply_color_overrides() -> void:
	if not has_meta("color_overrides"):
		return
	var overrides = get_meta("color_overrides")
	if not overrides is Dictionary:
		return
	remove_meta("color_overrides")
	var hull_node = get_node_or_null("Hull")
	var hull = hull_node.get_node_or_null("UnifiedHull") as MeshInstance3D if hull_node else null
	if hull:
		if overrides.has("top_strake"):
			var c: Color = ShipMaterials.TOP_STRAKE_COLORS[int(overrides["top_strake"]) % ShipMaterials.TOP_STRAKE_COLORS.size()]
			hull.set_surface_override_material(2, ShipMaterials.top_strake_paint(c))
		if overrides.has("stem_ornament"):
			var c: Color = ShipMaterials.TOP_STRAKE_COLORS[int(overrides["stem_ornament"]) % ShipMaterials.TOP_STRAKE_COLORS.size()]
			hull.set_surface_override_material(4, ShipMaterials.top_strake_paint(c))
	var mast_rigging = find_child("MastAndRigging", true, false)
	if mast_rigging:
		if overrides.has("sail_1") and overrides.has("sail_2"):
			var sail_node = mast_rigging.find_child("Sail", true, false)
			if sail_node is MeshInstance3D:
				var color1: Color = ShipMaterials.TOP_STRAKE_COLORS[int(overrides["sail_1"]) % ShipMaterials.TOP_STRAKE_COLORS.size()]
				var color2: Color = ShipMaterials.TOP_STRAKE_COLORS[int(overrides["sail_2"]) % ShipMaterials.TOP_STRAKE_COLORS.size()]
				var mat1 := ShipMaterials.sail_colored(color1)
				var mat2 := ShipMaterials.sail_colored(color2)
				(sail_node as MeshInstance3D).set_surface_override_material(0, mat1)
				(sail_node as MeshInstance3D).set_surface_override_material(1, mat2)
				(sail_node as MeshInstance3D).set_surface_override_material(2, mat1)
				(sail_node as MeshInstance3D).set_surface_override_material(3, mat2)
		if overrides.has("flag"):
			var flag_node = mast_rigging.find_child("Flag", true, false)
			if flag_node is MeshInstance3D:
				var flag_color: Color = ShipMaterials.TOP_STRAKE_COLORS[int(overrides["flag"]) % ShipMaterials.TOP_STRAKE_COLORS.size()]
				(flag_node as MeshInstance3D).material_override = ShipMaterials.sail_colored(flag_color)
