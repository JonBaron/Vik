extends "res://tests/test_suite.gd"
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_loading_overlay.gd

const LoadingOverlay := preload("res://start_screen/loading_overlay.gd")
const OVERLAY_SCENE := preload("res://start_screen/loading_overlay.tscn")


func _run_tests() -> void:
	check(not FileAccess.file_exists("res://start_screen/vik_start.jpg"), "Old fixed start image is gone")

	LoadingOverlay.next_background = null
	var plain := _overlay_rect()
	check(plain.texture != null, "Without a still the overlay has a background")
	var pixel := plain.texture.get_image().get_pixel(0, 0)
	check(Vector3(pixel.r - LoadingOverlay.SKY_COLOR.r, pixel.g - LoadingOverlay.SKY_COLOR.g, pixel.b - LoadingOverlay.SKY_COLOR.b).length() < 0.01, "Without a still the overlay is sky blue")
	plain.get_parent().free()

	var still_image := Image.create(4, 4, false, Image.FORMAT_RGB8)
	still_image.fill(Color(0.2, 0.5, 0.1))
	var still := ImageTexture.create_from_image(still_image)
	LoadingOverlay.next_background = still
	var with_still := _overlay_rect()
	check(with_still.texture == still, "Landscape still from the start screen is the loading background")
	check(LoadingOverlay.next_background == null, "The still is used once")
	with_still.get_parent().free()


func _overlay_rect() -> TextureRect:
	var layer := OVERLAY_SCENE.instantiate()
	add_child(layer)
	return layer.get_node("LoadingOverlay") as TextureRect
