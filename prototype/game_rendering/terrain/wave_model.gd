class_name WaveModel
extends RefCounted
## CPU copy of the ocean wave displacement in water.gdshader, for buoyancy and ground/water height queries.
## Pure math over its parameters; no scene node needed. Parameters are pushed to the shader with apply_to().

const WATER_LEVEL: float = 0.0
## Rest height of the ocean surface mesh relative to WATER_LEVEL.
const SURFACE_OFFSET: float = -0.3
## Peak of the weighted three-octave wave sum; normalises it so `height` is the max displacement.
const WAVE_SUM_RANGE: float = 2.8

var speed: float = 0.3
var height: float = 1.5
var frequency: float = 0.026
var wind_direction: float = 0.2


## Flat water at rest height (no ocean generated yet).
func set_calm() -> void:
	height = 0.0


func reset_defaults() -> void:
	var defaults := WaveModel.new()
	speed = defaults.speed
	height = defaults.height
	frequency = defaults.frequency
	wind_direction = defaults.wind_direction


func apply_to(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("wave_speed", speed)
	mat.set_shader_parameter("wave_height", height)
	mat.set_shader_parameter("wave_frequency", frequency)
	mat.set_shader_parameter("wind_direction", wind_direction)


func height_at(world_x: float, world_z: float, time_sec: float = _now()) -> float:
	var base := WATER_LEVEL + SURFACE_OFFSET
	if height == 0.0:
		return base
	var time := time_sec * speed
	var p := Vector2(world_x, world_z)
	var h_large := _wave_sum(p * (frequency * 2.5), time, wind_direction)
	var h_medium := _wave_sum(p * (frequency * 6.0), time * 1.1, wind_direction + 0.3)
	var h_small := _wave_sum(p * (frequency * 18.0), time * 1.2, wind_direction - 0.2)
	var total_raw := 1.0 * h_large + 0.5 * h_medium + 0.2 * h_small
	return base + total_raw * (height / WAVE_SUM_RANGE)


## Wave slope (d/dx, d/dz) for ship pitch/roll.
func gradient_at(world_x: float, world_z: float, time_sec: float = _now()) -> Vector2:
	if height == 0.0:
		return Vector2.ZERO
	var time := time_sec * speed
	var p := Vector2(world_x, world_z)
	var scale_large := frequency * 2.5
	var scale_medium := frequency * 6.0
	var scale_small := frequency * 18.0
	var g_large := _wave_sum_derivatives(p * scale_large, time, wind_direction) * (1.0 * scale_large)
	var g_medium := _wave_sum_derivatives(p * scale_medium, time * 1.1, wind_direction + 0.3) * (0.5 * scale_medium)
	var g_small := _wave_sum_derivatives(p * scale_small, time * 1.2, wind_direction - 0.2) * (0.2 * scale_small)
	return (g_large + g_medium + g_small) * (height / WAVE_SUM_RANGE)


## Must match the shader clock (TIME) so ships ride the rendered waves.
static func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


## Must match water.gdshader: spectrum-inspired sum of 10 sinusoids.
static func _wave_sum(uv: Vector2, time: float, wind_angle: float) -> float:
	var h := 0.0
	for i in range(10):
		var fi := float(i)
		var angle := wind_angle + (fi - 4.5) * 0.12
		var freq := 0.8 + fi * 0.25
		var amp := 1.0 / (1.0 + fi * 0.4)
		var phase := fi * 0.7 + fi * fi * 0.1
		var k := Vector2(cos(angle), sin(angle)) * freq
		var omega := sqrt(freq) * 1.4
		h += amp * sin(uv.dot(k) - omega * time + phase)
	return h


static func _wave_sum_derivatives(uv: Vector2, time: float, wind_angle: float) -> Vector2:
	var grad := Vector2.ZERO
	for i in range(10):
		var fi := float(i)
		var angle := wind_angle + (fi - 4.5) * 0.12
		var freq := 0.8 + fi * 0.25
		var amp := 1.0 / (1.0 + fi * 0.4)
		var phase := fi * 0.7 + fi * fi * 0.1
		var k := Vector2(cos(angle), sin(angle)) * freq
		var omega := sqrt(freq) * 1.4
		grad += k * (amp * cos(uv.dot(k) - omega * time + phase))
	return grad
