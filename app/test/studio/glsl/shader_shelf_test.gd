# SPDX-License-Identifier: GPL-3.0-or-later
extends GdUnitTestSuite
## The player's shaders and their variations: kept, read again, named, and put back.

const _TEXT := "uniform float u_a; // default 0.5\nvoid main() { gl_FragColor = vec4(u_a); }"


static func _shader() -> OwnShader:
	var shader := OwnShader.new()
	shader.source = _TEXT
	return shader


func test_a_shelf_comes_back_as_it_was_kept() -> void:
	var shelf := ShaderShelf.new()
	shelf.add(_shader(), "Wax")
	var tuned := _shader()
	tuned.about = {"author": "Ada"}
	tuned.values = {"u_a": 0.8}
	tuned.colour = &"violet"
	tuned.pace = 0.4
	tuned.strength = 0.9
	shelf.add(tuned, "Wax")
	shelf.shown = tuned
	var again := ShaderShelf.of(shelf.written())
	assert_array(again.shaders.map(func(shader: OwnShader) -> String: return shader.name)).is_equal(["Wax", "Wax 2"])
	assert_object(again.shown).is_same(again.shaders[1])
	assert_dict(again.shown.to_wire()).is_equal(tuned.to_wire())
	assert_float(again.shown.value_of(again.shown.glsl().knobs[0])).is_equal_approx(0.8, 0.0001)


func test_a_text_that_cannot_be_read_gives_what_it_can(text: String, count: int, _test_parameters := [
		["", 0], ["{", 0], ["[]", 0], ['{"shaders": 3}', 0],
		['{"shown": 7, "shaders": [4, {"id": 1}, {"id": 2, "source": "x", "values": [], "pace": "fast", "colour": "?"}, '
			+ '{"id": 2, "source": "twice"}]}', 1]]) -> void:
	var shelf := ShaderShelf.of(text)
	assert_array(shelf.shaders).has_size(count)
	assert_object(shelf.shown).is_null()
	if count:
		assert_str(shelf.shaders[0].colour).is_equal("own")
		assert_float(shelf.shaders[0].pace).is_equal(OwnShader.PACE.w)


func test_a_name_taken_gets_its_next_number() -> void:
	var shelf := ShaderShelf.new()
	for named: String in ["Wax", "Wax", "Wax 2", "Route 66"]:
		shelf.add(_shader(), named)
	assert_array(shelf.shaders.map(func(shader: OwnShader) -> String: return shader.name)) \
		.is_equal(["Wax", "Wax 2", "Wax 3", "Route 66"])


func test_the_shader_removed_is_shown_no_more_and_its_id_not_given_to_another_kept() -> void:
	var shelf := ShaderShelf.new()
	for i in 3:
		shelf.add(_shader(), "Wax")
	shelf.shown = shelf.shaders[1]
	shelf.remove(shelf.shaders[1])
	assert_object(shelf.shown).is_null()
	shelf.add(_shader(), "Wax")
	assert_array(shelf.shaders.map(func(shader: OwnShader) -> int: return shader.id)).is_equal([1, 3, 4])


func test_everything_put_back_stands_where_the_shader_starts() -> void:
	var shader := _shader()
	shader.values = {"u_a": 1.0}
	shader.colour = &"rose"
	shader.pace = 2.0
	shader.strength = 0.2
	shader.reset()
	assert_dict(shader.to_wire()).is_equal(_shader().to_wire())
	assert_array(shader.palette(Color.RED)).is_empty()
