# SPDX-License-Identifier: GPL-3.0-or-later
extends GdUnitTestSuite
## The player's own background shaders over the consoles screen: brought in, tuned, kept as variations, removed.

const Fixtures := preload("res://test/screens/fixtures.gd")


func after_test() -> void:
	Backdrop.show(&"light", true, ShaderWall.new())
	Backdrop.show_own(null)
	ShaderShelf.current = ShaderShelf.new()


## The carousel over [param device], the player's shaders open from the settings.
func _opened(device: Fixtures.NewDevice) -> Carousel:
	var carousel := await Fixtures.shown(self, device)
	await Fixtures.joypad(self, JOY_BUTTON_Y)
	var menu: SettingsMenu = carousel.get_node("%Screens/Settings")
	await Fixtures.wait(self, func() -> bool: return menu.state == SettingsMenu.State.OPEN and not menu.holds_presses())
	while Fixtures.focus(self).name != &"Wall":
		await Fixtures.action(self, &"ui_down")
	await Fixtures.joypad(self, JOY_BUTTON_A)
	assert_bool(await Fixtures.on(self, carousel, "Wall")).is_true()
	await await_idle_frame()
	if Fixtures.focus(self).name != &"Own":
		await Fixtures.action(self, &"ui_up")
	await _ask(carousel, "Your shaders", "Shaders")
	return carousel


## Goes down to the line saying [param text] and asks for it, which leads to the page [param page].
func _ask(carousel: Carousel, text: String, page: String) -> void:
	await await_idle_frame()
	for step in 20:
		if (Fixtures.focus(self) as Control).get(&"text") == text:
			break
		await Fixtures.action(self, &"ui_down")
	assert_str(str(Fixtures.focus(self).get(&"text"))).is_equal(text)
	await Fixtures.joypad(self, JOY_BUTTON_A)
	assert_bool(await Fixtures.on(self, carousel, page)).override_failure_message("%s does not lead to %s" % [text, page]).is_true()
	await await_idle_frame()


static func _names() -> Array:
	return ShaderShelf.current.shaders.map(func(shader: OwnShader) -> String: return shader.name)


static func _note(carousel: Carousel) -> String:
	return (carousel.get_node("%Screens/Shaders") as ShaderListScreen)._note.text


func test_a_gallery_s_shader_is_tuned_and_saved_as_a_variation_that_leaves_it_as_it_was() -> void:
	var device := Fixtures.past_first_launch(self, {"ps2": 3})
	var carousel := await _opened(device)
	await _ask(carousel, "Browse shader.gallery", "Shaders")
	await _ask(carousel, "Wax", "ShaderTune")
	assert_str(Backdrop.own.name).is_equal("Wax")
	await Fixtures.action(self, &"ui_right")
	assert_dict(Backdrop.own.values).is_equal({"u_glow": 1.5})
	await _ask(carousel, "Save as a variation", "ShaderTune")
	assert_array(_names()).is_equal(["Wax", "Wax 2"])
	assert_str(Backdrop.own.name).is_equal("Wax 2")
	assert_dict(ShaderShelf.current.shaders[0].values).is_empty()
	assert_dict(ShaderShelf.current.shaders[1].values).is_equal({"u_glow": 1.5})
	var kept := ShaderShelf.of(device.shaders)
	assert_str(kept.shown.name).is_equal("Wax 2")
	assert_dict(kept.shown.values).is_equal({"u_glow": 1.5})


func test_everything_put_back_and_a_shader_removed_at_the_second_press() -> void:
	var device := Fixtures.past_first_launch(self, {"ps2": 3})
	var carousel := await _opened(device)
	await _ask(carousel, "Open a GLSL file", "ShaderTune")
	assert_str(Backdrop.own.name).is_equal("Lamp")
	await Fixtures.action(self, &"ui_left")
	assert_dict(Backdrop.own.values).is_not_empty()
	await _ask(carousel, "Put everything back", "ShaderTune")
	assert_dict(Backdrop.own.values).is_empty()
	await _ask(carousel, "Remove this shader", "ShaderTune")
	assert_array(_names()).is_equal(["Lamp"])
	await _ask(carousel, "Press again to remove it", "Shaders")
	assert_array(_names()).is_empty()
	assert_object(Backdrop.own).is_null()
	assert_array(ShaderShelf.of(device.shaders).shaders).is_empty()


func test_a_shader_kept_shows_at_the_next_start_and_none_brings_the_wall_back() -> void:
	var device := Fixtures.past_first_launch(self, {"ps2": 3})
	var shelf := ShaderShelf.new()
	var shader := OwnShader.new()
	shader.source = device.shader_text
	shelf.add(shader, "Lamp")
	shelf.shown = shader
	device.shaders = shelf.written()
	var carousel := await _opened(device)
	assert_str(Backdrop.own.name).is_equal("Lamp")
	for step in 3:
		await Fixtures.action(self, &"ui_up")
	await _ask(carousel, "No shader", "Wall")
	assert_object(Backdrop.own).is_null()
	assert_object(ShaderShelf.of(device.shaders).shown).is_null()
	assert_array(_names()).is_equal(["Lamp"])


func test_a_shader_that_cannot_come_says_why_and_changes_nothing(line: String, request: Fixtures.Request, code: StringName,
		text: String, said: String, _test_parameters := [
		["Open a GLSL file", Fixtures.Request.PICK_SHADER, &"cancelled", "", ""],
		["Open a GLSL file", Fixtures.Request.PICK_SHADER, &"unexpected", "", "This file cannot be read"],
		["Browse shader.gallery", Fixtures.Request.GALLERY_SHADERS, &"server_unreachable", "", "shader.gallery cannot be reached"],
		["Open a GLSL file", Fixtures.Request.CURTAIN, &"", "a letter", "This is not a GLSL fragment shader"]]) -> void:
	var device := Fixtures.past_first_launch(self, {"ps2": 3})
	if code:
		device.failures[request] = code
	if text:
		device.shader_text = text
	var carousel := await _opened(device)
	await _ask(carousel, line, "Shaders")
	assert_bool(await Fixtures.until(self, func() -> bool: return _note(carousel) == said)) \
		.override_failure_message(_note(carousel)).is_true()
	assert_array(_names()).is_empty()
	assert_object(Backdrop.own).is_null()


func test_left_and_right_jump_along_a_long_list() -> void:
	var device := Fixtures.past_first_launch(self, {"ps2": 3})
	var shelf := ShaderShelf.new()
	for i in 12:
		var shader := OwnShader.new()
		shader.source = device.shader_text
		shelf.add(shader, "Lamp")
	device.shaders = shelf.written()
	await _opened(device)
	assert_int(Fixtures.focus(self).get_index()).is_equal(0)
	await Fixtures.action(self, &"ui_right")
	assert_int(Fixtures.focus(self).get_index()).is_equal(8)
	await Fixtures.action(self, &"ui_right")
	assert_int(Fixtures.focus(self).get_index()).is_equal(15)
	await Fixtures.action(self, &"ui_left")
	assert_int(Fixtures.focus(self).get_index()).is_equal(7)
