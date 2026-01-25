extends Node3D
class_name ShipMotion
## Adds gentle bobbing/swaying motion to ships on water
## Smaller ships bob more, larger ships move more slowly/heavily

# Ship size (affects motion)
var rib_count: int = 5

# Motion parameters
var time: float = 0.0
var base_position: Vector3
var base_rotation: Vector3

# Calculated motion settings
var bob_amplitude: float = 0.1
var bob_speed: float = 1.0
var roll_amplitude: float = 0.02
var roll_speed: float = 0.8
var pitch_amplitude: float = 0.01
var pitch_speed: float = 0.6

# Random offset for variety
var phase_offset: float = 0.0


func _ready() -> void:
	# Store initial transform - sink ship a bit lower into water
	base_position = position
	base_position.y -= 0.15  # Sink slightly into the water
	position.y = base_position.y
	base_rotation = rotation
	
	# Random phase so ships don't all sync
	phase_offset = randf() * TAU
	
	# Calculate motion based on ship size
	_calculate_motion_parameters()


func _calculate_motion_parameters() -> void:
	# Smaller ships bob more and faster
	# Larger ships move more slowly and with less amplitude
	
	# Size factor: 0 = smallest (2 ribs), 1 = largest (30 ribs)
	var size_factor = clamp(float(rib_count - 2) / 28.0, 0.0, 1.0)
	
	# Bobbing (vertical motion)
	# Small ship: amplitude 0.15, speed 1.5
	# Large ship: amplitude 0.05, speed 0.6
	bob_amplitude = lerp(0.15, 0.05, size_factor)
	bob_speed = lerp(1.5, 0.6, size_factor)
	
	# Rolling (side to side rotation)
	# Small ship: more roll
	# Large ship: less roll, more stable
	roll_amplitude = lerp(0.04, 0.015, size_factor)
	roll_speed = lerp(1.2, 0.5, size_factor)
	
	# Pitching (front to back rotation)
	pitch_amplitude = lerp(0.025, 0.008, size_factor)
	pitch_speed = lerp(0.9, 0.4, size_factor)


func _process(delta: float) -> void:
	time += delta
	
	# Calculate bobbing motion (vertical)
	var bob_offset = sin(time * bob_speed + phase_offset) * bob_amplitude
	
	# Add secondary wave for more natural motion
	bob_offset += sin(time * bob_speed * 1.7 + phase_offset * 0.5) * bob_amplitude * 0.3
	
	# Calculate rolling motion (Z rotation - side to side)
	var roll = sin(time * roll_speed + phase_offset * 1.3) * roll_amplitude
	roll += sin(time * roll_speed * 1.5 + phase_offset) * roll_amplitude * 0.4
	
	# Calculate pitching motion (X rotation - front to back)
	var pitch = sin(time * pitch_speed + phase_offset * 0.7) * pitch_amplitude
	pitch += sin(time * pitch_speed * 1.8 + phase_offset * 1.5) * pitch_amplitude * 0.3
	
	# Apply motion
	position.y = base_position.y + bob_offset
	rotation.z = base_rotation.z + roll
	rotation.x = base_rotation.x + pitch


## Set ship size for motion calculation
func set_ship_size(ribs: int) -> void:
	rib_count = ribs
	_calculate_motion_parameters()
