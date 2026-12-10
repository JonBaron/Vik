class_name BuildingMeshUtils
extends RefCounted
## Low-poly geometry helpers shared by the procedural building generators (logs, boxes, slabs).
## All helpers append triangles to a SurfaceTool begun with PRIMITIVE_TRIANGLES and use vertex colors.

const LOG_SIDES: int = 8


## A hewn log: 8-sided prism from a to b with flat top/bottom, end caps (the visible laft heads).
## `squash` < 1 flattens the log vertically so stacked courses sit tight.
static func add_log(st: SurfaceTool, a: Vector3, b: Vector3, radius: float, color: Color, squash: float = 0.85, uv_scale: float = 0.6) -> void:
	var axis := b - a
	var length := axis.length()
	if length < 0.01:
		return
	var d := axis / length
	var up := Vector3.UP if absf(d.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var side := d.cross(up).normalized()
	up = side.cross(d).normalized()
	var ring_a: Array[Vector3] = []
	var ring_b: Array[Vector3] = []
	var normals: Array[Vector3] = []
	for i in range(LOG_SIDES):
		var ang := TAU * (float(i) + 0.5) / LOG_SIDES
		var off := side * cos(ang) * radius + up * sin(ang) * radius * squash
		ring_a.append(a + off)
		ring_b.append(b + off)
		normals.append((side * cos(ang) + up * sin(ang) / squash).normalized())
	var u_end := length * uv_scale
	for i in range(LOG_SIDES):
		var j := (i + 1) % LOG_SIDES
		var v0 := float(i) / LOG_SIDES
		var v1 := float(i + 1) / LOG_SIDES
		_vert(st, ring_a[i], normals[i], Vector2(0, v0), color)
		_vert(st, ring_b[j], normals[j], Vector2(u_end, v1), color)
		_vert(st, ring_b[i], normals[i], Vector2(u_end, v0), color)
		_vert(st, ring_a[i], normals[i], Vector2(0, v0), color)
		_vert(st, ring_a[j], normals[j], Vector2(0, v1), color)
		_vert(st, ring_b[j], normals[j], Vector2(u_end, v1), color)
	var end_color := color.darkened(0.12)
	for i in range(1, LOG_SIDES - 1):
		_vert(st, ring_a[0], -d, Vector2(0.5, 0.5), end_color)
		_vert(st, ring_a[i + 1], -d, Vector2(0.5, 0.5), end_color)
		_vert(st, ring_a[i], -d, Vector2(0.5, 0.5), end_color)
		_vert(st, ring_b[0], d, Vector2(0.5, 0.5), end_color)
		_vert(st, ring_b[i], d, Vector2(0.5, 0.5), end_color)
		_vert(st, ring_b[i + 1], d, Vector2(0.5, 0.5), end_color)


## Axis-aligned box (in the given basis) centred at `center` with full extents `size`.
static func add_box(st: SurfaceTool, center: Vector3, size: Vector3, color: Color, basis := Basis.IDENTITY) -> void:
	var h := size * 0.5
	var c: Array[Vector3] = []
	for k in range(8):
		var p := Vector3(h.x if k & 1 else -h.x, h.y if k & 2 else -h.y, h.z if k & 4 else -h.z)
		c.append(center + basis * p)
	add_hexahedron(st, c, color)


## Slab under a top quad (p0..p3 counter-clockwise seen from above), extruded down along -normal.
static func add_slab(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, thickness: float, color: Color) -> void:
	var n := (p1 - p0).cross(p3 - p0).normalized()
	if n.y < 0.0:
		n = -n
	var t := n * thickness
	# Corner order as add_box: bit0 = p0→p1 direction, bit1 = top, bit2 = p0→p3 direction
	add_hexahedron(st, [p0 - t, p1 - t, p0, p1, p3 - t, p2 - t, p3, p2], color)


## Hexahedron from 8 corners indexed by bits (x: bit0, y: bit1, z: bit2), flat-shaded.
static func add_hexahedron(st: SurfaceTool, c: Array, color: Color) -> void:
	var faces := [
		[0, 2, 3, 1], [4, 5, 7, 6],  # -z, +z
		[0, 4, 6, 2], [1, 3, 7, 5],  # -x, +x
		[0, 1, 5, 4], [2, 6, 7, 3],  # -y, +y
	]
	var centroid := Vector3.ZERO
	for p in c:
		centroid += p
	centroid /= 8.0
	for f in faces:
		var a: Vector3 = c[f[0]]
		var b: Vector3 = c[f[1]]
		var cc: Vector3 = c[f[2]]
		var dd: Vector3 = c[f[3]]
		var n := (b - a).cross(cc - a).normalized()
		var face_center := (a + b + cc + dd) * 0.25
		if n.dot(face_center - centroid) < 0.0:
			n = -n
			var tmp := b
			b = dd
			dd = tmp
		var w := (b - a).length()
		var hgt := (dd - a).length()
		_vert(st, a, n, Vector2(0, 0), color)
		_vert(st, cc, n, Vector2(w, hgt), color)
		_vert(st, b, n, Vector2(w, 0), color)
		_vert(st, a, n, Vector2(0, 0), color)
		_vert(st, dd, n, Vector2(0, hgt), color)
		_vert(st, cc, n, Vector2(w, hgt), color)


static func _vert(st: SurfaceTool, p: Vector3, n: Vector3, uv: Vector2, color: Color) -> void:
	st.set_color(color)
	st.set_normal(n)
	st.set_uv(uv)
	st.add_vertex(p)


## Lengthwise wood grain (u along the log), generated once; tiles in both directions.
static var _grain_texture: ImageTexture = null


static func wood_grain_texture() -> ImageTexture:
	if _grain_texture:
		return _grain_texture
	var noise := FastNoiseLite.new()
	noise.seed = 4711
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 1.0
	var w := 256
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in range(h):
		for x in range(w):
			# Stretched along x: long streaks; checks (cracks) are rare dark lines.
			var fx := float(x) / w * 3.0
			var fy := float(y) / h * 14.0
			var g := noise.get_noise_2d(fx, fy) * 0.5 + 0.5
			var fine := noise.get_noise_2d(fx * 6.0 + 40.0, fy * 2.0) * 0.5 + 0.5
			var v := 0.78 + g * 0.16 + fine * 0.08
			if absf(noise.get_noise_2d(fx * 0.7 + 90.0, fy * 0.9)) < 0.025:
				v *= 0.6
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	_grain_texture = ImageTexture.create_from_image(img)
	return _grain_texture


## Mottled turf roof colors (grass, moss, dry straw, bare soil), multiplied by the vertex color.
static var _turf_texture: ImageTexture = null


static func turf_texture() -> ImageTexture:
	if _turf_texture:
		return _turf_texture
	var noise := FastNoiseLite.new()
	noise.seed = 1337
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_octaves = 4
	noise.frequency = 0.03
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var grass := Color(1.0, 1.0, 1.0)
	var moss := Color(0.82, 1.02, 0.85)
	var straw := Color(1.45, 1.25, 1.05)
	var soil := Color(0.85, 0.7, 0.6)
	for y in range(size):
		for x in range(size):
			var a := noise.get_noise_2d(x, y) * 0.5 + 0.5
			var b := noise.get_noise_2d(x * 3.0 + 500.0, y * 3.0) * 0.5 + 0.5
			var c := grass.lerp(moss, smoothstep(0.35, 0.65, b))
			c = c.lerp(straw, smoothstep(0.6, 0.75, a) * 0.8)
			c = c.lerp(soil, smoothstep(0.78, 0.9, b) * 0.6)
			var speck := noise.get_noise_2d(x * 12.0, y * 12.0 + 900.0) * 0.12
			var k := 0.62 * (1.0 + speck)
			img.set_pixel(x, y, Color(minf(c.r * k, 1.0), minf(c.g * k, 1.0), minf(c.b * k, 1.0)))
	img.generate_mipmaps()
	_turf_texture = ImageTexture.create_from_image(img)
	return _turf_texture


## Straw for thatch: fibres along v (down the slope), faint horizontal courses; tiles both ways.
static var _straw_texture: ImageTexture = null


static func straw_texture() -> ImageTexture:
	if _straw_texture:
		return _straw_texture
	var noise := FastNoiseLite.new()
	noise.seed = 2024
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.25
	var size := 128
	# Seamless noise squeezed to a few rows and stretched back: fibres along v.
	var fibres := noise.get_seamless_image(size, 6)
	fibres.resize(size, size, Image.INTERPOLATE_CUBIC)
	noise.frequency = 0.04
	var clumps := noise.get_seamless_image(size, size)
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in range(size):
		var course := 0.5 + 0.5 * cos(float(y) / size * TAU * 4.0)
		for x in range(size):
			var v := 0.68 + fibres.get_pixel(x, y).r * 0.26 + clumps.get_pixel(x, y).r * 0.12 - course * course * 0.1
			img.set_pixel(x, y, Color(v * 1.04, v, v * 0.92))
	img.generate_mipmaps()
	_straw_texture = ImageTexture.create_from_image(img)
	return _straw_texture


## Clay daub over wattle: mottled clay with faint horizontal bulges from the woven rods and fine
## cracks. Seamless; meant for metric UVs / triplanar mapping.
static var _daub_texture: ImageTexture = null


static func daub_texture() -> ImageTexture:
	if _daub_texture:
		return _daub_texture
	var size := 128
	var noise := FastNoiseLite.new()
	noise.seed = 77
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.03
	noise.fractal_octaves = 4
	var mottle := noise.get_seamless_image(size, size)
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	noise.frequency = 0.035
	var cracks := noise.get_seamless_image(size, size)
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in range(size):
		var rods := 0.5 + 0.5 * cos(float(y) / size * TAU * 6.0)
		for x in range(size):
			var v := 0.78 + mottle.get_pixel(x, y).r * 0.25 + rods * 0.06
			v *= 1.0 - (1.0 - smoothstep(0.0, 0.03, cracks.get_pixel(x, y).r)) * 0.15
			img.set_pixel(x, y, Color(minf(v, 1.0), minf(v * 0.98, 1.0), minf(v * 0.95, 1.0)))
	img.generate_mipmaps()
	_daub_texture = ImageTexture.create_from_image(img)
	return _daub_texture
