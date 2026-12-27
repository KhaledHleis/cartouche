# SPDX-License-Identifier: GPL-3.0-or-later
extends GdUnitTestSuite
## The walls a shader draws: the choices the plugin stores, and colours the text over them reads on.


## The contrast of two colours, 1 (none) to 21, as the web's accessibility rules count it.
static func contrast(one: Color, other: Color) -> float:
	var lights: Array[float] = []
	for each: Color in [one, other]:
		var lin := each.srgb_to_linear()
		lights.append(0.2126 * lin.r + 0.7152 * lin.g + 0.0722 * lin.b + 0.05)
	return maxf(lights[0], lights[1]) / minf(lights[0], lights[1])


func test_the_choices_offered_are_those_the_plugin_stores() -> void:
	var stored := DesktopPlugin.settings_of(DesktopPlugin.demo("settings"))
	var fresh := ShaderWall.new()
	for key in ShaderWall.SETTINGS:
		var names: PackedStringArray = stored["%ss" % key]
		assert_array(PackedStringArray(ShaderWall.SETTINGS[key].keys())).is_equal(names)
		assert_str(fresh.get(key)).is_equal(stored[key])


func test_the_text_of_every_theme_reads_on_every_wall_in_every_console_s_gel() -> void:
	var gels: Array[Color] = [StudioTokens.NEUTRAL]
	gels.append_array(StudioTokens.GEL.values())
	for theme: StringName in Backdrop.NAMES:
		var palette := Backdrop.palette_of(theme)
		for colour: StringName in ShaderWall.COLOURS:
			var wall := ShaderWall.new().with(&"wall_colour", colour)
			for gel: Color in gels if colour == &"console" else [StudioTokens.NEUTRAL]:
				var paint := wall.paint(palette, gel)
				for ground: Color in [paint[0], paint[1]]:
					assert_float(contrast(palette.ink, ground)).override_failure_message("%s on %s, %s" % [theme, colour, gel]) \
						.is_greater(4.5)


func test_a_wall_changed_leaves_the_one_it_comes_from_as_it_was() -> void:
	var wall := ShaderWall.new()
	var drawn := wall.with(&"wall_gradient", &"waves")
	assert_bool(wall.is_drawn()).is_false()
	assert_bool(drawn.is_drawn()).is_true()
	assert_bool(drawn.same_as(wall)).is_false()
	assert_bool(drawn.with(&"wall_gradient", &"theme").same_as(wall)).is_true()
