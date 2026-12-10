class_name ShipwreckAnimation
extends RefCounted
## Presentation only. The domain ship is already removed from the fleet.
## Ship hull forward is +X, so local Z rotation raises the bow.
const TILT_SECONDS := 2.5
const HOLD_SECONDS := 3.0
const SINK_SECONDS := 3.0
const MAX_VISIBLE_CREW := 24

static func play(ship: Node3D) -> void:
	if not is_instance_valid(ship) or not ship.is_inside_tree():
		return
	var parent := ship.get_parent() as Node3D
	if parent == null:
		ship.queue_free()
		return
	var wreck := Node3D.new()
	wreck.name = "Wreck"
	parent.add_child(wreck)
	wreck.add_to_group("world_wrecks")
	wreck.global_position = ship.global_position
	ship.reparent(wreck, true)
	ship.remove_from_group("world_ships")
	ship.remove_meta("ship_unit_id")
	ship.set_process(false)
	for child in ship.find_children("*", "CollisionObject3D", true, false):
		var collider := child as CollisionObject3D
		collider.collision_layer = 0
		collider.collision_mask = 0
		collider.input_ray_pickable = false
	for child in ship.find_children("*", "AudioStreamPlayer3D", true, false):
		(child as AudioStreamPlayer3D).stop()
	var extent := ShipMotion.hull_extent(ship)
	var heading := ship.rotation.y
	var rng := RandomNumberGenerator.new()
	rng.seed = int(ship.get_meta("wood_seed", 0))
	var crew := ship.get_node_or_null("Crew")
	var figures: Array[Node3D] = []
	if crew:
		var animator := crew.get_node_or_null("CrewAnimator") as CrewAnimator
		if animator:
			animator.set_process(false)
			animator.refresh()
		for child in crew.get_children():
			if child is Node3D and child.visible and child.has_meta("height"):
				figures.append(child)
	var visible_count := mini(figures.size(), MAX_VISIBLE_CREW)
	for i in visible_count:
		var person := figures[i]
		person.reparent(wreck, true)
		var angle := TAU * float(i) / maxi(1, visible_count) + rng.randf_range(-0.2, 0.2)
		var radius := maxf(extent.y, extent.x * 0.35) + rng.randf_range(0.5, 2.0)
		var h: float = person.get_meta("height", 1.7)
		person.position = Vector3(cos(angle) * radius, -h * 0.72, sin(angle) * radius)
		person.rotation = Vector3(0, angle, 0)
		HumanPoses.apply(person, "stand")
		var bob := wreck.create_tween().set_loops()
		bob.tween_property(person, "position:y", -h * 0.65, 0.7)
		bob.tween_property(person, "position:y", -h * 0.78, 0.7)
	if crew:
		crew.hide()
	var tween := wreck.create_tween()
	tween.set_trans(Tween.TRANS_SINE)
	tween.tween_property(ship, "rotation", Vector3(0, heading, deg_to_rad(87.0)), TILT_SECONDS)
	tween.parallel().tween_property(ship, "position:y", -extent.x * 0.22, TILT_SECONDS)
	tween.tween_interval(HOLD_SECONDS)
	tween.tween_property(ship, "position:y", -extent.x * 1.2 - 5.0, SINK_SECONDS)
	tween.tween_callback(wreck.queue_free)
