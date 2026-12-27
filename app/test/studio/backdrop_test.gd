# SPDX-License-Identifier: GPL-3.0-or-later
extends GdUnitTestSuite
## The backdrop shown: its palettes as the tokens give them, and the theme it changes and gives back.


const ShaderWallTest := preload("res://test/studio/shader_wall_test.gd")


func after_test() -> void:
	Backdrop.show(&"light", true, ShaderWall.new())


func test_every_value_of_every_scheme_is_a_field_of_its_palette() -> void:
	for scheme: int in StudioTokens.Scheme.values():
		var palette := Palette.of(scheme as StudioTokens.Scheme)
		var values := StudioTokens.SCHEMES[scheme]
		for key: StringName in values:
			assert_bool(key in palette).override_failure_message("%s has no %s" % [scheme, key]).is_true()
			assert_bool(palette.get(key) == values[key]).override_failure_message("%s.%s" % [scheme, key]).is_true()


func test_the_themes_offered_are_those_the_plugin_stores_each_drawing_its_palette_and_device_following_the_system() -> void:
	var stored: PackedStringArray = DesktopPlugin.settings_of(DesktopPlugin.demo("settings"))["backdrops"]
	assert_array(PackedStringArray(Backdrop.NAMES.keys())).is_equal(stored)
	var drawn := PackedStringArray(StudioTokens.Scheme.keys().map(func(key: String) -> String: return key.to_lower()))
	drawn.append_array(PackedStringArray(TintedSchemes.keys()))
	drawn.append("device")
	assert_array(drawn).is_equal(stored)
	for key: StringName in Backdrop.NAMES:
		if key != &"device":
			assert_object(Backdrop.palette_of(key)).is_same(Palette.named(key))


## A tinted theme's text reads on its wall as its scheme's does.
func test_a_tinted_theme_s_text_reads_on_its_wall() -> void:
	for key in TintedSchemes.keys():
		var palette := Palette.named(key)
		for wall: Color in [palette.wall_low, palette.wall_high]:
			assert_float(ShaderWallTest.contrast(palette.ink, wall)).override_failure_message(key).is_greater(4.5)


func test_a_backdrop_shown_tells_every_control_once_and_light_again_gives_the_theme_back_as_made() -> void:
	var theme := ThemeDB.get_project_theme()
	Backdrop.show(&"light", false)
	var made := theme.get_color(&"font_color", &"Label")
	var told := Probe.new()
	add_child(told)
	await await_idle_frame()
	var at_first := told.told
	Backdrop.show(&"dark", false)
	assert_int(told.told - at_first).is_equal(1)
	assert_that(theme.get_color(&"font_color", &"Label")).is_equal(Palette.of(StudioTokens.Scheme.DARK).ink)
	assert_that(RenderingServer.get_default_clear_color()).is_equal(Color.BLACK)
	Backdrop.show(&"dark", false)
	assert_int(told.told - at_first).is_equal(1)
	Backdrop.show(&"light", false)
	assert_that(theme.get_color(&"font_color", &"Label")).is_equal(made)
	told.free()


class Probe extends Control:
	var told := 0

	func _notification(what: int) -> void:
		if what == NOTIFICATION_THEME_CHANGED:
			told += 1
