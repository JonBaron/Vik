extends "res://tests/test_suite.gd"

func _run_tests() -> void:
	var sail := MastRiggingGenerator._create_sail(4.0, 3.0, 0.4, Color.RED, Color.WHITE)
	var mesh := sail.mesh as ArrayMesh
	check_eq(mesh.get_surface_count(), 4, "Four surfaces")
	var triangles := 0
	for i in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(i)
		var vertices: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		triangles += int(indices.size() / 3.0)
		check_eq(vertices.size(), 725, "Grid size")
		check_eq(arr[Mesh.ARRAY_TEX_UV].size(), 725, "UV count")
		check_eq(arr[Mesh.ARRAY_TEX_UV2].size(), 725, "UV2 count")
		check(sail.get_surface_override_material(i) is ShaderMaterial, "Cloth material")
		var consistent := true
		for j in range(0, indices.size(), 3):
			var a := indices[j]
			var b := indices[j + 1]
			var c := indices[j + 2]
			var face := (vertices[c] - vertices[a]).cross(vertices[b] - vertices[a])
			if face.dot(normals[a] + normals[b] + normals[c]) <= 0.0:
				consistent = false
				break
		check(consistent, "Clockwise winding agrees with normals")
	check_eq(triangles, 2688, "Triangle count")
	sail.free()
