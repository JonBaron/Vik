class_name VillageSigns
extends RefCounted
## Workplace and longhouse labels. The village dict is passed in; this holds no scene of its own.


const SIGN_SHOW_DISTANCE: float = 70.0
const SIGN_IDLE_COLOR := Color(0.75, 0.75, 0.72, 0.75)


func _make_sign(sign_name: String) -> Label3D:
	var label := Label3D.new()
	label.name = sign_name
	label.font_size = 128
	label.outline_size = 56
	label.pixel_size = 0.01
	label.outline_modulate = Color(0.08, 0.06, 0.04)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.no_depth_test = true
	label.render_priority = 100
	label.outline_render_priority = 99
	return label


func _refresh_signs(v: Dictionary, player: Player) -> void:
	var active: Dictionary = player.active_langhus_slots if player else {}
	var resources: Dictionary = player.resources if player else {}
	var longhouse_work := {}
	for row in SettlementWorkView.rows(active, resources):
		if row.id == SettlementWorkView.LONGHOUSE_WORKPLACE:
			longhouse_work = row
		var sign: Label3D = v.signs.get(row.id)
		if not is_instance_valid(sign):
			continue
		sign.text = SettlementWorkView.sign_text(row)
		sign.modulate = Color.WHITE if row.workers > 0 else SIGN_IDLE_COLOR
	if is_instance_valid(v.get("house_sign")):
		var chieftain: String = player.display_name if player else "?"
		var text := SettlementWorkView.house_text(chieftain, player.langhus_population if player else 0, active)
		if SettlementWorkView.sailmaker_established(player) and not longhouse_work.is_empty():
			text += "\n" + SettlementWorkView.sign_text(longhouse_work)
		v.house_sign.text = text


## Show a farm's signs only while the camera is zoomed in on it.
func update_signs(villages: Dictionary, camera: Camera3D) -> void:
	for v in villages.values():
		var root: Node3D = v.get("sign_root")
		if is_instance_valid(root):
			root.visible = camera != null and camera.global_position.distance_to(v.center) < SIGN_SHOW_DISTANCE
