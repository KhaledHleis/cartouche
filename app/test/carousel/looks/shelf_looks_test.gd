# SPDX-License-Identifier: GPL-3.0-or-later
extends GdUnitTestSuite
## The looks of the shelves and the finish of the apps' tiles: kept as one text and read back the same, held within
## what the sliders allow, each console's its own.


func test_what_is_written_is_read_back_the_same_each_console_its_own() -> void:
	var looks := ShelfLooks.new()
	looks.shelf("ps2").size = 1.3
	looks.shelf("gba").spacing = 0.8
	looks.finish.use_preset("Gold")
	looks.finish.values[&"icon_size"] = 70.0
	var read := ShelfLooks.of(looks.written())
	assert_float(read.shelf("ps2").size).is_equal_approx(1.3, 1e-5)
	assert_float(read.shelf("ps2").spacing).is_equal(1.0)
	assert_float(read.shelf("gba").size).is_equal(1.0)
	assert_float(read.shelf("gba").spacing).is_equal_approx(0.8, 1e-5)
	assert_bool(read.shelf("n64").is_plain()).is_true()
	assert_str(read.finish.preset()).is_equal("Gold")
	assert_float(read.finish.icon_size()).is_equal_approx(0.7, 1e-5)


func test_what_cannot_be_read_starts_plain_and_a_value_out_of_bounds_is_held() -> void:
	for text: String in ["", "{", "[]", "{\"shelves\": 2, \"tile\": []}", "{\"shelves\": {\"ps2\": {\"size\": \"big\"}}}"]:
		var plain := ShelfLooks.of(text)
		assert_bool(plain.shelf("ps2").is_plain()).override_failure_message(text).is_true()
		assert_dict(plain.finish.values).is_equal(TileFinish.new().values)
	var held := ShelfLooks.of("{\"shelves\": {\"ps2\": {\"size\": 9000, \"spacing\": -4}}, \"tile\": {\"gloss\": 400}}")
	assert_float(held.shelf("ps2").size).is_equal(ShelfLook.SIZE.y / 100.0)
	assert_float(held.shelf("ps2").spacing).is_equal(ShelfLook.SPACING.x / 100.0)
	assert_float(held.finish.values[&"gloss"]).is_equal(100.0)


func test_only_the_look_of_the_folders_mixes_media() -> void:
	var looks := ShelfLooks.new()
	assert_bool(looks.shelf(ShelfLooks.FOLDERS).mixed).is_true()
	assert_bool(looks.shelf("ps2").mixed).is_false()


func test_every_material_is_within_the_sliders_and_named_until_one_moves() -> void:
	for named in TileFinish.PRESETS:
		var finish := TileFinish.new()
		finish.use_preset(named)
		assert_str(finish.preset()).is_equal(named)
		for key in TileFinish.PRESET_KEYS:
			var along := TileFinish.RANGES[key]
			assert_float(finish.values[key]).override_failure_message("%s %s" % [named, key]).is_between(along.x, along.y)
		finish.values[&"gloss"] = 33.0
		assert_str(finish.preset()).is_empty()


func test_glossier_is_less_rough_and_metal_varnish_and_glow_are_none_until_asked() -> void:
	var finish := TileFinish.new()
	var plain := finish.shell_parameters()
	finish.values[&"gloss"] = 100.0
	var rough: float = plain[&"roughness"]
	var glossy: float = finish.shell_parameters()[&"roughness"]
	assert_float(glossy).is_less(rough)
	for key: StringName in [&"metallic", &"clearcoat", &"emission_energy"]:
		var none: float = plain[key]
		assert_float(none).is_equal(0.0)
