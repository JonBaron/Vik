class_name HumanMeshBuilder
extends RefCounted
## Builds the softly shaded, skinned body mesh (body, clothes and hair in one surface,
## coloured per vertex) for a HumanBodyParams + joint layout from HumanSkeletonBuilder.
## Parts are lofted rings; every ring carries bone weights so the mesh follows the skeleton.
## Loft sides get smooth vertex normals; caps and the nose stay flat.

const S = preload("res://game_rendering/people/human_skeleton_builder.gd")

## Head cross-sections from chin (t = 0) to crown: t, half width, half depth, forward offset
## (all in head heights).
const HEAD_PROFILE: Array[Vector4] = [
	Vector4(0.0, 0.12, 0.10, 0.20),
	Vector4(0.08, 0.22, 0.25, 0.09),
	Vector4(0.26, 0.30, 0.37, 0.03),
	Vector4(0.50, 0.335, 0.415, 0.0),
	Vector4(0.74, 0.325, 0.41, -0.02),
	Vector4(0.90, 0.25, 0.32, -0.03),
	Vector4(0.98, 0.12, 0.15, -0.03),
]
const HEAD_SEGMENTS: int = 10
## Ring resolution multiplier applied to every part's segment count.
const DETAIL: float = 1.5
const ARC_POINTS: int = 16

var p: HumanBodyParams
var j: Dictionary
var H: float
var hh: float
var _pos := PackedVector3Array()
var _nrm := PackedVector3Array()
var _col := PackedColorArray()
var _bones := PackedInt32Array()
var _wts := PackedFloat32Array()

# Torso measurements shared by clothing parts
var _hip_w: float
var _hip_d: float
var _waist_w: float
var _waist_d: float
var _belly_z: float
var _chest_d: float
var _chest_w: float
var _bust_z: float
var _shoulder_w: float


static func build(params: HumanBodyParams, joints: Dictionary) -> ArrayMesh:
	var b := HumanMeshBuilder.new()
	b.p = params
	b.j = joints
	b.H = joints["H"]
	b.hh = joints["head_h"]
	b._torso()
	b._neck_and_head()
	b._hair()
	b._beard()
	for side in [1.0, -1.0]:
		b._leg(side)
		b._foot(side)
		b._arm(side)
		b._hand(side)
	if params.outfit == HumanBodyParams.Outfit.DRESS:
		b._dress()
	else:
		b._tunic_skirt()
	b._belt_and_pouches()
	if params.has_shawl:
		b._shawl()
	return b._commit()


# --- Body parts -------------------------------------------------------------

func _torso() -> void:
	var f := p.femininity
	var m := p.maturity
	var bw := lerpf(0.97, 1.22, p.build)
	var belly := lerpf(0.92, 1.38, p.build)
	_hip_w = lerpf(0.112, lerpf(0.088, 0.104, f) * bw, m) * H
	_hip_d = lerpf(0.08, (0.06 + 0.006 * f) * bw, m) * H
	_waist_w = lerpf(0.108, lerpf(0.08, 0.068, f) * belly, m) * H
	_waist_d = lerpf(0.08, 0.05 * belly, m) * H
	_belly_z = H * 0.014 * (belly - 1.0) * m
	var chest_w := lerpf(0.108, lerpf(0.104, 0.09, f) * bw, m) * H
	_chest_d = lerpf(0.078, (0.058 + 0.012 * f) * bw, m) * H
	var shoulder_w := lerpf(0.11, lerpf(0.124, 0.104, f) * lerpf(0.97, 1.1, p.build), m) * H
	var bust_z := H * 0.012 * f * m
	_chest_w = chest_w
	_bust_z = bust_z
	_shoulder_w = shoulder_w

	var hj: float = j["hip_joint_y"]
	var apron := p.outfit == HumanBodyParams.Outfit.DRESS
	var low_col := p.under_color if apron else p.main_color
	var high_col := low_col
	var rings := [
		_ring_y(hj - 0.045 * H, _hip_w * 0.62, _hip_d * 0.7, 0.0, {S.HIPS: 1.0}, low_col),
		_ring_y(hj, _hip_w, _hip_d, -0.004 * H, {S.HIPS: 1.0}, low_col),
		_ring_y(j["hips_y"] + 0.02 * H, (_hip_w + _waist_w) * 0.5, (_hip_d + _waist_d) * 0.5,
			_belly_z * 0.5, {S.HIPS: 0.6, S.SPINE: 0.4}, low_col),
		_ring_y(j["spine_y"], _waist_w, _waist_d, _belly_z, {S.SPINE: 1.0}, low_col),
		_ring_y(lerpf(j["spine_y"], j["chest_y"], 0.55), lerpf(_waist_w, chest_w, 0.6),
			lerpf(_waist_d, _chest_d, 0.6), lerpf(_belly_z, bust_z * 0.5, 0.5),
			{S.SPINE: 0.5, S.CHEST: 0.5}, low_col),
		_ring_y(j["chest_y"], chest_w, _chest_d, bust_z, {S.CHEST: 1.0}, high_col),
		_ring_y(j["shoulder_y"] - 0.03 * H, shoulder_w * 0.96, _chest_d * 0.88, -0.002 * H,
			{S.CHEST: 1.0}, high_col),
		_ring_y(j["shoulder_y"], shoulder_w * 0.98, _chest_d * 0.76, -0.004 * H, {S.CHEST: 1.0}, high_col),
		_ring_y(j["shoulder_y"] + 0.012 * H, shoulder_w * 0.72, _chest_d * 0.62, -0.005 * H, {S.CHEST: 1.0},
			p.trim_color if p.has_trim and not apron else high_col),
		_ring_y(j["neck_base_y"] + 0.006 * H, 0.05 * H, 0.042 * H, -0.006 * H,
			{S.CHEST: 0.5, S.NECK: 0.5}, p.trim_color if p.has_trim and not apron else high_col),
	]
	_loft(rings, true, true)


func _neck_and_head() -> void:
	var nw := lerpf(1.12, 1.0, p.maturity) * lerpf(0.94, 1.1, p.build) * (1.0 - 0.1 * p.femininity)
	var chin: float = j["chin_y"]
	var skin := p.skin_color
	_loft([
		_ring_y(j["neck_base_y"] - 0.012 * H, 0.033 * H * nw, 0.033 * H * nw, -0.006 * H,
			{S.CHEST: 0.4, S.NECK: 0.6}, skin),
		_ring_y(lerpf(j["neck_base_y"], chin, 0.5), 0.03 * H * nw, 0.03 * H * nw, -0.004 * H,
			{S.NECK: 1.0}, skin),
		_ring_y(chin + 0.12 * hh, 0.029 * H * nw, 0.029 * H * nw, 0.0, {S.NECK: 0.3, S.HEAD: 0.7}, skin),
	], false, true)

	var head_rings := []
	for prof in HEAD_PROFILE:
		head_rings.append(_head_ring(prof.x, 1.0, skin))
	head_rings[head_rings.size() - 1]["cap"] = Vector3(0, 0.02 * hh, 0)
	_loft(head_rings, true, true)

	var w := {S.HEAD: 1.0}
	var prof_n := _head_profile(0.42)
	var base := Vector3(0, chin + 0.42 * hh, j["head_z"] + (prof_n.z + prof_n.y * 0.93) * hh)
	var top := base + Vector3(0, 0.1 * hh, -0.01 * hh)
	var bl := base + Vector3(-0.055 * hh, -0.05 * hh, 0)
	var br := base + Vector3(0.055 * hh, -0.05 * hh, 0)
	var tip := base + Vector3(0, -0.04 * hh, 0.09 * hh)
	var mid := (top + bl + br) / 3.0
	for tri in [[top, bl, tip], [top, tip, br], [bl, br, tip]]:
		var out: Vector3 = (tri[0] + tri[1] + tri[2]) / 3.0 - mid
		_tri(tri[0], tri[1], tri[2], w, w, w, skin, out)

	_eyes()
	for side in [1.0, -1.0]:
		var prof_e := _head_profile(0.45)
		var c := Vector3(side * prof_e.x * 0.9 * hh, chin + 0.45 * hh, j["head_z"] - 0.04 * hh)
		_loft([
			_ring(c, Vector3.UP, Vector3.BACK, 0.1 * hh, 0.06 * hh, 6, w, skin),
			_ring(c + Vector3(side * 0.09 * hh, 0, -0.01 * hh), Vector3.UP, Vector3.BACK,
				0.08 * hh, 0.045 * hh, 6, w, skin),
		], false, true)


func _eyes() -> void:
	var t := 0.53
	var pr := _head_profile(t)
	var col := Color("#2b211b")
	for side in [1.0, -1.0]:
		var x: float = 0.13 * hh * side
		var surf := pr.y * hh * sqrt(maxf(0.0, 1.0 - pow(absf(x) / (pr.x * hh), 2.0)))
		var c := Vector3(x, j["chin_y"] + t * hh, j["head_z"] + pr.z * hh + surf - 0.012 * hh)
		var rings := [
			_ring(c, Vector3.RIGHT, Vector3.UP, 0.04 * hh, 0.026 * hh, 6, {S.HEAD: 1.0}, col),
			_ring(c + Vector3(0, 0, 0.018 * hh), Vector3.RIGHT, Vector3.UP, 0.03 * hh, 0.019 * hh, 6,
				{S.HEAD: 1.0}, col),
		]
		rings[1]["cap"] = Vector3(0, 0, 0.004 * hh)
		_loft(rings, false, true)


func _hair() -> void:
	var hair := p.hair_color
	match p.hair_style:
		HumanBodyParams.Hair.SHORT:
			_hair_cap(1.1, 0.22, 0.22, 0.0, hair)
		HumanBodyParams.Hair.LONG:
			_hair_cap(1.12, 0.2, 0.3, 0.0, hair)
			_hair_curtain(hair, p.femininity > 0.5)
		HumanBodyParams.Hair.BRAID:
			_hair_cap(1.1, 0.22, 0.28, 0.0, hair)
			_braid(hair)
		HumanBodyParams.Hair.BUN:
			_hair_cap(1.08, 0.22, 0.28, 0.0, hair)
			var c := Vector3(0, j["chin_y"] + 0.8 * hh, j["head_z"] - 0.4 * hh)
			_loft([
				_ring(c + Vector3(0, -0.1 * hh, 0), Vector3.RIGHT, Vector3.BACK, 0.07 * hh, 0.07 * hh, 6, {S.HEAD: 1.0}, hair),
				_ring(c, Vector3.RIGHT, Vector3.BACK, 0.14 * hh, 0.13 * hh, 6, {S.HEAD: 1.0}, hair),
				_ring(c + Vector3(0, 0.1 * hh, 0), Vector3.RIGHT, Vector3.BACK, 0.07 * hh, 0.07 * hh, 6, {S.HEAD: 1.0}, hair),
			], true, true)
		HumanBodyParams.Hair.SCARF:
			_hair_cap(1.13, 0.12, 0.42, 0.04, p.headwear_color)
			_hair_curtain(p.headwear_color, false)
		HumanBodyParams.Hair.CAP:
			_hair_cap(1.03, 0.2, 0.2, 0.0, hair)
			_hair_cap(1.13, 0.17, 0.06, 0.16, p.headwear_color, [0.55, 0.7, 0.82, 0.92, 0.98])
		HumanBodyParams.Hair.BALD:
			var arc := Vector2(deg_to_rad(160), deg_to_rad(380))
			_loft([_head_ring(0.58, 1.05, hair, arc), _head_ring(0.3, 1.07, hair, arc)], false, false, false, true)


func _beard() -> void:
	if p.beard_style == HumanBodyParams.Beard.NONE:
		return
	var hair := p.hair_color
	var arc := Vector2(deg_to_rad(-25), deg_to_rad(205))
	var chin: float = j["chin_y"]
	var hz: float = j["head_z"]
	var r0 := _head_ring(0.46, 1.05, hair, arc)
	var pts: PackedVector3Array = r0["pts"]
	for k in pts.size():
		var front := maxf(0.0, (pts[k].z - r0["c"].z) / (0.415 * hh))
		pts[k].y -= front * 0.22 * hh
	r0["pts"] = pts
	var rings := [
		r0,
		_head_ring(0.2, 1.16, hair, arc),
		_ring(Vector3(0, chin - 0.04 * hh, hz + 0.1 * hh), Vector3.RIGHT, Vector3.BACK,
			0.23 * hh, 0.25 * hh, 0, {S.HEAD: 1.0}, hair, arc),
	]
	if p.beard_style == HumanBodyParams.Beard.LONG:
		rings.append(_ring(Vector3(0, chin - 0.2 * hh, hz + 0.18 * hh), Vector3.RIGHT, Vector3.BACK,
			0.18 * hh, 0.17 * hh, 0, {S.HEAD: 0.8, S.NECK: 0.2}, hair, arc))
		rings.append(_ring(Vector3(0, chin - 0.36 * hh, hz + 0.22 * hh), Vector3.RIGHT, Vector3.BACK,
			0.09 * hh, 0.08 * hh, 0, {S.HEAD: 0.6, S.NECK: 0.4}, hair, arc))
	_loft(rings, false, true, false, true)


func _leg(side: float) -> void:
	var sfx := ".L" if side > 0.0 else ".R"
	var ul := S.UPPER_LEG_L if side > 0.0 else S.UPPER_LEG_R
	var ll := S.LOWER_LEG_L if side > 0.0 else S.LOWER_LEG_R
	var ft := S.FOOT_L if side > 0.0 else S.FOOT_R
	var hip: Vector3 = j["UpperLeg" + sfx]
	var knee: Vector3 = j["LowerLeg" + sfx]
	var ankle: Vector3 = j["Foot" + sfx]
	var bw := lerpf(0.95, 1.24, p.build)
	var dress := p.outfit == HumanBodyParams.Outfit.DRESS
	var baggy := 1.0 if dress else 1.22
	var thigh := _thigh_r()
	var knee_r := 0.028 * H * bw * baggy
	var calf := 0.033 * H * bw * (1.08 if p.has_wraps and not dress else 1.0)
	var ankle_r := 0.019 * H
	var upper := p.wrap_color if dress else p.trouser_color
	var lower := p.wrap_color if (dress or p.has_wraps) else p.trouser_color
	var X := Vector3.RIGHT
	var Z := Vector3.BACK
	_loft([
		_ring(hip + Vector3(0, 0.012 * H, 0), X, Z, thigh * 0.88, thigh * 0.88, 8, {ul: 0.5, S.HIPS: 0.5}, upper),
		_ring(hip + Vector3(0, -0.04 * H, 0), X, Z, thigh, thigh, 8, {ul: 0.85, S.HIPS: 0.15}, upper),
		_ring(hip.lerp(knee, 0.55), X, Z, thigh * 0.82, thigh * 0.82, 8, {ul: 1.0}, upper),
		_ring(knee + Vector3(0, 0.025 * H, 0), X, Z, knee_r * 1.12, knee_r * 1.12, 8, {ul: 0.8, ll: 0.2}, upper),
		_ring(knee, X, Z, knee_r, knee_r, 8, {ul: 0.5, ll: 0.5}, upper),
		_ring(knee + Vector3(0, -0.035 * H, -0.004 * H), X, Z, calf * 0.95, calf * 0.95, 8, {ll: 0.85, ul: 0.15}, lower),
		_ring(knee.lerp(ankle, 0.35) + Vector3(0, 0, -0.006 * H), X, Z, calf, calf, 8, {ll: 1.0}, lower),
		_ring(knee.lerp(ankle, 0.75), X, Z, ankle_r * 1.15, ankle_r * 1.15, 8, {ll: 1.0}, lower),
		_ring(ankle + Vector3(0, 0.01 * H, 0), X, Z, ankle_r, ankle_r, 8, {ll: 0.7, ft: 0.3}, lower),
	], false, true)


func _thigh_r() -> float:
	var baggy := 1.0 if p.outfit == HumanBodyParams.Outfit.DRESS else 1.12
	return lerpf(0.058, 0.05 * (1.0 + 0.06 * p.femininity), p.maturity) * H \
		* lerpf(0.95, 1.24, p.build) * baggy


## Half width a skirt needs at the hips to cover both thighs.
func _skirt_hip_w() -> float:
	var hip_x: float = j["UpperLeg.L"].x
	return maxf(_hip_w * 1.07, hip_x + _thigh_r() + 0.006 * H)


func _foot(side: float) -> void:
	var sfx := ".L" if side > 0.0 else ".R"
	var ft := S.FOOT_L if side > 0.0 else S.FOOT_R
	var a: Vector3 = j["Foot" + sfx]
	var w := {ft: 1.0}
	var shoe := p.shoe_color
	var X := Vector3.RIGHT
	var Y := Vector3.UP
	var rings := [
		_ring(Vector3(a.x, 0.026 * H, a.z - 0.03 * H), X, Y, 0.021 * H, 0.026 * H, 8, w, shoe),
		_ring(Vector3(a.x, 0.035 * H, a.z + 0.005 * H), X, Y, 0.026 * H, 0.035 * H, 8, w, shoe),
		_ring(Vector3(a.x * 1.04, 0.021 * H, a.z + 0.06 * H), X, Y, 0.029 * H, 0.021 * H, 8, w, shoe),
		_ring(Vector3(a.x * 1.06, 0.014 * H, a.z + 0.105 * H), X, Y, 0.025 * H, 0.014 * H, 8, w, shoe),
	]
	rings[3]["cap"] = Vector3(0, -0.002 * H, 0.012 * H)
	_loft(rings, true, true)


func _arm(side: float) -> void:
	var sfx := ".L" if side > 0.0 else ".R"
	var ua := S.UPPER_ARM_L if side > 0.0 else S.UPPER_ARM_R
	var la := S.LOWER_ARM_L if side > 0.0 else S.LOWER_ARM_R
	var hd := S.HAND_L if side > 0.0 else S.HAND_R
	var sh: Vector3 = j["UpperArm" + sfx]
	var el: Vector3 = j["LowerArm" + sfx]
	var wr: Vector3 = j["Hand" + sfx]
	var d: Vector3 = j["arm_dir" + sfx]
	var fr := _frame(d)
	var u: Vector3 = fr[0]
	var v: Vector3 = fr[1]
	var ar := lerpf(1.0, 1.3, p.build) * (1.0 - 0.1 * p.femininity) * lerpf(1.1, 1.0, p.maturity)
	var sleeve := p.under_color if p.outfit == HumanBodyParams.Outfit.DRESS else p.main_color
	var cuff := p.trim_color if p.has_trim else sleeve
	if p.has_bracers:
		_loft([
			_ring(el.lerp(wr, 0.42), u, v, 0.0205 * H * ar, 0.0225 * H * ar, 8, {la: 1.0}, p.bracer_color),
			_ring(el.lerp(wr, 0.5), u, v, 0.0215 * H * ar, 0.0235 * H * ar, 8, {la: 1.0}, p.bracer_color),
			_ring(el.lerp(wr, 0.9), u, v, 0.019 * H * ar, 0.021 * H * ar, 8, {la: 1.0}, p.bracer_color),
			_ring(el.lerp(wr, 0.97), u, v, 0.0175 * H * ar, 0.0195 * H * ar, 8, {la: 0.9, hd: 0.1}, p.bracer_color),
		], false, false)
	var rings := [
		_ring(sh - d * 0.02 * H, u, v, 0.013 * H * ar, 0.015 * H * ar, 8, {S.CHEST: 1.0}, sleeve),
		_ring(sh - d * 0.008 * H, u, v, 0.02 * H * ar, 0.022 * H * ar, 8, {ua: 0.3, S.CHEST: 0.7}, sleeve),
		_ring(sh, u, v, 0.023 * H * ar, 0.025 * H * ar, 8, {ua: 0.45, S.CHEST: 0.55}, sleeve),
		_ring(sh + d * 0.02 * H, u, v, 0.025 * H * ar, 0.026 * H * ar, 8, {ua: 0.85, S.CHEST: 0.15}, sleeve),
		_ring(sh.lerp(el, 0.5), u, v, 0.021 * H * ar, 0.021 * H * ar, 8, {ua: 1.0}, sleeve),
		_ring(el - d * 0.02 * H, u, v, 0.0185 * H * ar, 0.0185 * H * ar, 8, {ua: 0.8, la: 0.2}, sleeve),
		_ring(el, u, v, 0.0175 * H * ar, 0.0175 * H * ar, 8, {ua: 0.5, la: 0.5}, sleeve),
		_ring(el.lerp(wr, 0.3), u, v, 0.019 * H * ar, 0.021 * H * ar, 8, {la: 1.0}, sleeve),
		_ring(el.lerp(wr, 0.85), u, v, 0.0155 * H * ar, 0.017 * H * ar, 8, {la: 1.0}, cuff),
		_ring(wr + d * 0.008 * H, u, v, 0.017 * H * ar, 0.019 * H * ar, 8, {la: 0.7, hd: 0.3}, cuff),
	]
	rings[0]["cap"] = -d * 0.004 * H
	_loft(rings, true, true)


func _hand(side: float) -> void:
	var sfx := ".L" if side > 0.0 else ".R"
	var la := S.LOWER_ARM_L if side > 0.0 else S.LOWER_ARM_R
	var hd := S.HAND_L if side > 0.0 else S.HAND_R
	var wr: Vector3 = j["Hand" + sfx]
	var d: Vector3 = j["arm_dir" + sfx]
	var L: float = j["hand_len"]
	var fr := _frame(d)
	var u: Vector3 = fr[0]
	var v: Vector3 = fr[1]
	var w := {hd: 1.0}
	var skin := p.skin_color
	var rings := [
		_ring(wr - d * 0.012 * H, u, v, 0.01 * H, 0.014 * H, 6, {hd: 0.6, la: 0.4}, skin),
		_ring(wr + d * 0.35 * L, u, v, 0.0125 * H, 0.021 * H, 6, w, skin),
		_ring(wr + d * 0.62 * L, u, v, 0.011 * H, 0.02 * H, 6, w, skin),
		_ring(wr + d * L, u, v, 0.006 * H, 0.013 * H, 6, w, skin),
	]
	rings[3]["cap"] = d * 0.04 * L
	_loft(rings, true, true)

	var tdir := (d * 0.55 + v * 0.75 - u * 0.15).normalized()
	var tf := _frame(tdir)
	var base := wr + d * 0.22 * L + v * 0.014 * H
	_loft([
		_ring(base, tf[0], tf[1], 0.0075 * H, 0.0075 * H, 5, w, skin),
		_ring(base + tdir * 0.3 * L, tf[0], tf[1], 0.006 * H, 0.006 * H, 5, w, skin),
		_ring(base + tdir * 0.48 * L, tf[0], tf[1], 0.004 * H, 0.004 * H, 5, w, skin),
	], true, true)


# --- Clothing -----------------------------------------------------------------

func _tunic_skirt() -> void:
	var hj: float = j["hip_joint_y"]
	var hem_y := lerpf(hj - 0.05 * H, j["knee_y"] + 0.03 * H, p.hem)
	var col := p.main_color
	var rings := [
		_skirt_ring(j["spine_y"] - 0.012 * H, _waist_w * 1.05, _waist_d * 1.05, _belly_z, col),
		_skirt_ring(hj + 0.005 * H, _skirt_hip_w(), _hip_d * 1.08, 0.0, col),
	]
	var hem_w := _skirt_hip_w() * 1.16 + 0.014 * H
	var hem_d := _hip_d * 1.45
	if p.has_trim:
		var t := 0.025 * H / maxf(hj - hem_y, 0.001)
		rings.append(_skirt_ring(hem_y + 0.025 * H, lerpf(hem_w, _skirt_hip_w(), t),
			lerpf(hem_d, _hip_d * 1.08, t), 0.0, p.trim_color))
	rings.append(_skirt_ring(hem_y, hem_w, hem_d, 0.0, col))
	_loft(rings, false, false, true, true)


func _dress() -> void:
	var hj: float = j["hip_joint_y"]
	var knee: float = j["knee_y"]
	var hem_y: float = j["ankle_y"] + 0.02 * H
	var ys := [j["spine_y"] - 0.01 * H, hj, knee, hem_y]
	var hw0 := _skirt_hip_w()
	var ws := [_waist_w * 1.04, hw0, hw0 * 1.12, hw0 * 1.24]
	var ds := [_waist_d * 1.04, _hip_d * 1.08, _hip_d * 1.3, _hip_d * 1.46]
	var zs := [_belly_z, 0.0, 0.0, 0.0]
	var under := []
	for i in 3:
		under.append(_skirt_ring(ys[i], ws[i], ds[i], zs[i], p.under_color))
	# Woven bands just above the hem: [height above hem in H, colour of the strip below it].
	for b in [[0.075, p.trim_color], [0.05, p.trim_color.darkened(0.3)], [0.035, p.under_color]]:
		var t := 1.0 - float(b[0]) * H / (knee - hem_y)
		under.append(_skirt_ring(lerpf(knee, hem_y, t), lerpf(ws[2], ws[3], t), lerpf(ds[2], ds[3], t),
			0.0, b[1]))
	under.append(_skirt_ring(hem_y, ws[3], ds[3], 0.0, p.under_color))
	_loft(under, false, false, true, true)

	var arc := Vector2(deg_to_rad(28), deg_to_rad(152))
	var apron_hem := lerpf(knee, hem_y, 0.5)
	var t := (knee - apron_hem) / (knee - hem_y)
	var top_y: float = j["chest_y"] + 0.045 * H
	var col := p.main_color
	var apron := [
		_ring(Vector3(0, top_y, _bust_z * 0.6), Vector3.RIGHT, Vector3.BACK, _chest_w * 0.9,
			_chest_d * 0.92 + 0.004 * H, 0, {S.CHEST: 1.0}, col, arc),
		_ring(Vector3(0, j["chest_y"], _bust_z), Vector3.RIGHT, Vector3.BACK, _chest_w * 1.03,
			_chest_d * 1.03 + 0.004 * H, 0, {S.CHEST: 1.0}, col, arc),
		_ring(Vector3(0, j["spine_y"], _belly_z), Vector3.RIGHT, Vector3.BACK, _waist_w * 1.12 + 0.004 * H,
			_waist_d * 1.12 + 0.006 * H, 0, {S.SPINE: 1.0}, col, arc),
		_skirt_ring(hj, ws[1] * 1.05, ds[1] * 1.06, 0.0, col, arc),
		_skirt_ring(knee, ws[2] * 1.05, ds[2] * 1.06, 0.0, col, arc),
	]
	var hw := lerpf(ws[2], ws[3], t) * 1.05
	var hd := lerpf(ds[2], ds[3], t) * 1.06
	if p.has_trim:
		apron.append(_skirt_ring(apron_hem + 0.022 * H, hw * 0.995, hd * 0.995, 0.0, p.trim_color, arc))
	apron.append(_skirt_ring(apron_hem, hw, hd, 0.0, col, arc))
	_loft(apron, false, false, false, true)

	for side in [1.0, -1.0]:
		var c := Vector3(side * 0.05 * H, top_y - 0.004 * H, _bust_z * 0.6 + _chest_d * 0.92 + 0.008 * H)
		_loft([
			_ring(c, Vector3.RIGHT, Vector3.UP, 0.016 * H, 0.021 * H, 6, {S.CHEST: 1.0},
				HumanBodyParams.BROOCH_COLOR),
			_ring(c + Vector3(0, 0, 0.009 * H), Vector3.RIGHT, Vector3.UP, 0.01 * H, 0.013 * H, 6,
				{S.CHEST: 1.0}, HumanBodyParams.BROOCH_COLOR),
		], true, true)


func _belt_and_pouches() -> void:
	var dress := p.outfit == HumanBodyParams.Outfit.DRESS
	var y: float = j["spine_y"]
	var grow := 1.14 if dress else 1.08
	var belt := []
	for dy in [-0.012, 0.012]:
		belt.append(_ring_y(y + dy * H, _waist_w * grow + 0.004 * H, _waist_d * grow + 0.006 * H,
			_belly_z, {S.SPINE: 1.0}, p.belt_color))
	_loft(belt, false, false)
	if p.maturity < 0.5:
		return
	var front := _belly_z + _waist_d * grow + 0.006 * H
	var buckle := HumanBodyParams.BROOCH_COLOR.darkened(0.2)
	_loft([
		_ring(Vector3(0, y, front), Vector3.RIGHT, Vector3.UP, 0.014 * H, 0.012 * H, 4, {S.SPINE: 1.0}, buckle),
		_ring(Vector3(0, y, front + 0.004 * H), Vector3.RIGHT, Vector3.UP, 0.011 * H, 0.009 * H, 4,
			{S.SPINE: 1.0}, buckle),
	], false, true)
	var rx := _waist_w * grow * 1.12
	var rz := _waist_d * grow * 1.12
	for i in p.pouches:
		var side := 1.0 if i == 0 else -1.0
		var a := deg_to_rad(52.0)
		var c := Vector3(side * sin(a) * rx, y - 0.01 * H, cos(a) * rz + _belly_z)
		var n := Vector3(side * sin(a) / rx, 0.0, cos(a) / rz).normalized()
		var tang := Vector3.UP.cross(n).normalized()
		var w := {S.HIPS: 0.5, S.SPINE: 0.5}
		var col := p.pouch_color
		var rings := [
			_ring(c + n * 0.012 * H, tang, n, 0.02 * H, 0.009 * H, 6, w, col),
			_ring(c + Vector3(0, -0.035 * H, 0) + n * 0.02 * H, tang, n, 0.025 * H, 0.014 * H, 6, w, col),
			_ring(c + Vector3(0, -0.065 * H, 0) + n * 0.022 * H, tang, n, 0.02 * H, 0.012 * H, 6, w, col),
		]
		rings[2]["cap"] = Vector3(0, -0.006 * H, 0)
		_loft(rings, true, true)


## Shawl over the shoulders and back, open at the front.
func _shawl() -> void:
	var arc := Vector2(deg_to_rad(125), deg_to_rad(415))
	var sx: float = j["UpperArm.L"].x
	var col := p.shawl_color
	var rings := [
		_ring(Vector3(0, j["neck_base_y"] + 0.012 * H, -0.006 * H), Vector3.RIGHT, Vector3.BACK,
			0.058 * H, 0.05 * H, 0, {S.CHEST: 0.5, S.NECK: 0.5}, col, arc),
		_ring(Vector3(0, j["shoulder_y"] + 0.004 * H, -0.004 * H), Vector3.RIGHT, Vector3.BACK,
			sx * 0.92 + 0.02 * H, _chest_d * 0.9 + 0.012 * H, 0, {S.CHEST: 1.0}, col, arc),
		_ring(Vector3(0, j["shoulder_y"] - 0.04 * H, 0.0), Vector3.RIGHT, Vector3.BACK,
			sx + 0.04 * H, _chest_d + 0.02 * H, 0, {S.CHEST: 1.0}, col, arc),
		_ring(Vector3(0, j["chest_y"] - 0.02 * H, 0.0), Vector3.RIGHT, Vector3.BACK,
			sx + 0.055 * H, _chest_d + 0.03 * H, 0, {S.CHEST: 0.8, S.SPINE: 0.2}, col, arc),
		_ring(Vector3(0, j["spine_y"] - 0.03 * H, -0.004 * H), Vector3.RIGHT, Vector3.BACK,
			sx + 0.065 * H, _chest_d + 0.035 * H, 0, {S.CHEST: 0.5, S.SPINE: 0.5}, col.darkened(0.08), arc),
	]
	_loft(rings, false, false, false, true)


## Skirt ring whose vertices follow the hips at the top and the thighs/shins lower down,
## so the hem moves with the legs when the person walks or sits.
func _skirt_ring(y: float, rx: float, rz: float, z: float, col: Color, arc := Vector2.ZERO) -> Dictionary:
	var ring := _ring(Vector3(0, y, z), Vector3.RIGHT, Vector3.BACK, rx, rz, 10, {}, col, arc)
	var hj: float = j["hip_joint_y"]
	var knee: float = j["knee_y"]
	var ankle: float = j["ankle_y"]
	var down := clampf((hj - y) / (hj - knee), 0.0, 1.0)
	var shin := clampf((knee - y) / (knee - ankle), 0.0, 1.0)
	var wl := []
	for pt in ring["pts"]:
		var front := clampf((pt.z - z) / rz, 0.0, 1.0)
		var left := clampf(0.5 + pt.x / rx * 0.9, 0.0, 1.0)
		var leg := sqrt(down) * lerpf(0.5, 1.0, front)
		var w := {S.HIPS: 1.0 - leg}
		if leg > 0.0:
			var upper := leg * (1.0 - shin)
			var lower := leg * shin
			w[S.UPPER_LEG_L] = upper * left
			w[S.UPPER_LEG_R] = upper * (1.0 - left)
			if lower > 0.0:
				w[S.LOWER_LEG_L] = lower * left
				w[S.LOWER_LEG_R] = lower * (1.0 - left)
		wl.append(w)
	ring["wl"] = wl
	return ring


# --- Hair ---------------------------------------------------------------------

func _hair_cap(scale: float, front_raise: float, back_drop: float, peak: float, col: Color,
		ts: Array = [0.48, 0.64, 0.78, 0.9, 0.97]) -> void:
	var rings := []
	for i in ts.size():
		var r := _head_ring(ts[i], scale, col)
		var fade := 1.0 - float(i) / float(ts.size())
		var pts: PackedVector3Array = r["pts"]
		# Each point follows the head surface at its raised/dropped height, so the cap
		# never dips inside the skull at the back.
		for k in pts.size():
			var ang := TAU * (k + 0.5) / pts.size()
			var s := sin(ang)
			var t: float = ts[i] + (s * front_raise if s > 0.0 else s * back_drop) * fade
			var pr := _head_profile(t)
			var sc := scale * (1.0 + 0.12 * float(i) / ts.size()) + 0.02
			pts[k] = Vector3(cos(ang) * pr.x * hh * sc, j["chin_y"] + t * hh,
				j["head_z"] + pr.z * hh + s * pr.y * hh * sc)
		r["pts"] = pts
		rings.append(r)
	rings[rings.size() - 1]["cap"] = Vector3(0, (0.06 + peak) * hh, 0)
	_loft(rings, false, true, true, true)


func _hair_curtain(col: Color, long: bool) -> void:
	var arc := Vector2(deg_to_rad(165), deg_to_rad(375))
	var hz: float = j["head_z"]
	var rings := [
		_head_ring(0.62, 1.1, col, arc),
		_head_ring(0.25, 1.12, col, arc),
		_ring(Vector3(0, j["neck_base_y"] + 0.01 * H, hz - 0.04 * hh), Vector3.RIGHT, Vector3.BACK,
			0.33 * hh, 0.36 * hh, 0, {S.HEAD: 0.6, S.NECK: 0.4}, col, arc),
	]
	if long:
		rings.append(_ring(Vector3(0, j["shoulder_y"] - 0.07 * H, -0.02 * H), Vector3.RIGHT, Vector3.BACK,
			0.28 * hh, 0.44 * hh, 0, {S.NECK: 0.4, S.CHEST: 0.6}, col, arc))
	else:
		rings.append(_ring(Vector3(0, j["shoulder_y"] - 0.01 * H, -0.012 * H), Vector3.RIGHT, Vector3.BACK,
			0.36 * hh, 0.42 * hh, 0, {S.NECK: 0.3, S.CHEST: 0.7}, col, arc))
	_loft(rings, false, false, false, true)


func _braid(col: Color) -> void:
	var hz: float = j["head_z"]
	var back_z := -_chest_d * 0.95 - 0.012 * H
	var pts := [
		Vector3(0, j["chin_y"] + 0.35 * hh, hz - 0.4 * hh),
		Vector3(0, j["neck_base_y"], back_z * 0.9),
		Vector3(0, j["shoulder_y"] - 0.06 * H, back_z),
		Vector3(0, j["shoulder_y"] - 0.13 * H, back_z),
	]
	var radii := [0.022, 0.02, 0.017, 0.012]
	var weights := [{S.HEAD: 1.0}, {S.HEAD: 0.5, S.NECK: 0.5}, {S.CHEST: 1.0}, {S.CHEST: 1.0}]
	var rings := []
	for i in pts.size():
		var dir: Vector3 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var fr := _frame(dir)
		rings.append(_ring(pts[i], fr[0], fr[1], radii[i] * H, radii[i] * H, 6, weights[i], col))
	_loft(rings, true, true)


# --- Ring / loft helpers ------------------------------------------------------

func _head_profile(t: float) -> Vector3:
	t = clampf(t, 0.0, HEAD_PROFILE[HEAD_PROFILE.size() - 1].x)
	for i in range(1, HEAD_PROFILE.size()):
		var b := HEAD_PROFILE[i]
		if t <= b.x:
			var a := HEAD_PROFILE[i - 1]
			var f := (t - a.x) / (b.x - a.x)
			var round_k := lerpf(1.08, 1.0, p.maturity)
			return Vector3(lerpf(a.y, b.y, f) * round_k, lerpf(a.z, b.z, f), lerpf(a.w, b.w, f))
	var last := HEAD_PROFILE[HEAD_PROFILE.size() - 1]
	return Vector3(last.y, last.z, last.w)


func _head_ring(t: float, scale: float, col: Color, arc := Vector2.ZERO) -> Dictionary:
	var pr := _head_profile(t)
	var c := Vector3(0, j["chin_y"] + t * hh, j["head_z"] + pr.z * hh)
	var n := 0 if arc != Vector2.ZERO else HEAD_SEGMENTS
	return _ring(c, Vector3.RIGHT, Vector3.BACK, pr.x * hh * scale, pr.y * hh * scale, n,
		{S.HEAD: 1.0}, col, arc)


func _ring_y(y: float, rx: float, rz: float, z: float, w: Dictionary, col: Color, n := 8) -> Dictionary:
	return _ring(Vector3(0, y, z), Vector3.RIGHT, Vector3.BACK, rx, rz, n, w, col)


## Ellipse ring around c in the (u, v) plane. With an arc (start, end angle) the ring is
## open and gets ARC_POINTS points; otherwise n * DETAIL points.
func _ring(c: Vector3, u: Vector3, v: Vector3, ru: float, rv: float, n: int, w: Dictionary,
		col: Color, arc := Vector2.ZERO) -> Dictionary:
	var pts := PackedVector3Array()
	if arc != Vector2.ZERO:
		for k in ARC_POINTS:
			var a := lerpf(arc.x, arc.y, k / float(ARC_POINTS - 1))
			pts.append(c + u * cos(a) * ru + v * sin(a) * rv)
	else:
		n = int(round(n * DETAIL))
		for k in n:
			var a := TAU * (k + 0.5) / n
			pts.append(c + u * cos(a) * ru + v * sin(a) * rv)
	return {"pts": pts, "c": c, "w": w, "col": col}


static func _frame(dir: Vector3) -> Array:
	var ref := Vector3.BACK if absf(dir.z) < 0.9 else Vector3.UP
	var u := ref.cross(dir).normalized()
	return [u, dir.cross(u).normalized()]


static func _ring_w(r: Dictionary, k: int) -> Dictionary:
	return r["wl"][k] if r.has("wl") else r["w"]


func _loft(rings: Array, cap_start: bool, cap_end: bool, closed := true, double_sided := false) -> void:
	var cnt: int = rings[0]["pts"].size()
	var segs := cnt if closed else cnt - 1
	var normals := []
	for r in rings:
		var arr := PackedVector3Array()
		arr.resize(cnt)
		normals.append(arr)
	for i in rings.size() - 1:
		var ap: PackedVector3Array = rings[i]["pts"]
		var bp: PackedVector3Array = rings[i + 1]["pts"]
		var mid: Vector3 = (rings[i]["c"] + rings[i + 1]["c"]) * 0.5
		var na: PackedVector3Array = normals[i]
		var nb: PackedVector3Array = normals[i + 1]
		for k in segs:
			var k2 := (k + 1) % cnt
			var n := (bp[k2] - ap[k]).cross(bp[k] - ap[k2])
			if n.dot((ap[k] + ap[k2] + bp[k] + bp[k2]) * 0.25 - mid) < 0.0:
				n = -n
			na[k] += n
			na[k2] += n
			nb[k] += n
			nb[k2] += n
		normals[i] = na
		normals[i + 1] = nb
	for i in rings.size() - 1:
		var A: Dictionary = rings[i]
		var B: Dictionary = rings[i + 1]
		var ap: PackedVector3Array = A["pts"]
		var bp: PackedVector3Array = B["pts"]
		var na: PackedVector3Array = normals[i]
		var nb: PackedVector3Array = normals[i + 1]
		var mid: Vector3 = (A["c"] + B["c"]) * 0.5
		for k in segs:
			var k2 := (k + 1) % cnt
			var out := (ap[k] + ap[k2] + bp[k] + bp[k2]) * 0.25 - mid
			var wa := _ring_w(A, k)
			var wa2 := _ring_w(A, k2)
			var wb := _ring_w(B, k)
			var wb2 := _ring_w(B, k2)
			var n0 := na[k].normalized()
			var n1 := na[k2].normalized()
			var n2 := nb[k2].normalized()
			var n3 := nb[k].normalized()
			for s in ([1.0, -1.0] if double_sided else [1.0]):
				_tri_smooth(ap[k], ap[k2], bp[k2], n0 * s, n1 * s, n2 * s, wa, wa2, wb2, A["col"], out * s)
				_tri_smooth(ap[k], bp[k2], bp[k], n0 * s, n2 * s, n3 * s, wa, wb2, wb, A["col"], out * s)
	if cap_start:
		_cap(rings[0], rings[1], rings[0].get("cap_col", rings[0]["col"]), closed)
	if cap_end:
		var last: Dictionary = rings[rings.size() - 1]
		_cap(last, rings[rings.size() - 2], last.get("cap_col", rings[rings.size() - 2]["col"]), closed)


func _cap(r: Dictionary, neighbour: Dictionary, col: Color, closed: bool) -> void:
	var pts: PackedVector3Array = r["pts"]
	var center: Vector3 = r["c"] + r.get("cap", Vector3.ZERO)
	var out: Vector3 = r["c"] - neighbour["c"]
	var wc := _ring_w(r, 0)
	var cnt := pts.size()
	for k in (cnt if closed else cnt - 1):
		var k2 := (k + 1) % cnt
		_tri(center, pts[k], pts[k2], wc, _ring_w(r, k), _ring_w(r, k2), col, out)


## Godot treats clockwise triangles as front faces; orient each triangle so its front
## faces `out`, with a flat face normal.
func _tri(a: Vector3, b: Vector3, c: Vector3, wa: Dictionary, wb: Dictionary, wc: Dictionary,
		col: Color, out: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-14:
		return
	if n.dot(out) > 0.0:
		var nn := n.normalized()
		_vert(a, nn, col, wa)
		_vert(c, nn, col, wc)
		_vert(b, nn, col, wb)
	else:
		var nn := -n.normalized()
		_vert(a, nn, col, wa)
		_vert(b, nn, col, wb)
		_vert(c, nn, col, wc)


func _tri_smooth(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3,
		wa: Dictionary, wb: Dictionary, wc: Dictionary, col: Color, out: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-14:
		return
	if n.dot(out) > 0.0:
		_vert(a, na, col, wa)
		_vert(c, nc, col, wc)
		_vert(b, nb, col, wb)
	else:
		_vert(a, na, col, wa)
		_vert(b, nb, col, wb)
		_vert(c, nc, col, wc)


func _vert(pos: Vector3, n: Vector3, col: Color, w: Dictionary) -> void:
	_pos.append(pos)
	_nrm.append(n)
	_col.append(col)
	var keys := w.keys()
	if keys.size() > 4:
		keys.sort_custom(func(x, y): return w[x] > w[y])
		keys.resize(4)
	var total := 0.0
	for k in keys:
		total += w[k]
	for i in 4:
		if i < keys.size():
			_bones.append(keys[i])
			_wts.append(w[keys[i]] / total)
		else:
			_bones.append(0)
			_wts.append(0.0)


func _commit() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _pos
	arrays[Mesh.ARRAY_NORMAL] = _nrm
	arrays[Mesh.ARRAY_COLOR] = _col
	arrays[Mesh.ARRAY_BONES] = _bones
	arrays[Mesh.ARRAY_WEIGHTS] = _wts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
