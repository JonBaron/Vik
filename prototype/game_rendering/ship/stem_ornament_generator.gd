class_name StemOrnamentGenerator
extends RefCounted
## Stem ornaments (stavnpynt): a carved piece set on top of each stem, continuing the keel/stem post.
##
## One parameter, curl, runs from a short straight spike (0) through a hook (~0.3) and a scroll to a
## tight spiral of almost two turns (1), like the Oseberg prow. The centreline lies in the ship's centre
## plane and is defined by its heading angle theta(s) = theta0 + turn * (s/L)^(CURL_POWER + 1): curvature
## grows steadily along it, so the lower part is a gently bending neck and the end winds into a spiral that
## tightens toward its centre. The curl rolls back over the ship.
##
## The piece starts exactly on the keel's end face with the keel's cross-section, so it reads as one
## timber with the stem, while staying its own mesh surface (paintable separately).

## Total turning at curl = 1, in radians.
const MAX_TURN: float = 3.4 * PI
## Curvature grows as s^CURL_POWER along the ornament.
const CURL_POWER: float = 2.0
## Centreline length as a fraction of the beam: a spike at curl 0, plus this much more at curl 1.
const LENGTH_SPIKE: float = 0.35
const LENGTH_EXTRA: float = 1.1
## Cross-section at the tip relative to the keel's (in-plane depth, sideways thickness).
const TIP_DEPTH: float = 0.45
## The neck widens like a carved board (extra in-plane depth, relative to the keel's) before narrowing into the curl,
## over this fraction of the length.
const NECK_SWELL: float = 0.9
const NECK_END: float = 0.55
const TIP_THICKNESS: float = 0.6
## In-plane depth never exceeds this fraction of the local bend radius, so the turns of the spiral stay apart.
const MAX_DEPTH_PER_RADIUS: float = 0.3


## Append the bow and stern ornaments to `out`.
static func build(out: HullMeshGenerator.MeshBuffer, design: ShipDesignParams, cd: ShipCurveData) -> void:
	var beam := design.beam
	var half_kt := beam * HullMeshGenerator.KEEL_HALF_THICKNESS
	var half_kh := beam * HullMeshGenerator.KEEL_HALF_HEIGHT
	for is_bow in [false, true]:
		var t_end := 1.0 if is_bow else 0.0
		# Spine direction leaving the stem top upward (t increases toward the bow)
		var dir := cd.get_spine_tangent(t_end) * (1.0 if is_bow else -1.0)
		var base := cd.get_spine_point(t_end)
		# Turning toward the ship's interior: counter-clockwise (seen from +Z) at the bow, clockwise at the stern
		var turn_sign := 1.0 if is_bow else -1.0
		_build_one(out, base, dir, turn_sign, design.get_stem_curl(is_bow), beam, half_kt, half_kh)


static func _build_one(out: HullMeshGenerator.MeshBuffer, base: Vector3, dir: Vector3, turn_sign: float,
		curl: float, beam: float, half_kt: float, half_kh: float) -> void:
	var length := beam * (LENGTH_SPIKE + LENGTH_EXTRA * curl)
	var turn := MAX_TURN * curl
	var theta0 := atan2(dir.y, dir.x)
	var n_seg := 6 + int(ceil(turn / (PI / 20.0)))
	var sub := 4  # integration substeps per segment

	# Centreline samples: position, heading, in-plane depth and sideways thickness
	var pts := PackedVector3Array()
	var heads := PackedFloat32Array()
	var depths := PackedFloat32Array()
	var thicks := PackedFloat32Array()
	var p := base
	var ds := length / float(n_seg * sub)
	for i in range(n_seg + 1):
		var u := float(i) / float(n_seg)
		pts.append(p)
		heads.append(_heading(theta0, turn_sign, turn, u))
		var kappa := turn * (CURL_POWER + 1.0) * pow(u, CURL_POWER) / length
		var swell := NECK_SWELL * curl * sin(PI * minf(u / NECK_END, 1.0))
		var depth := half_kh * (lerpf(1.0, TIP_DEPTH, pow(u, 0.8)) + swell)
		if kappa > 1e-5:
			depth = minf(depth, MAX_DEPTH_PER_RADIUS / kappa)
		depths.append(depth)
		thicks.append(half_kt * lerpf(1.0, TIP_THICKNESS, u))
		if i == n_seg:
			break
		for k in range(sub):
			var um := (float(i * sub + k) + 0.5) / float(n_seg * sub)
			var h := _heading(theta0, turn_sign, turn, um)
			p += Vector3(cos(h), sin(h), 0.0) * ds

	# Rectangular section swept along the centreline: right = +Z (sideways), up = in-plane normal
	var right := Vector3(0, 0, 1)
	var vs := PackedFloat32Array()
	var run := 0.0
	for i in range(pts.size()):
		if i > 0:
			run += pts[i].distance_to(pts[i - 1])
		vs.append(run / (beam * 0.5))
	var faces := [[Vector2(-1, -1), Vector2(1, -1)], [Vector2(1, -1), Vector2(1, 1)], [Vector2(1, 1), Vector2(-1, 1)], [Vector2(-1, 1), Vector2(-1, -1)]]
	var n := pts.size()
	for face in faces:
		var a: Vector2 = face[0]
		var b: Vector2 = face[1]
		var mid := (a + b) * 0.5
		var start := out.vertices.size()
		for i in range(n):
			var tangent := Vector3(cos(heads[i]), sin(heads[i]), 0.0)
			var up := right.cross(tangent)
			var facing := (right * mid.x + up * mid.y).normalized()
			var ca := pts[i] + right * (thicks[i] * a.x) + up * (depths[i] * a.y)
			var cb := pts[i] + right * (thicks[i] * b.x) + up * (depths[i] * b.y)
			HullMeshGenerator._push_vertex(out, ca, facing, Vector2(0.0, vs[i]), cb - ca, tangent)
			HullMeshGenerator._push_vertex(out, cb, facing, Vector2(1.0, vs[i]), cb - ca, tangent)
		for i in range(n - 1):
			var i0 := start + i * 2
			HullMeshGenerator._push_quad(out, i0, i0 + 1, i0 + 3, i0 + 2, out.normals[i0])

	# End cap at the tip
	var tip_t := Vector3(cos(heads[n - 1]), sin(heads[n - 1]), 0.0)
	var tip_up := right.cross(tip_t)
	var cap := out.vertices.size()
	for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var q: Vector3 = pts[n - 1] + right * (thicks[n - 1] * c.x) + tip_up * (depths[n - 1] * c.y)
		HullMeshGenerator._push_vertex(out, q, tip_t, (c + Vector2.ONE) * 0.5, right, tip_up)
	HullMeshGenerator._push_quad(out, cap, cap + 1, cap + 2, cap + 3, tip_t)


static func _heading(theta0: float, turn_sign: float, turn: float, u: float) -> float:
	return theta0 + turn_sign * turn * pow(u, CURL_POWER + 1.0)
