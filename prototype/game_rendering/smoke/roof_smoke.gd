class_name RoofSmoke
extends MeshInstance3D
## Lightweight continuous plume: three crossed curved ribbons, no particles.
## Deliberately oversized and opaque: it is the map's "people live here" flag,
## so it must read from the strategic camera, not just up close.
## Visual only. Coordinates are metres; wind is the shared world downwind direction.
const SEGMENTS := 24
const HEIGHT := 26.0
const DRIFT := 12.0

static func create(seed_value: int, wind: Vector3 = Vector3.ZERO) -> RoofSmoke:
	var plume := RoofSmoke.new()
	plume.mesh = build_mesh(wind)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://game_rendering/smoke/roof_smoke.gdshader")
	mat.set_shader_parameter("phase", float(posmod(seed_value, 997)) / 997.0 * TAU)
	plume.material_override = mat
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return plume

static func build_mesh(wind: Vector3) -> ArrayMesh:
	var direction := Vector3(wind.x, 0.0, wind.z).normalized()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ribbon in range(3):
		var side := Vector3.RIGHT.rotated(Vector3.UP, float(ribbon) * PI / 3.0)
		for i in range(SEGMENTS):
			var a := float(i) / SEGMENTS
			var b := float(i + 1) / SEGMENTS
			_vertex(st, direction, side, a, 0.0)
			_vertex(st, direction, side, b, 0.0)
			_vertex(st, direction, side, b, 1.0)
			_vertex(st, direction, side, a, 0.0)
			_vertex(st, direction, side, b, 1.0)
			_vertex(st, direction, side, a, 1.0)
	st.generate_normals()
	return st.commit()

static func _vertex(st: SurfaceTool, direction: Vector3, side: Vector3, h: float, u: float) -> void:
	var center := Vector3.UP * HEIGHT * h + direction * DRIFT * h * h
	var width := lerpf(0.8, 10.0, h)
	st.set_uv(Vector2(u, h))
	st.add_vertex(center + side * width * (u - 0.5))
