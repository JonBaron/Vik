class_name TerrainMeshBuilder
extends RefCounted
## Builds the terrain mesh (tile world + skirts sloping to the seabed) and the seabed corner mesh with materials.
## Heights come from TerrainHeightField, then get smoothed and roughened with micro-noise.

const TERRAIN_SHADER_PATH := "res://game_rendering/shaders/terrain.gdshader"
## 4×4 subdivisions per tile for terrain detail.
const SUBDIVISIONS: int = 4
## Post-pass: Laplacian smoothing over vertex height grid. Iterations and blend strength (0=no smooth, 1=full average).
const MESH_SMOOTH_ITERATIONS: int = 3
const MESH_SMOOTH_STRENGTH: float = 0.55
## Surface micro-noise added after smoothing to break up the perfectly flat terraces.
## Two octaves: coarse (large bumps/dips) + fine (small-scale surface roughness).
const SURFACE_NOISE_AMPLITUDE: float = 2.5   # metres; max bump height (coarse octave)
const SURFACE_NOISE_FREQUENCY: float = 0.025  # 1/period; ~40m wavelength (coarse)
const SURFACE_NOISE_FINE_AMP: float = 1.0    # metres; fine detail bumps
const SURFACE_NOISE_FINE_FREQ: float = 0.08  # 1/period; ~12m wavelength (fine)
const SURFACE_NOISE_MIN_HEIGHT: float = 0.5  # below this (near water) noise fades to 0
## Small domain-warped jitter at roughly vertex scale; breaks up the tile lattice (plateaus/creases
## along tile edges) that otherwise shows as a checker/stripe pattern from a distance.
const SURFACE_NOISE_JITTER_AMP: float = 0.7  # metres
const SURFACE_NOISE_JITTER_FREQ: float = 0.11
const SURFACE_NOISE_WARP_AMP: float = 18.0   # metres of domain warp, so bumps don't follow the grid axes
## Soft shading for discrete terrain types (farmland, rocks): weight stays full near the tile
## centre and fades into neighbour tiles so square tile edges are not visible in the albedo.
## Distances are in tile units from the owning tile centre (0.5 = tile edge, 1.0 = neighbour centre).
const FARMLAND_FULL_RADIUS: float = 0.38
const FARMLAND_FADE_RADIUS: float = 0.95
const ROCKS_FULL_RADIUS: float = 0.35
const ROCKS_FADE_RADIUS: float = 0.85

var world_grid: WorldGrid
var height_field: TerrainHeightField
## Half-extent of the ocean ring measured from the world centre; set by build_terrain().
var ocean_half: float = 2500.0
## Depth of the skirt outer edge; set by build_terrain() and shared by the seabed corners.
var seabed_y: float = -100.0


func _init(p_world_grid: WorldGrid, p_height_field: TerrainHeightField) -> void:
	world_grid = p_world_grid
	height_field = p_height_field


func build_terrain() -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "TerrainMesh"

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var grid_size: int = world_grid.grid_size
	var tile_size: float = world_grid.TILE_SIZE
	var sub_size := tile_size / float(SUBDIVISIONS)
	print("TerrainMeshBuilder: Building mesh for %dx%d tiles with %dx%d subdivisions..." % [
		grid_size, grid_size, SUBDIVISIONS, SUBDIVISIONS])

	var n := grid_size * SUBDIVISIONS + 1
	var heights: Array = []
	heights.resize(n)
	for vx in range(n):
		heights[vx] = []
		heights[vx].resize(n)
		for vz in range(n):
			heights[vx][vz] = height_field.height_at(vx * sub_size, vz * sub_size)
	_smooth_height_grid(heights, n, MESH_SMOOTH_ITERATIONS, MESH_SMOOTH_STRENGTH)
	_apply_surface_noise(heights, n, sub_size)
	# Settlement yards stay at the logical terrace height so buildings sit on the visible mesh (#171).
	_restore_settlement_terraces(heights, n, sub_size)
	var red_granite := _biome_grid(n, BiomeMap.Layer.RED_GRANITE)
	var dry_grass := _biome_grid(n, BiomeMap.Layer.DRY_GRASS)
	var yellow_moss := _biome_grid(n, BiomeMap.Layer.YELLOW_MOSS)
	var farmland_w := _terrain_type_weight_grid(n, Tiles.Farmland.Id, FARMLAND_FULL_RADIUS, FARMLAND_FADE_RADIUS)
	var rocks_w := _terrain_type_weight_grid(n, Tiles.Rocks.Id, ROCKS_FULL_RADIUS, ROCKS_FADE_RADIUS)

	for x in range(grid_size):
		for y in range(grid_size):
			var terrain_type := world_grid.get_terrain_at(Vector2i(x, y))
			# Vertex color encodes terrain info for the shader: A = bog, R = steep quad,
			# G = rocks weight (soft across tile edges), B = red granite biome weight;
			# UV = (dry grass, yellow moss); UV2 = farmland weight (x and y, soft across edges).
			var color := _terrain_color(terrain_type)
			color.a = 1.0 if terrain_type == Tiles.Bog.Id else 0.0
			for sx in range(SUBDIVISIONS):
				for sy in range(SUBDIVISIONS):
					var wx0 := x * tile_size + sx * sub_size
					var wy0 := y * tile_size + sy * sub_size
					var wx1 := wx0 + sub_size
					var wy1 := wy0 + sub_size
					var vx0 := x * SUBDIVISIONS + sx
					var vz0 := y * SUBDIVISIONS + sy
					var h00: float = heights[vx0][vz0]
					var h10: float = heights[vx0 + 1][vz0]
					var h01: float = heights[vx0][vz0 + 1]
					var h11: float = heights[vx0 + 1][vz0 + 1]
					var max_h := maxf(maxf(absf(h00 - h10), absf(h00 - h01)), maxf(absf(h10 - h11), absf(h01 - h11)))
					var steep_r := 1.0 if max_h / sub_size > 0.4 else color.r
					var c00 := _vertex_terrain_color(color, steep_r, red_granite[vx0][vz0], rocks_w[vx0][vz0])
					var c10 := _vertex_terrain_color(color, steep_r, red_granite[vx0 + 1][vz0], rocks_w[vx0 + 1][vz0])
					var c01 := _vertex_terrain_color(color, steep_r, red_granite[vx0][vz0 + 1], rocks_w[vx0][vz0 + 1])
					var c11 := _vertex_terrain_color(color, steep_r, red_granite[vx0 + 1][vz0 + 1], rocks_w[vx0 + 1][vz0 + 1])
					var p00 := Vector3(wx0, h00, wy0)
					var p10 := Vector3(wx1, h10, wy0)
					var p01 := Vector3(wx0, h01, wy1)
					var p11 := Vector3(wx1, h11, wy1)
					var uv2_00 := _farmland_uv2(farmland_w[vx0][vz0])
					var uv2_10 := _farmland_uv2(farmland_w[vx0 + 1][vz0])
					var uv2_01 := _farmland_uv2(farmland_w[vx0][vz0 + 1])
					var uv2_11 := _farmland_uv2(farmland_w[vx0 + 1][vz0 + 1])
					var uv_00 := Vector2(dry_grass[vx0][vz0], yellow_moss[vx0][vz0])
					var uv_10 := Vector2(dry_grass[vx0 + 1][vz0], yellow_moss[vx0 + 1][vz0])
					var uv_01 := Vector2(dry_grass[vx0][vz0 + 1], yellow_moss[vx0][vz0 + 1])
					var uv_11 := Vector2(dry_grass[vx0 + 1][vz0 + 1], yellow_moss[vx0 + 1][vz0 + 1])
					_add_triangle(st, p00, p10, p11, c00, c10, c11, uv2_00, uv2_10, uv2_11, uv_00, uv_10, uv_11)
					_add_triangle(st, p00, p11, p01, c00, c11, c01, uv2_00, uv2_11, uv2_01, uv_00, uv_11, uv_01)

	var world_size := float(grid_size) * tile_size
	var half_world := world_size * 0.5
	ocean_half = half_world + half_world * 0.75
	seabed_y = -clampf(world_size * 0.035, 20.0, 200.0)
	_add_skirts(st, heights, n, sub_size, world_size)

	st.generate_normals()
	mesh_instance.mesh = st.commit()

	var shader = load(TERRAIN_SHADER_PATH)
	if shader:
		mesh_instance.material_override = _terrain_material(shader, world_size, tile_size)
		print("TerrainMeshBuilder: Using terrain shader (slope: flat=grass, steep=rock)")
	else:
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.85
		mesh_instance.material_override = mat
		print("TerrainMeshBuilder: Using fallback vertex color material")

	# Collision layer 1 only, so the world can raycast layer 2 for clickables first
	mesh_instance.create_trimesh_collision()
	for child in mesh_instance.get_children():
		if child is StaticBody3D:
			child.collision_layer = 1
			child.collision_mask = 0
			break
	return mesh_instance


## Skirts slope from the world edge down to seabed_y at the ocean extent, plus 4 corner triangles.
## The outer edge keeps natural tile heights so terrain flows seamlessly into the skirts (no shelf).
func _add_skirts(st: SurfaceTool, heights: Array, n: int, sub_size: float, world_size: float) -> void:
	var wc := world_size / 2.0
	var lo := wc - ocean_half
	var hi := wc + ocean_half
	var deep := seabed_y
	var col := _with_biome(_terrain_color(Tiles.Coast.Id), 0.0)
	var z := Vector2.ZERO
	for i in range(n - 1):
		var a := i * sub_size
		var b := (i + 1) * sub_size
		# x = 0 edge
		var p0 := Vector3(0.0, heights[0][i], a)
		var p1 := Vector3(0.0, heights[0][i + 1], b)
		_add_triangle(st, p0, p1, Vector3(lo, deep, b), col, col, col, z, z, z)
		_add_triangle(st, p0, Vector3(lo, deep, b), Vector3(lo, deep, a), col, col, col, z, z, z)
		# x = world_size edge
		p0 = Vector3(world_size, heights[n - 1][i], a)
		p1 = Vector3(world_size, heights[n - 1][i + 1], b)
		_add_triangle(st, p0, Vector3(hi, deep, b), p1, col, col, col, z, z, z)
		_add_triangle(st, p0, Vector3(hi, deep, a), Vector3(hi, deep, b), col, col, col, z, z, z)
		# z = 0 edge
		p0 = Vector3(a, heights[i][0], 0.0)
		p1 = Vector3(b, heights[i + 1][0], 0.0)
		_add_triangle(st, p0, Vector3(b, deep, lo), p1, col, col, col, z, z, z)
		_add_triangle(st, p0, Vector3(a, deep, lo), Vector3(b, deep, lo), col, col, col, z, z, z)
		# z = world_size edge
		p0 = Vector3(a, heights[i][n - 1], world_size)
		p1 = Vector3(b, heights[i + 1][n - 1], world_size)
		_add_triangle(st, p0, p1, Vector3(b, deep, hi), col, col, col, z, z, z)
		_add_triangle(st, p0, Vector3(b, deep, hi), Vector3(a, deep, hi), col, col, col, z, z, z)

	# Corner triangles fill the diagonal gaps between skirts
	_add_triangle(st, Vector3(0.0, heights[0][0], 0.0), Vector3(lo, deep, 0.0), Vector3(0.0, deep, lo), col, col, col, z, z, z)
	_add_triangle(st, Vector3(world_size, heights[n - 1][0], 0.0), Vector3(world_size, deep, lo), Vector3(hi, deep, 0.0), col, col, col, z, z, z)
	_add_triangle(st, Vector3(0.0, heights[0][n - 1], world_size), Vector3(0.0, deep, hi), Vector3(lo, deep, world_size), col, col, col, z, z, z)
	_add_triangle(st, Vector3(world_size, heights[n - 1][n - 1], world_size), Vector3(hi, deep, world_size), Vector3(world_size, deep, hi), col, col, col, z, z, z)


func _terrain_material(shader: Shader, world_size: float, tile_size: float) -> ShaderMaterial:
	var half_world := world_size * 0.5
	var mat := ShaderMaterial.new()
	mat.shader = shader
	# Summer palette until TerrainSeason applies the current phase.
	SeasonPalette.apply_params(mat, TerrainSeason.TERRAIN_SEASON_COLORS[2])
	mat.set_shader_parameter("grass_variation_scale", 0.02)
	mat.set_shader_parameter("rock_variation_scale", 0.03)

	mat.set_shader_parameter("water_level", WaveModel.WATER_LEVEL)
	mat.set_shader_parameter("underwater_mud", Color(0.38, 0.32, 0.26))
	mat.set_shader_parameter("underwater_sand", Color(0.52, 0.48, 0.40))
	mat.set_shader_parameter("underwater_rock", Color(0.28, 0.30, 0.32))
	mat.set_shader_parameter("underwater_seaweed", Color(0.22, 0.32, 0.24))
	mat.set_shader_parameter("underwater_variation_scale", 0.008)
	mat.set_shader_parameter("beach_band_height", 4.0)
	mat.set_shader_parameter("deep_water_color", Color(0.02, 0.04, 0.10))
	mat.set_shader_parameter("deep_water_blend_start", half_world * 0.85)
	mat.set_shader_parameter("deep_water_blend_extent", ocean_half - half_world * 0.85)
	mat.set_shader_parameter("beach_height", 6.0)
	mat.set_shader_parameter("bog_height", 18.0)

	mat.set_shader_parameter("detail_scale", 0.08)
	mat.set_shader_parameter("detail_strength", 0.25)
	mat.set_shader_parameter("slope_rock_threshold", 0.04)
	mat.set_shader_parameter("slope_rock_blend_width", 0.35)
	mat.set_shader_parameter("beach_grass_blend_width", 14.0)
	mat.set_shader_parameter("beach_transition_noise", 0.6)
	mat.set_shader_parameter("transition_noise_strength", 0.4)
	mat.set_shader_parameter("bog_flatness_threshold", 0.12)
	mat.set_shader_parameter("world_size", world_size)
	mat.set_shader_parameter("edge_fade_outer", ocean_half)
	# Fade over the outer 50% of the expanse; never inside the game world
	mat.set_shader_parameter("edge_fade_world", (ocean_half - half_world) * 0.5)
	mat.set_shader_parameter("horizon_blend_color", Color(0.28, 0.36, 0.44))
	mat.set_shader_parameter("show_grid", false)
	mat.set_shader_parameter("tile_size", tile_size)
	mat.set_shader_parameter("grid_line_color", Color(0.15, 0.12, 0.1, 0.85))
	mat.set_shader_parameter("grid_line_width", 0.015)
	return mat


## Seabed corner quads filling the 4 diagonal gaps between terrain skirts, at the skirt outer depth.
## Call after build_terrain() (uses ocean_half and seabed_y).
func build_seabed_expanse() -> MeshInstance3D:
	var tile_size: float = world_grid.TILE_SIZE
	var world_size := float(world_grid.grid_size) * tile_size
	var inner := world_size * 0.5
	var oh := ocean_half
	var y := seabed_y
	var quads: Array = [
		[Vector3(-inner, y, -oh), Vector3(-oh, y, -oh), Vector3(-oh, y, -inner), Vector3(-inner, y, -inner)],
		[Vector3(inner, y, -oh), Vector3(inner, y, -inner), Vector3(oh, y, -inner), Vector3(oh, y, -oh)],
		[Vector3(-oh, y, oh), Vector3(-inner, y, oh), Vector3(-inner, y, inner), Vector3(-oh, y, inner)],
		[Vector3(inner, y, oh), Vector3(oh, y, oh), Vector3(oh, y, inner), Vector3(inner, y, inner)],
	]
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uv2s := PackedVector2Array()
	var idx := PackedInt32Array()
	var base := 0
	for q in quads:
		verts.append_array(q)
		for i in 4:
			norms.append(Vector3.UP)
			cols.append(Color(0, 0, 0, 1))
			uv2s.append(Vector2.ZERO)
		# Single-sided, facing up (seen from above through water)
		idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
		base += 4
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = idx
	var arr_mesh := ArrayMesh.new()
	arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "SeabedExpanse"
	mesh_instance.mesh = arr_mesh
	mesh_instance.position = Vector3(inner, 0.0, inner)
	var shader = load(TERRAIN_SHADER_PATH)
	if shader:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("beach_color", Color(0.64, 0.60, 0.48))
		mat.set_shader_parameter("grass_color", Color(0.28, 0.38, 0.22))
		mat.set_shader_parameter("rock_color", Color(0.30, 0.29, 0.27))
		mat.set_shader_parameter("water_level", WaveModel.WATER_LEVEL)
		mat.set_shader_parameter("shore_low", -150.0)  # Seabed always underwater; ensure underwater + deep_water blend
		mat.set_shader_parameter("underwater_mud", Color(0.38, 0.32, 0.26))
		mat.set_shader_parameter("underwater_sand", Color(0.52, 0.48, 0.40))
		mat.set_shader_parameter("underwater_rock", Color(0.28, 0.30, 0.32))
		mat.set_shader_parameter("underwater_seaweed", Color(0.22, 0.32, 0.24))
		mat.set_shader_parameter("underwater_variation_scale", 0.008)
		mat.set_shader_parameter("world_size", world_size)
		mat.set_shader_parameter("edge_fade_outer", oh)
		mat.set_shader_parameter("edge_fade_world", (oh - inner) * 0.5)
		# Deep water illusion: blend from inner edge (terrain) to outer edge (deep blue)
		mat.set_shader_parameter("deep_water_color", Color(0.03, 0.06, 0.14))
		mat.set_shader_parameter("deep_water_blend_start", inner)
		mat.set_shader_parameter("deep_water_blend_extent", oh - inner)
		mat.set_shader_parameter("show_grid", false)
		mat.set_shader_parameter("tile_size", tile_size)
		mesh_instance.material_override = mat
	else:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.02, 0.04, 0.10)
		mat.roughness = 0.95
		mat.metallic = 0.05
		mesh_instance.material_override = mat
	return mesh_instance


## Fades to zero at and below SURFACE_NOISE_MIN_HEIGHT so the waterline stays clean.
## Settlement tiles skip noise — the yard must match the heightmap terrace for building placement.
func _apply_surface_noise(heights: Array, n: int, sub_size: float) -> void:
	var coarse_noise := _surface_noise(world_grid.world_seed, SURFACE_NOISE_FREQUENCY)
	var fine_noise := _surface_noise(world_grid.world_seed + 7919, SURFACE_NOISE_FINE_FREQ)
	var jitter_noise := _surface_noise(world_grid.world_seed + 15887, SURFACE_NOISE_JITTER_FREQ)
	var affected := 0
	var max_displacement := 0.0
	for vx in range(n):
		for vz in range(n):
			var h: float = heights[vx][vz]
			if h <= SURFACE_NOISE_MIN_HEIGHT:
				continue
			var wx := vx * sub_size
			var wz := vz * sub_size
			var tile := Vector2i(int(floor(wx / world_grid.TILE_SIZE)), int(floor(wz / world_grid.TILE_SIZE)))
			if world_grid.is_tile_in_settlement(tile):
				continue
			var fade := clampf((h - SURFACE_NOISE_MIN_HEIGHT) / 3.0, 0.0, 1.0)
			var coarse := coarse_noise.get_noise_2d(wx, wz) * SURFACE_NOISE_AMPLITUDE
			var fine := fine_noise.get_noise_2d(wx, wz) * SURFACE_NOISE_FINE_AMP
			var jitter := jitter_noise.get_noise_2d(wx, wz) * SURFACE_NOISE_JITTER_AMP
			var displacement := (coarse + fine + jitter) * fade
			heights[vx][vz] = h + displacement
			affected += 1
			max_displacement = maxf(max_displacement, absf(displacement))
	print("  Surface noise: %d/%d vertices affected, max displacement %.2fm" % [affected, n * n, max_displacement])


## Re-pin founded yards to the height-field terrace after smooth/noise (#171).
## A short apron outside the 3×3 keeps the first idle-family ring gentle (no cliff at the edge).
const SETTLEMENT_MESH_APRON_M: float = 12.0

func _restore_settlement_terraces(heights: Array, n: int, sub_size: float) -> void:
	var centers: Array[Vector2i] = []
	for i in world_grid.settlement_tiles.size():
		var c: Vector2i = world_grid.settlement_tiles[i]
		if c.x >= 0 and c.y >= 0:
			centers.append(c)
	if centers.is_empty():
		return
	var tile_size: float = world_grid.TILE_SIZE
	var yard_half := tile_size * 1.5
	var restored := 0
	for vx in range(n):
		for vz in range(n):
			var wx := vx * sub_size
			var wz := vz * sub_size
			var tile := Vector2i(int(floor(wx / tile_size)), int(floor(wz / tile_size)))
			var best_center := Vector2i(-1, -1)
			var best_d := INF
			for c in centers:
				var cx := (float(c.x) + 0.5) * tile_size
				var cz := (float(c.y) + 0.5) * tile_size
				var d := maxf(absf(wx - cx), absf(wz - cz))
				if d < best_d:
					best_d = d
					best_center = c
			if best_center.x < 0:
				continue
			var on_yard := world_grid.is_tile_in_settlement(tile)
			var on_apron := best_d <= yard_half + SETTLEMENT_MESH_APRON_M
			if not on_yard and not on_apron:
				continue
			var terrace_h: float = height_field.height_at(
				(float(best_center.x) + 0.5) * tile_size,
				(float(best_center.y) + 0.5) * tile_size)
			if on_yard:
				heights[vx][vz] = terrace_h
			else:
				# Fade the apron so the surrounding hills still connect.
				var t := 1.0 - (best_d - yard_half) / SETTLEMENT_MESH_APRON_M
				heights[vx][vz] = lerpf(heights[vx][vz], terrace_h, clampf(t, 0.0, 1.0))
			restored += 1
	if restored > 0:
		print("  Settlement terraces restored: %d vertices" % restored)


static func _surface_noise(noise_seed: int, frequency: float) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency
	noise.seed = noise_seed
	noise.domain_warp_enabled = true
	noise.domain_warp_type = FastNoiseLite.DOMAIN_WARP_SIMPLEX
	noise.domain_warp_amplitude = SURFACE_NOISE_WARP_AMP
	noise.domain_warp_frequency = 0.01
	return noise


## Laplacian smoothing over the vertex height grid, double-buffered per iteration. Interior only; edges unchanged.
static func _smooth_height_grid(heights: Array, n: int, iterations: int, strength: float) -> void:
	if iterations <= 0 or strength <= 0.0:
		return
	for _iter in range(iterations):
		var next_heights: Array = []
		next_heights.resize(n)
		for vx in range(n):
			next_heights[vx] = (heights[vx] as Array).duplicate()
		for vx in range(1, n - 1):
			for vz in range(1, n - 1):
				var avg: float = (heights[vx - 1][vz] + heights[vx + 1][vz] + heights[vx][vz - 1] + heights[vx][vz + 1]) / 4.0
				next_heights[vx][vz] = lerpf(heights[vx][vz], avg, strength)
		for vx in range(n):
			heights[vx] = next_heights[vx]


## UV2.x and UV2.y both carry the soft farmland weight (shader reads either / both).
static func _farmland_uv2(weight: float) -> Vector2:
	var w := clampf(weight, 0.0, 1.0)
	return Vector2(w, w)


## Soft weight of a discrete terrain type at fractional tile coordinates.
## full_radius: distance from owning tile centre where weight stays 1.
## fade_radius: distance where weight reaches 0 (must be greater than full_radius).
static func type_weight_at(occupancy: Array, fx: float, fy: float, full_radius: float, fade_radius: float) -> float:
	var best_d := INF
	var tx0 := int(floor(fx)) - 1
	var ty0 := int(floor(fy)) - 1
	var grid_w: int = occupancy.size()
	for tx in range(tx0, tx0 + 4):
		if tx < 0 or tx >= grid_w:
			continue
		var row: Array = occupancy[tx]
		var grid_h: int = row.size()
		for ty in range(ty0, ty0 + 4):
			if ty < 0 or ty >= grid_h:
				continue
			if not bool(row[ty]):
				continue
			var d := Vector2(fx - (float(tx) + 0.5), fy - (float(ty) + 0.5)).length()
			if d < best_d:
				best_d = d
	if best_d == INF:
		return 0.0
	return smoothstep(fade_radius, full_radius, best_d)


static func _add_triangle(st: SurfaceTool, p1: Vector3, p2: Vector3, p3: Vector3, c1: Color, c2: Color, c3: Color, uv2_1: Vector2, uv2_2: Vector2, uv2_3: Vector2,
		uv_1 := Vector2.ZERO, uv_2 := Vector2.ZERO, uv_3 := Vector2.ZERO) -> void:
	st.set_uv(uv_1)
	st.set_uv2(uv2_1)
	st.set_color(c1)
	st.add_vertex(p1)
	st.set_uv(uv_2)
	st.set_uv2(uv2_2)
	st.set_color(c2)
	st.add_vertex(p2)
	st.set_uv(uv_3)
	st.set_uv2(uv2_3)
	st.set_color(c3)
	st.add_vertex(p3)


## BiomeMap layer weight at every mesh vertex, sampled in fractional tile coordinates.
func _biome_grid(n: int, layer: int) -> Array:
	var grid: Array = []
	grid.resize(n)
	for vx in range(n):
		var col := PackedFloat32Array()
		col.resize(n)
		for vz in range(n):
			col[vz] = BiomeMap.weight(layer, world_grid.world_seed,
				float(vx) / SUBDIVISIONS, float(vz) / SUBDIVISIONS)
		grid[vx] = col
	return grid


## Soft occupancy weight for a discrete terrain id at every mesh vertex.
func _terrain_type_weight_grid(n: int, terrain_id: String, full_radius: float, fade_radius: float) -> Array:
	var occupancy := _occupancy_for(terrain_id)
	var grid: Array = []
	grid.resize(n)
	for vx in range(n):
		var col := PackedFloat32Array()
		col.resize(n)
		for vz in range(n):
			col[vz] = type_weight_at(occupancy, float(vx) / SUBDIVISIONS, float(vz) / SUBDIVISIONS,
				full_radius, fade_radius)
		grid[vx] = col
	return grid


func _occupancy_for(terrain_id: String) -> Array:
	var grid_size: int = world_grid.grid_size
	var occupancy: Array = []
	occupancy.resize(grid_size)
	for x in range(grid_size):
		var row: Array = []
		row.resize(grid_size)
		for y in range(grid_size):
			row[y] = world_grid.get_terrain_at(Vector2i(x, y)) == terrain_id
		occupancy[x] = row
	return occupancy


static func _vertex_terrain_color(base: Color, steep_r: float, red_granite: float, rocks_weight: float) -> Color:
	var c := base
	c.r = steep_r
	c.g = rocks_weight
	c.b = red_granite
	return c


static func _with_biome(color: Color, red_granite: float) -> Color:
	var c := color
	c.b = red_granite
	return c


static func _terrain_color(terrain_type: String) -> Color:
	match terrain_type:
		Tiles.DeepSea.Id:
			return Color(0.08, 0.14, 0.20)
		Tiles.Coast.Id:
			return Color(0.12, 0.20, 0.26)
		Tiles.HardWoodForest.Id:
			return Color(0.20, 0.30, 0.20)
		Tiles.SoftWoodForest.Id:
			return Color(0.16, 0.24, 0.18)
		Tiles.Bog.Id:
			return Color(0.34, 0.35, 0.28)
		Tiles.Meadow.Id:
			return Color(0.34, 0.42, 0.28)
		Tiles.Farmland.Id:
			return Color(0.40, 0.44, 0.30)
		Tiles.Rocks.Id:
			return Color(0.42, 0.42, 0.40)
		_:
			return Color(0.36, 0.38, 0.34)
