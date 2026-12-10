class_name BuildingValidation
extends RefCounted
## Parameter checks shared by the building generators. Invalid values are never rejected outright:
## numbers that are not finite fall back to the default, numbers out of range are clamped, unknown
## enum values fall back to the default. Every correction is appended to `warnings` as text so
## tests and tools can show what was changed.


static func number(p: Dictionary, defaults: Dictionary, key: String, lo: float, hi: float, warnings: Array) -> float:
	var v = p.get(key, defaults.get(key, lo))
	var f: float
	if v is float or v is int:
		f = float(v)
	else:
		warnings.append("%s: not a number (%s), using default" % [key, str(v)])
		f = float(defaults.get(key, lo))
	if is_nan(f) or is_inf(f):
		warnings.append("%s: not finite, using default" % key)
		f = float(defaults.get(key, lo))
	if hi < lo:
		hi = lo
	if f < lo or f > hi:
		var c := clampf(f, lo, hi)
		warnings.append("%s: %.3f clamped to %.3f" % [key, f, c])
		f = c
	p[key] = f
	return f


static func integer(p: Dictionary, defaults: Dictionary, key: String, lo: int, hi: int, warnings: Array) -> int:
	var f := number(p, defaults, key, lo, hi, warnings)
	var i := roundi(f)
	p[key] = i
	return i


static func choice(p: Dictionary, defaults: Dictionary, key: String, allowed: Array, warnings: Array) -> String:
	var v = p.get(key, defaults.get(key))
	if not (v is String or v is StringName) or not allowed.has(String(v)):
		warnings.append("%s: '%s' is not one of %s, using '%s'" % [key, str(v), str(allowed), defaults[key]])
		v = defaults[key]
	p[key] = String(v)
	return String(v)


static func flag(p: Dictionary, defaults: Dictionary, key: String, warnings: Array) -> bool:
	var v = p.get(key, defaults.get(key, false))
	if not v is bool:
		warnings.append("%s: not a bool, using default" % key)
		v = bool(defaults.get(key, false))
	p[key] = v
	return v


static func color(p: Dictionary, defaults: Dictionary, key: String, warnings: Array) -> Color:
	var v = p.get(key, defaults.get(key))
	if not v is Color:
		warnings.append("%s: not a Color, using default" % key)
		v = defaults[key]
	p[key] = v
	return v
