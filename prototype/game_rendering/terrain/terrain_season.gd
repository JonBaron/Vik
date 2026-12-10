class_name TerrainSeason
extends RefCounted
## Season visuals for the land: terrain shader palette, foliage and crop colors, with interruptible transitions.
## Water season is handled by WaterRenderer.

const TRANSITION_DURATION: float = 2.0

## Indexed by season (see SeasonPalette). Multi-tone grass/rock lerped per season.
const TERRAIN_SEASON_COLORS: Array = [
	{  # winter - muted snow/frost, gray-blue undertones (Vestland overcast winter)
		"beach_color": Color(0.50, 0.49, 0.47),
		"bog_color": Color(0.38, 0.37, 0.38),
		"grass_color": Color(0.82, 0.84, 0.86),
		"grass_moss": Color(0.78, 0.80, 0.82),
		"grass_yellow_green": Color(0.80, 0.82, 0.84),
		"grass_straw": Color(0.78, 0.78, 0.80),
		"grass_heather": Color(0.76, 0.78, 0.82),
		"grass_bilberry": Color(0.74, 0.76, 0.80),
		"grass_dry": Color(0.50, 0.46, 0.36),
		"moss_green": Color(0.30, 0.34, 0.24),
		"moss_yellow": Color(0.52, 0.48, 0.32),
		"rock_color": Color(0.40, 0.40, 0.41),
		"rock_light": Color(0.54, 0.54, 0.55),
		"rock_rust": Color(0.45, 0.42, 0.40),
		"rock_moss": Color(0.40, 0.41, 0.40),
		"forest_color": Color(0.75, 0.78, 0.80),
		"snow_color": Color(0.88, 0.90, 0.92),
		"snow_amount": 1.0,
		"farmland_color": Color(0.85, 0.87, 0.90)
	},
	{  # spring - soft, cool greens emerging (Norwegian late spring)
		"beach_color": Color(0.56, 0.53, 0.44),
		"bog_color": Color(0.36, 0.33, 0.27),
		"grass_color": Color(0.38, 0.44, 0.25),
		"grass_moss": Color(0.33, 0.39, 0.23),
		"grass_yellow_green": Color(0.44, 0.46, 0.27),
		"grass_straw": Color(0.52, 0.48, 0.34),
		"grass_heather": Color(0.42, 0.37, 0.29),
		"grass_bilberry": Color(0.31, 0.35, 0.23),
		"grass_dry": Color(0.56, 0.50, 0.34),
		"moss_green": Color(0.34, 0.42, 0.20),
		"moss_yellow": Color(0.62, 0.56, 0.28),
		"rock_color": Color(0.56, 0.53, 0.49),
		"rock_light": Color(0.68, 0.65, 0.61),
		"rock_rust": Color(0.56, 0.49, 0.42),
		"rock_moss": Color(0.43, 0.44, 0.36),
		"forest_color": Color(0.19, 0.24, 0.15),
		"snow_color": Color(0.85, 0.87, 0.90),
		"snow_amount": 0.0,
		"farmland_color": Color(0.38, 0.32, 0.24)
	},
	{  # summer - fresh yellow-green grass, light sand and pale sun-bleached granite (Norwegian coast)
		"beach_color": Color(0.58, 0.54, 0.43),
		"bog_color": Color(0.40, 0.38, 0.28),
		"grass_color": Color(0.38, 0.46, 0.22),
		"grass_moss": Color(0.32, 0.40, 0.20),
		"grass_yellow_green": Color(0.46, 0.50, 0.24),
		"grass_straw": Color(0.54, 0.50, 0.33),
		"grass_heather": Color(0.42, 0.38, 0.28),
		"grass_bilberry": Color(0.30, 0.37, 0.20),
		"grass_dry": Color(0.66, 0.58, 0.34),
		"moss_green": Color(0.34, 0.44, 0.18),
		"moss_yellow": Color(0.70, 0.60, 0.26),
		"rock_color": Color(0.58, 0.55, 0.50),
		"rock_light": Color(0.70, 0.67, 0.62),
		"rock_rust": Color(0.58, 0.50, 0.42),
		"rock_moss": Color(0.44, 0.45, 0.35),
		"forest_color": Color(0.22, 0.29, 0.16),
		"snow_color": Color(0.90, 0.92, 0.94),
		"snow_amount": 0.0,
		"farmland_color": Color(0.40, 0.46, 0.24)
	},
	{  # autumn - golden/amber tones, not vivid orange (Norwegian birch autumn)
		"beach_color": Color(0.44, 0.39, 0.30),
		"bog_color": Color(0.38, 0.33, 0.26),
		"grass_color": Color(0.42, 0.38, 0.26),
		"grass_moss": Color(0.34, 0.33, 0.23),
		"grass_yellow_green": Color(0.44, 0.40, 0.25),
		"grass_straw": Color(0.50, 0.44, 0.30),
		"grass_heather": Color(0.40, 0.29, 0.26),
		"grass_bilberry": Color(0.42, 0.26, 0.20),
		"grass_dry": Color(0.62, 0.50, 0.30),
		"moss_green": Color(0.32, 0.36, 0.18),
		"moss_yellow": Color(0.66, 0.52, 0.22),
		"rock_color": Color(0.54, 0.51, 0.47),
		"rock_light": Color(0.66, 0.63, 0.59),
		"rock_rust": Color(0.55, 0.47, 0.40),
		"rock_moss": Color(0.42, 0.42, 0.34),
		"forest_color": Color(0.36, 0.29, 0.17),
		"snow_color": Color(0.86, 0.88, 0.90),
		"snow_amount": 0.0,
		"farmland_color": Color(0.52, 0.45, 0.27)
	},
]

var _tween: Tween = null
# Targets of the current/last transition; an interrupted transition snaps to these before the next starts
var _target_terrain: Dictionary = {}
var _target_deciduous: Array[Color] = []
var _target_coniferous: Array[Color] = []
var _target_crop: Color = Color.WHITE
var _target_phase: int = 0


## Phase 0-7. Winter is held (no blend towards spring in late winter).
static func get_terrain_colors_for_phase(phase: int) -> Dictionary:
	return SeasonPalette.params_for_phase(TERRAIN_SEASON_COLORS, phase, true)


## 0..1 while a transition runs, -1 when idle.
func transition_progress() -> float:
	if _tween and _tween.is_valid():
		return _tween.get_total_elapsed_time() / TRANSITION_DURATION
	return -1.0


## host: node that owns the transition tween. details: TerrainDetails (foliage/crop materials).
func apply(host: Node, terrain_mat: ShaderMaterial, details: Node, phase: int, animate: bool) -> void:
	var target_terrain := get_terrain_colors_for_phase(phase)
	var target_deciduous: Array = details.get_deciduous_colors_for_phase(phase)
	var target_coniferous: Array = details.get_coniferous_colors_for_phase(phase)
	var target_crop: Color = details.get_farmland_crop_season_color_for_phase(phase)
	var deciduous_mats: Array = details.deciduous_foliage_materials
	var coniferous_mats: Array = details.coniferous_foliage_materials
	var crops: Array = details.farmland_crops
	var has_willow: bool = details.has_method("apply_willow_leaf_season")

	if not animate:
		SeasonPalette.apply_params(terrain_mat, target_terrain)
		_set_colors(deciduous_mats, target_deciduous)
		_set_colors(coniferous_mats, target_coniferous)
		details.apply_billboard_season(phase)
		_set_crop_colors(crops, target_crop)
		if has_willow:
			details.apply_willow_leaf_season(phase)
		_target_phase = phase
		return

	if _tween and _tween.is_valid():
		_tween.kill()
		_tween = null
		# Snap to previous target (avoids starting from mid-transition color)
		if _target_terrain.size() > 0:
			SeasonPalette.apply_params(terrain_mat, _target_terrain)
		if has_willow:
			details.apply_willow_leaf_season(_target_phase)
		_set_colors(deciduous_mats, _target_deciduous)
		_set_colors(coniferous_mats, _target_coniferous)
		_set_crop_colors(crops, _target_crop)
	_target_terrain = target_terrain
	_target_deciduous.assign(target_deciduous)
	_target_coniferous.assign(target_coniferous)
	_target_crop = target_crop
	_target_phase = phase

	var start_terrain := SeasonPalette.read_params(terrain_mat, target_terrain.keys())
	var start_deciduous := _read_colors(deciduous_mats)
	var start_coniferous := _read_colors(coniferous_mats)
	var start_crop: Array[Color] = []
	for crop in crops:
		if crop.material_override is StandardMaterial3D:
			start_crop.append((crop.material_override as StandardMaterial3D).albedo_color)
		else:
			start_crop.append(target_crop)
	# Billboards: spread texture updates over the transition to avoid a performance spike
	details.apply_billboard_season_gradual(phase, TRANSITION_DURATION)
	_tween = host.create_tween()
	_tween.tween_method(func(t: float) -> void:
		SeasonPalette.apply_params(terrain_mat, SeasonPalette.lerp_params(start_terrain, target_terrain, t))
		_lerp_colors(deciduous_mats, start_deciduous, target_deciduous, t)
		_lerp_colors(coniferous_mats, start_coniferous, target_coniferous, t)
		for i in range(mini(crops.size(), start_crop.size())):
			var crop = crops[i]
			if is_instance_valid(crop) and crop.material_override is StandardMaterial3D:
				(crop.material_override as StandardMaterial3D).albedo_color = start_crop[i].lerp(target_crop, t)
		if has_willow:
			details.apply_willow_leaf_season(phase)
	, 0.0, 1.0, TRANSITION_DURATION)


static func _set_colors(mats: Array, colors: Array) -> void:
	for i in range(mini(mats.size(), colors.size())):
		mats[i].albedo_color = colors[i]


static func _read_colors(mats: Array) -> Array[Color]:
	var out: Array[Color] = []
	for mat in mats:
		out.append(mat.albedo_color)
	return out


static func _lerp_colors(mats: Array, from: Array, to: Array, t: float) -> void:
	for i in range(mini(mats.size(), mini(from.size(), to.size()))):
		var mat = mats[i]
		if is_instance_valid(mat):
			mat.albedo_color = (from[i] as Color).lerp(to[i], t)


static func _set_crop_colors(crops: Array, color: Color) -> void:
	for crop in crops:
		if crop.material_override is StandardMaterial3D:
			(crop.material_override as StandardMaterial3D).albedo_color = color
