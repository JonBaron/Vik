class_name Pennant
extends MeshInstance3D
## Long pointed pennant (vimpel) at the mast top. Every frame it turns to stream downwind, whatever the
## ship's heading, pitch or roll; the shader (pennant.gdshader) adds the flutter.
## The node keeps the name "Flag" so colour overrides find it.

const SHADER := preload("res://game_rendering/shaders/pennant.gdshader")
## Pennant length and hoist (height at the mast) as fractions of the beam.
const LENGTH_PER_BEAM: float = 1.6
const HOIST_PER_BEAM: float = 0.16
const SEGMENTS: int = 16


static func create(beam: float, color: Color) -> Pennant:
	var p := Pennant.new()
	p.name = "Flag"
	var length := beam * LENGTH_PER_BEAM
	var hoist := beam * HOIST_PER_BEAM
	# Two edges along +Z meeting at the tip; the upper edge stays level, the lower rises to it
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	for i in range(SEGMENTS + 1):
		var a := float(i) / float(SEGMENTS)
		verts.append(Vector3(0, 0, length * a))
		verts.append(Vector3(0, -hoist * (1.0 - a), length * a))
		for _k in 2:
			normals.append(Vector3.RIGHT)
		uvs.append(Vector2(a, 0.0))
		uvs.append(Vector2(a, 1.0))
	var indices := PackedInt32Array()
	for i in range(SEGMENTS):
		var t0 := i * 2
		indices.append_array([t0, t0 + 2, t0 + 3, t0, t0 + 3, t0 + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	# Flutter moves vertices sideways; keep the pennant from being culled at the edge of the view
	mesh.custom_aabb = AABB(Vector3(-length * 0.3, -hoist - length * 0.1, 0), Vector3(length * 0.6, hoist + length * 0.1, length))
	p.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("length_m", length)
	mat.set_shader_parameter("phase_offset", randf() * TAU)
	p.material_override = mat
	p.set_color(color)
	return p


func set_color(color: Color) -> void:
	var mat := material_override as ShaderMaterial
	if mat:
		mat.set_shader_parameter("color", color)


func _process(_delta: float) -> void:
	var downwind := ShipSailingController.downwind_direction()
	var side := Vector3.UP.cross(downwind).normalized()
	global_basis = Basis(side, Vector3.UP, downwind)
