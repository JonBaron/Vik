extends Control
## Generates billboard textures by rendering each Quaternius tree in 4 seasons to PNG.
## Run scene and press "Generer" to create 80 textures in res://game_rendering/world/assets/billboard_textures/

const QuaterniusScale = preload("res://game_rendering/terrain/quaternius_scale.gd")
const QuaterniusSeasonColors = preload("res://game_rendering/terrain/quaternius_season_colors.gd")
const QuaterniusBillboard = preload("res://game_rendering/terrain/quaternius_billboard.gd")

const FBX_BASE_PATH: String = "res://game_rendering/world/assets/Ultimate Nature Pack by Quaternius/FBX/"
## Output: user:// when running (res:// is read-only). Copy generated files to res://.../billboard_textures/
const OUTPUT_DIR_RES: String = "res://game_rendering/world/assets/billboard_textures/"
const TREE_SCENES: Array[String] = [
	"CommonTree_1.fbx", "CommonTree_2.fbx", "CommonTree_3.fbx", "CommonTree_4.fbx", "CommonTree_5.fbx",
	"BirchTree_1.fbx", "BirchTree_2.fbx", "BirchTree_3.fbx", "BirchTree_4.fbx", "BirchTree_5.fbx",
	"Willow_1.fbx", "Willow_2.fbx", "Willow_3.fbx", "Willow_4.fbx", "Willow_5.fbx",
	"PineTree_1.fbx", "PineTree_2.fbx", "PineTree_3.fbx", "PineTree_4.fbx", "PineTree_5.fbx"
]
const SEASON_NAMES: Array[String] = ["winter", "spring", "summer", "autumn"]
const VIEWPORT_SIZE: Vector2i = Vector2i(256, 512)

signal generation_complete(success: bool)

@onready var viewport: SubViewport = $SubViewport
@onready var camera: Camera3D = $SubViewport/Camera3D
@onready var status_label: Label = $VBox/StatusLabel
@onready var generate_btn: Button = $VBox/GenerateBtn
@onready var progress_bar: ProgressBar = $VBox/ProgressBar
@onready var close_btn: Button = $VBox/CloseBtn


func _ready() -> void:
	generate_btn.pressed.connect(_on_generate)
	close_btn.pressed.connect(_go_to_start_screen)
	progress_bar.visible = false
	status_label.text = "Klikk 'Generer' for å lage billboard-teksturer (80 stk)"


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_go_to_start_screen()
		get_viewport().set_input_as_handled()


func _go_to_start_screen() -> void:
	get_tree().change_scene_to_file("res://start_screen/start_screen.tscn")


func _get_output_dir() -> String:
	## When running from editor, try project path. Fallback to user://
	var global: String = ProjectSettings.globalize_path("res://")
	if global:
		var project_root: String = global.trim_suffix("/").trim_suffix("\\")
		return project_root.path_join("game_rendering").path_join("world").path_join("assets").path_join("billboard_textures")
	return "user://billboard_textures/"


func _on_generate() -> void:
	generate_btn.disabled = true
	progress_bar.visible = true
	var progress_cb := func(percent: float, status: String) -> void:
		progress_bar.value = percent
		status_label.text = status
	var success: bool = await generate_all(progress_cb)
	generate_btn.disabled = false
	if success:
		status_label.text = "Ferdig! 80 teksturer lagret."
	else:
		status_label.text = "Generering feilet. Sjekk at mappen finnes."


## Run generation programmatically. Returns true on success. progress_cb(percent, status) called during run.
func generate_all(progress_cb: Callable = Callable()) -> bool:
	if progress_cb.is_valid():
		progress_cb.call(0.0, "Starter...")
	await get_tree().process_frame

	var output_dir: String = _get_output_dir()
	var total: int = TREE_SCENES.size() * 4
	var done: int = 0
	var err_dir: Error = DirAccess.make_dir_recursive_absolute(output_dir)
	if err_dir != OK:
		if progress_cb.is_valid():
			progress_cb.call(0.0, "Kunne ikke opprette mappe: %s" % output_dir)
		generation_complete.emit(false)
		return false

	for scene_name in TREE_SCENES:
		var base_name: String = scene_name.get_basename()
		var is_deciduous: bool = QuaterniusBillboard.is_deciduous_tree(scene_name)

		for season in range(4):
			var status_str: String = "%s %s..." % [base_name, SEASON_NAMES[season]]
			if progress_cb.is_valid():
				progress_cb.call(float(done) / float(total) * 100.0, status_str)
			var ok: bool = await _render_and_save(scene_name, season, is_deciduous, base_name, output_dir)
			if not ok:
				if progress_cb.is_valid():
					progress_cb.call(0.0, "FEIL: %s %s" % [base_name, SEASON_NAMES[season]])
				generation_complete.emit(false)
				return false
			done += 1
			if progress_cb.is_valid():
				progress_cb.call(float(done) / float(total) * 100.0, status_str)
			await get_tree().process_frame

	if progress_cb.is_valid():
		progress_cb.call(100.0, "Ferdig! %d teksturer lagret." % total)
	generation_complete.emit(true)
	return true


func _render_and_save(scene_name: String, season: int, is_deciduous: bool, base_name: String, output_dir: String) -> bool:
	var path: String = FBX_BASE_PATH.path_join(scene_name)
	var scene: PackedScene = load(path) as PackedScene
	if not scene:
		push_error("BillboardGenerator: Could not load %s" % path)
		return false

	var instance: Node3D = scene.instantiate() as Node3D
	if not instance:
		return false

	instance.scale = Vector3(QuaterniusScale.ASSET_SCALE, QuaterniusScale.ASSET_SCALE, QuaterniusScale.ASSET_SCALE)
	instance.position = Vector3.ZERO
	_apply_foliage_season_to_instance(instance, season, is_deciduous)

	var container: Node3D = viewport.get_node("TreeContainer")
	for c in container.get_children():
		c.queue_free()
	container.add_child(instance)

	_fit_camera_to_tree(instance)

	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame

	var tex: ViewportTexture = viewport.get_texture()
	var img: Image = tex.get_image()
	if not img:
		push_error("BillboardGenerator: Failed to get image from viewport")
		instance.queue_free()
		return false

	var out_path: String = output_dir.path_join("%s_%s.png" % [base_name, SEASON_NAMES[season]])
	var err: Error = img.save_png(out_path)
	instance.queue_free()

	if err != OK:
		push_error("BillboardGenerator: Failed to save %s: %s" % [out_path, error_string(err)])
		return false
	return true


func _is_green_material(mat: Material) -> bool:
	if not mat is StandardMaterial3D:
		return false
	var c: Color = (mat as StandardMaterial3D).albedo_color
	var green_dominance: float = c.g - max(c.r, c.b)
	return green_dominance > 0.05 and c.g > 0.22


func _find_mesh_instances(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for child in node.get_children():
		out.append_array(_find_mesh_instances(child))
	return out


func _get_instance_aabb(instance: Node3D) -> AABB:
	var aabb: AABB = AABB()
	var first: bool = true
	for mi in _find_mesh_instances(instance):
		if not mi.mesh:
			continue
		var local_aabb: AABB = mi.mesh.get_aabb()
		var global_aabb: AABB = mi.global_transform * local_aabb
		if first:
			aabb = global_aabb
			first = false
		else:
			aabb = aabb.merge(global_aabb)
	return aabb


func _fit_camera_to_tree(instance: Node3D) -> void:
	var aabb: AABB = _get_instance_aabb(instance)
	if aabb.size.y <= 0:
		return
	var center: Vector3 = aabb.get_center()
	var margin: float = 1.15
	var aspect: float = float(VIEWPORT_SIZE.x) / float(VIEWPORT_SIZE.y)
	## With keep_aspect KEEP_HEIGHT, visible width = size * aspect. Need both fit.
	var ortho_size: float = max(aabb.size.y, aabb.size.x / aspect) * margin
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = ortho_size
	camera.position = center + Vector3(0.0, 0.0, 20.0)
	camera.look_at(center, Vector3.UP)


func _apply_foliage_season_to_instance(instance: Node, season: int, is_deciduous: bool) -> void:
	var foliage_count: int = 0
	for mesh_instance in _find_mesh_instances(instance):
		var mesh = mesh_instance.mesh
		if not mesh:
			continue
		for surface_idx in range(mesh.get_surface_count()):
			var orig_mat = mesh.surface_get_material(surface_idx)
			if not orig_mat or not _is_green_material(orig_mat):
				continue
			var mat = orig_mat.duplicate() as StandardMaterial3D
			mat.albedo_color = QuaterniusSeasonColors.get_foliage_color(season, foliage_count, is_deciduous)
			mesh_instance.set_surface_override_material(surface_idx, mat)
			foliage_count += 1
