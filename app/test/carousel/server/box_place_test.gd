# SPDX-License-Identifier: GPL-3.0-or-later
extends GdUnitTestSuite


func test_a_place_showing_another_console_s_box_draws_all_of_it() -> void:
	var camera: Camera3D = auto_free(Camera3D.new())
	camera.fov = 32.0
	camera.position = Vector3(0.0, 0.1, 3.7)
	add_child(camera)
	var place: BoxPlace = auto_free(BoxPlace.new())
	place.camera = camera
	add_child(place)
	# A tall case first, then a wide card box: the view drawn for the first must not cut the second.
	place.use(BoxLook.of("ps2"))
	place.draw_at(Transform3D.IDENTITY, 0.0, 0)
	place.use(BoxLook.of("n64"))
	place.draw_at(Transform3D(Basis.IDENTITY, Vector3(0.01, 0.0, 0.0)), 0.0, 0)
	var view := place._view
	var box := Plinth.bounds(place.box(), view.holder())
	var at := view.holder().global_transform
	for i in 8:
		assert_bool(view.get_global_rect().has_point(camera.unproject_position(at * box.get_endpoint(i)))).is_true()



func test_a_switch_case_holds_its_game_card_and_closes_over_it() -> void:
	assert_bool(BoxLook.has("switch")).is_true()
	var place: BoxPlace = auto_free(BoxPlace.new())
	add_child(place)
	place.use(BoxLook.of("switch"))
	var scene: PackedScene = load("res://carousel/media/switch_card/switch_card.tscn")
	var card: Node3D = scene.instantiate()
	var size := Plinth.bounds(card, card).size
	var body := place.body()
	var walls := body.transform * body.get_aabb()
	# Laid on the tray, right of its middle, as the shelf lays it.
	var at := Vector3(0.08, 0.0, walls.end.z + size.z / 2.0)
	place.open(1.0)
	place.hold(card, Transform3D(Basis.IDENTITY, at))
	assert_float(place._seats[0].position.x).is_equal_approx(at.x, 0.001)
	place.open(0.0)
	var held := Plinth.bounds(card, place.box())
	var lid: MeshInstance3D = place.box().find_child("Lid", true, false)
	var cover := lid.transform * lid.get_aabb()
	assert_float(held.end.z).is_less(cover.end.z)
	assert_bool(held.position.x > walls.position.x and held.end.x < walls.end.x).is_true()
	assert_bool(held.position.y > walls.position.y and held.end.y < walls.end.y).is_true()
