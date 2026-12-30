# SPDX-License-Identifier: GPL-3.0-or-later
extends GdUnitTestSuite
## The player's folders from end to end: made and filled from the consoles screen with games of two consoles, opened on
## the games row, a game put in and taken out from its shelf, the folder renamed and deleted, its games staying in their
## consoles; and the sliders of a console's shelf, kept for it alone.

const Fixtures := preload("res://test/screens/fixtures.gd")

var _device: Fixtures.NewDevice
var _carousel: Carousel


func before_test() -> void:
	_device = Fixtures.past_first_launch(self, {"ps2": 3, "gc": 2})
	_carousel = Fixtures.fresh_carousel(self, _device)
	await Fixtures.wait(self, func() -> bool: return Fixtures.alive(_carousel))


func test_a_folder_made_from_the_consoles_holds_games_of_two_and_shows_them_on_the_row() -> void:
	await _make_folder()
	assert_array(_kept().folders[0].games).contains_exactly(["ps2/0", "gc/0"])
	await _open_first_folder()
	assert_array(_row_ids()).contains_exactly(["ps2/0", "gc/0"])
	assert_str((_carousel.get_node("%FolderName") as Label).text).is_equal(_kept().folders[0].name)
	await Fixtures.joypad(self, JOY_BUTTON_B)
	assert_bool(await Fixtures.on(self, _carousel, "Folders")).is_true()
	await Fixtures.joypad(self, JOY_BUTTON_B)
	await Fixtures.wait(self, func() -> bool:
		return _carousel.screen() == Carousel.Screen.CONSOLES and Fixtures.alive(_carousel))


func test_a_game_put_in_a_folder_from_its_shelf_is_taken_out_the_same_way() -> void:
	await _make_folder()
	await Fixtures.joypad(self, JOY_BUTTON_B)
	await Fixtures.wait(self, func() -> bool: return Fixtures.alive(_carousel))
	await Fixtures.press_to(self, _carousel, JOY_BUTTON_A, Carousel.Screen.GAMES)
	await Fixtures.settled(self, _carousel)
	await Fixtures.action(self, &"open_folders")
	assert_bool(await Fixtures.on(self, _carousel, "Folders")).is_true()
	await Fixtures.joypad(self, JOY_BUTTON_A)
	assert_array(_kept().folders[0].games).contains_exactly(["gc/0"])
	await Fixtures.joypad(self, JOY_BUTTON_A)
	assert_array(_kept().folders[0].games).contains_exactly(["gc/0", "ps2/0"])
	await Fixtures.joypad(self, JOY_BUTTON_B)
	await Fixtures.wait(self, func() -> bool: return _carousel.screen() == Carousel.Screen.GAMES and Fixtures.alive(_carousel))
	assert_int(_row_ids().size()).is_equal(3)


func test_a_folder_is_deleted_by_r3_pressed_twice_and_its_games_stay() -> void:
	await _make_folder()
	await Fixtures.action(self, &"open_properties")
	assert_bool(await Fixtures.on(self, _carousel, "FolderGames")).is_true()
	await Fixtures.action(self, &"box_close_up")
	assert_int(_kept().folders.size()).is_equal(1)
	await Fixtures.action(self, &"box_close_up")
	assert_bool(await Fixtures.on(self, _carousel, "Folders")).is_true()
	assert_array(_kept().folders).is_empty()
	assert_int(_carousel._shelves.size()).is_equal(2)
	assert_int(_carousel._shelves[0].games.size() + _carousel._shelves[1].games.size()).is_equal(5)


func test_the_sliders_change_the_shelf_shown_alone_and_are_kept_as_they_close() -> void:
	await Fixtures.press_to(self, _carousel, JOY_BUTTON_A, Carousel.Screen.GAMES)
	await Fixtures.settled(self, _carousel)
	await Fixtures.action(self, &"open_look")
	assert_int(_carousel.screen()).is_equal(Carousel.Screen.LOOK)
	await Fixtures.action(self, &"ui_right")
	await Fixtures.action(self, &"screen_back")
	await Fixtures.on_screen(self, _carousel, Carousel.Screen.GAMES)
	await Fixtures.wait(self, func() -> bool: return _device.texts.has(ShelfLooks.TEXT))
	var looks := ShelfLooks.of(_device.texts[ShelfLooks.TEXT])
	var shown := _carousel._shelves[_carousel._shelf].platform_id
	assert_float(looks.shelf(shown).size).is_greater(1.0)
	assert_bool(looks.shelf("gc" if shown == "ps2" else "ps2").is_plain()).is_true()


## A folder of the first game of each console, back on the page of the folders with the cursor on it.
func _make_folder() -> void:
	await Fixtures.action(self, &"open_folders")
	assert_bool(await Fixtures.on(self, _carousel, "Folders")).is_true()
	await Fixtures.action(self, &"ui_right")
	await Fixtures.joypad(self, JOY_BUTTON_A)
	await Fixtures.action(self, &"form_submit")
	assert_bool(await Fixtures.on(self, _carousel, "FolderGames")).is_true()
	for tile: TileGrid.Tile in _tiles():
		if tile.id in ["ps2/0", "gc/0"]:
			while _grid().current().id != tile.id:
				await Fixtures.action(self, &"ui_right")
			await Fixtures.joypad(self, JOY_BUTTON_A)
	await Fixtures.joypad(self, JOY_BUTTON_B)
	assert_bool(await Fixtures.on(self, _carousel, "Folders")).is_true()


func _open_first_folder() -> void:
	await Fixtures.joypad(self, JOY_BUTTON_A)
	await Fixtures.wait(self, func() -> bool:
		return _carousel.screen() == Carousel.Screen.GAMES and Fixtures.alive(_carousel))


func _grid() -> TileGrid:
	return _carousel.get_node("%Screens/FolderGames").get_node("%Grid") as TileGrid


func _tiles() -> Array[TileGrid.Tile]:
	return _grid()._tiles


func _kept() -> GameFolders:
	var text: String = _device.texts.get(GameFolders.TEXT, "")
	return GameFolders.of(text)


func _row_ids() -> Array:
	return _carousel._row._games.map(func(game: AndroidServices.Game) -> String: return game.id)


func test_every_hint_of_the_games_fits_on_a_narrow_screen_in_every_language() -> void:
	var was := TranslationServer.get_locale()
	var window := get_tree().root
	var size := window.content_scale_size
	window.content_scale_size = Vector2i(1280, 960)
	await Fixtures.press_to(self, _carousel, JOY_BUTTON_A, Carousel.Screen.GAMES)
	await Fixtures.settled(self, _carousel)
	for code: String in Locale.NAMES:
		TranslationServer.set_locale(code)
		await await_idle_frame()
		_carousel._show_title()
		var row := _carousel._games_hints
		assert_float(row.get_combined_minimum_size().x).override_failure_message(code) \
			.is_less_equal(row.get_viewport().get_visible_rect().size.x - StudioTokens.HINTS.position.x)
		assert_bool((row.get_node(^"GameFoldersHint") as Control).visible).is_true()
	TranslationServer.set_locale(was)
	window.content_scale_size = size
