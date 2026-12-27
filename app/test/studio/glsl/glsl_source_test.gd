# SPDX-License-Identifier: GPL-3.0-or-later
extends GdUnitTestSuite
## Shaders of the web read as backgrounds: what feeds them, their sliders, and why one cannot be a background.

const _MAIN := "\nvoid main() { gl_FragColor = vec4(1.0); }"


func _knob(line: String) -> GlslSource.Knob:
	var read := GlslSource.read(line + _MAIN)
	assert_str(read.problem).is_empty()
	return read.knobs[0]


func test_what_the_app_feeds_is_no_slider() -> void:
	var read := GlslSource.read("""precision highp float;
uniform float u_time;
uniform vec2 u_resolution, u_mouse;
uniform vec3 u_palette[4];
uniform float u_warp;""" + _MAIN)
	assert_array(read.knobs.map(func(knob: GlslSource.Knob) -> String: return knob.uniform)).is_equal(["u_warp"])
	assert_str(read.code).starts_with("#version 450").not_contains("precision").not_contains("gl_FragColor")


func test_a_described_slider_stands_as_its_description_says() -> void:
	var read := GlslSource.read("uniform float u_warp;" + _MAIN, {"params": [
		{"uniform": "u_warp", "label": "Fold", "min": 1.0, "max": 5.0, "step": 0.5, "default": 2.0}]})
	var knob := read.knobs[0]
	assert_str(knob.label).is_equal("Fold")
	assert_array([knob.low, knob.high, knob.step, knob.start]).is_equal([1.0, 5.0, 0.5, 2.0])
	assert_float(knob.held(2.7)).is_equal(2.5)
	assert_float(knob.held(9.0)).is_equal(5.0)
	assert_str(knob.written(2.5)).is_equal("2.5")


func test_a_description_in_the_shader_s_first_comment_is_read() -> void:
	var read := GlslSource.read("""/*@shader {"name": "Wax", "params": [{"uniform": "u_a", "label": "Melt", "max": 3}]} */
uniform float u_a;""" + _MAIN)
	assert_str(str(read.described.get("name"))).is_equal("Wax")
	assert_str(read.knobs[0].label).is_equal("Melt")
	assert_float(read.knobs[0].high).is_equal(3.0)


func test_a_slider_without_description_is_guessed_from_its_line() -> void:
	var ranged := _knob("uniform float u_line_width; // default 0.4 (0.1 to 2.0)")
	assert_str(ranged.label).is_equal("Line Width")
	assert_array([ranged.low, ranged.high, ranged.start]).is_equal([0.1, 2.0, 0.4])
	var given := _knob("uniform float speed = 3.0;")
	assert_array([given.low, given.high, given.start]).is_equal([0.0, 6.0, 3.0])
	var count := _knob("uniform int petals; // default 9")
	assert_array([count.step, count.start]).is_equal([1.0, 9.0])
	var bare := _knob("uniform float amount;")
	assert_array([bare.low, bare.high, bare.start]).is_equal([0.0, 1.0, 0.5])


func test_shadertoy_s_main_is_called_with_what_it_reads() -> void:
	var read := GlslSource.read("void mainImage(out vec4 c, in vec2 p) { c = vec4(p / iResolution.xy, sin(iTime), 1.0); }")
	assert_str(read.problem).is_empty()
	assert_array(read.knobs).is_empty()
	assert_str(read.code).contains("vec3 iResolution;").contains("float iTime;").contains("mainImage(cw_colour, cw_coord.xy)")


func test_what_cannot_be_a_background_says_why(text: String, problem: String, _test_parameters := [
		["", "This is not a GLSL fragment shader"],
		["<html>uniform</html>", "This is not a GLSL fragment shader"],
		["uniform sampler2D u_picture;" + _MAIN, "This shader needs pictures, which a background cannot have"],
		["void mainImage(out vec4 c, in vec2 p) { c = texture(iChannel0, p); }",
			"This shader needs pictures, which a background cannot have"],
		["uniform mat4 u_turn;" + _MAIN, "This shader asks for something a background cannot give"],
		["//".rpad(GlslSource.LONGEST + 1, "x") + _MAIN, "This shader is too long"]]) -> void:
	var read := GlslSource.read(text)
	assert_str(read.problem).is_equal(problem)
	assert_str(read.code).is_empty()


func test_the_block_holds_each_uniform_at_its_place() -> void:
	var read := GlslSource.read("""uniform float u_time;
uniform vec2 u_resolution;
uniform float u_warp; // default 0.25
uniform int u_count; // default 4
uniform vec3 u_palette[4];""" + _MAIN)
	var bytes := read.block({"u_warp": 0.75}, Vector2(640, 480), 12.5, [Color.RED, Color.GREEN])
	assert_int(bytes.size()).is_equal(16 * 9)
	assert_array([bytes.decode_float(0), bytes.decode_float(4)]).is_equal([640.0, 480.0])
	assert_float(bytes.decode_float(16)).is_equal(12.5)
	assert_float(bytes.decode_float(32)).is_equal(640.0)
	assert_float(bytes.decode_float(48)).is_equal(0.75)
	assert_int(bytes.decode_s32(64)).is_equal(4)
	assert_float(bytes.decode_float(80)).is_equal(1.0)
	assert_float(bytes.decode_float(100)).is_equal(1.0)
	# No colours asked: the shader sees none and takes its own.
	assert_int(read.block({}, Vector2.ONE, 0.0, []).slice(80).count(0)).is_equal(64)
