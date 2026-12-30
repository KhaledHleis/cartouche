# SPDX-License-Identifier: GPL-3.0-or-later
extends GdUnitTestSuite
## The player's folders: kept as one text and read back the same, whatever is wrong in it left out; a game in several
## at once; a folder's games in the order they were put in, those gone from the library kept for when they are back.


func test_what_is_written_is_read_back_the_same() -> void:
	var folders := GameFolders.new()
	var night := folders.add("  Night \"racing\"  ")
	night.toggle("ps2/a.iso")
	night.toggle("android/x")
	folders.add("日本")
	var read := GameFolders.of(folders.written())
	assert_int(read.folders.size()).is_equal(2)
	assert_str(read.folders[0].name).is_equal("Night \"racing\"")
	assert_array(read.folders[0].games).contains_exactly(["ps2/a.iso", "android/x"])
	assert_str(read.folders[1].name).is_equal("日本")
	assert_str(read.written()).is_equal(folders.written())


func test_a_game_is_in_several_folders_and_leaves_one_alone() -> void:
	var folders := GameFolders.new()
	var one := folders.add("One")
	var two := folders.add("Two")
	assert_bool(one.toggle("gba/g")).is_true()
	assert_bool(two.toggle("gba/g")).is_true()
	assert_bool(one.toggle("gba/g")).is_false()
	assert_bool(one.holds("gba/g")).is_false()
	assert_bool(two.holds("gba/g")).is_true()


func test_what_cannot_be_read_is_left_out() -> void:
	for text: String in ["", "{", "[]", "{\"folders\": 3}", "{\"folders\": [1, {}, {\"id\": 0, \"games\": []}]}"]:
		assert_array(GameFolders.of(text).folders).override_failure_message(text).is_empty()
	var read := GameFolders.of("{\"folders\": [{\"id\": 2, \"name\": \"A\", \"games\": [\"a\", 4, \"a\"]}, {\"id\": 2, \"games\": []}]}")
	assert_int(read.folders.size()).is_equal(1)
	assert_array(read.folders[0].games).contains_exactly(["a"])


func test_a_new_folder_never_takes_the_id_of_another() -> void:
	var folders := GameFolders.new()
	folders.add("One")
	var two := folders.add("Two")
	folders.remove(folders.folders[0])
	assert_int(folders.add("Three").id).is_not_equal(two.id)


func test_the_games_shown_are_in_the_folder_s_order_and_those_gone_stay_in_it() -> void:
	var library := _library()
	var folder := GameFolder.new()
	for id: String in ["ps2/1", "gone/7", "android/0", "ps2/0"]:
		folder.toggle(id)
	assert_array(folder.shown(library).map(func(game: AndroidServices.Game) -> String: return game.id)) \
		.contains_exactly(["ps2/1", "android/0", "ps2/0"])
	assert_bool(folder.holds("gone/7")).is_true()


func test_only_a_folder_of_apps_alone_stands_on_the_android_shelf() -> void:
	var folders := GameFolders.new()
	var apps := folders.add("Apps")
	apps.toggle("android/0")
	var mixed := folders.add("Mixed")
	mixed.toggle("android/0")
	mixed.toggle("ps2/0")
	folders.add("Empty")
	folders.add("Gone").toggle("android/9")
	assert_array(folders.of_apps(_library())).contains_exactly([apps])
	var tile := FolderTile.of(apps)
	assert_bool(FolderTile.is_one(tile)).is_true()
	assert_int(FolderTile.folder_of(tile)).is_equal(apps.id)


func _library() -> AndroidServices.Library:
	var games: Array[Dictionary] = []
	for id: String in ["ps2/0", "ps2/1", "android/0"]:
		games.append({"id": id, "platform_id": id.get_slice("/", 0), "title": id, "regions": [], "medium": "ps2_dvd", "last_disc": 0})
	return AndroidServices.LibraryAnswer.new({"ok": true, "library": {"setups": {}, "games": games, "selected_shelf": 0,
		"console_variants": {}, "shelves": [{"platform_id": "ps2", "game_indexes": [0, 1], "selected": 0},
			{"platform_id": "android", "game_indexes": [2], "selected": 0}]}}).library
