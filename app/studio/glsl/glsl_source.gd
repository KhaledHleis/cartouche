# SPDX-License-Identifier: GPL-3.0-or-later
class_name GlslSource
extends RefCounted
## A background shader written elsewhere, as [GlslCanvas] can compile it. It takes one fragment shader with no picture
## of its own, in the GLSL of a web page: shader.gallery's (`u_time`, `u_resolution`, `u_palette`), GLSL Sandbox's
## (`time`, `resolution`) or Shadertoy's (`mainImage`, `iTime`). It is rewritten as Vulkan's GLSL: its uniforms go in one
## block, its names of the pixel and its colour become globals. Every uniform the app does not feed is a slider
## ([Knob]), as its description says when it comes with one, or as its comments let guess.

## What feeds a uniform.
enum Feed { KNOB, TIME, RESOLUTION, PALETTE, COLOUR, ONE, NOTHING }

## The largest shader read, in characters: far over any background's.
const LONGEST := 200_000
## The colours a shader takes.
const PALETTE := 4

const _FED: Dictionary[String, Feed] = {
	"u_time": Feed.TIME, "time": Feed.TIME, "iTime": Feed.TIME, "iGlobalTime": Feed.TIME, "uTime": Feed.TIME,
	"u_resolution": Feed.RESOLUTION, "resolution": Feed.RESOLUTION, "iResolution": Feed.RESOLUTION,
	"uResolution": Feed.RESOLUTION, "u_palette": Feed.PALETTE, "u_pixelRatio": Feed.ONE, "u_mouse": Feed.NOTHING,
	"mouse": Feed.NOTHING, "iMouse": Feed.NOTHING, "uMouse": Feed.NOTHING, "iFrame": Feed.NOTHING, "iTimeDelta": Feed.NOTHING,
	"iDate": Feed.NOTHING,
}
## What Shadertoy declares for its shaders.
const _SHADERTOY: Dictionary[String, String] = {"iTime": "float", "iGlobalTime": "float", "iResolution": "vec3",
	"iMouse": "vec4", "iFrame": "int", "iTimeDelta": "float", "iDate": "vec4"}
const _TYPES: PackedStringArray = ["float", "int", "bool", "vec2", "vec3", "vec4"]
## Names a web shader may use that Vulkan's GLSL keeps for itself.
const _KEPT := "sample|buffer|shared|patch|smooth|flat|coherent|volatile|restrict|subroutine|precise|noperspective|centroid"
const _NUMBER := "[-+]?(?:\\d+\\.?\\d*|\\.\\d+)"

static var _comments := RegEx.create_from_string("//[^\\n]*|/\\*[\\s\\S]*?\\*/")
static var _header := RegEx.create_from_string("/\\*@shader\\s*(\\{[\\s\\S]*?\\})\\s*\\*/")
static var _uniform := RegEx.create_from_string(
	"(?m)^[ \\t]*uniform\\s+(?:(?:low|medium|high)p\\s+)?(\\w+)\\s+([^;]+);[ \\t]*(?://([^\\n]*))?")
static var _declared := RegEx.create_from_string("^\\s*(\\w+)\\s*(?:\\[\\s*(\\d+)\\s*\\])?\\s*(?:=\\s*(%s))?\\s*$" % _NUMBER)
static var _said_default := RegEx.create_from_string("(?i)default\\s*[:=]?\\s*(%s)" % _NUMBER)
static var _said_range := RegEx.create_from_string("(%s)\\s*(?:\\.\\.\\.?|to|-|–|,)\\s*(%s)" % [_NUMBER, _NUMBER])

## The shader rewritten; empty when [member problem] says why not.
var code := ""
## Why it cannot be a background, as a msgid; empty when it can, as far as its text tells.
var problem := ""
## What came with it: its name, its author, its sliders ([code]params[/code]).
var described := {}
var knobs: Array[Knob] = []

## Each uniform's place in the block, 16 bytes each, and what feeds it. The first place is the picture's size.
var _slots: Array[Slot] = []
var _places := 1


## One slider of a shader.
class Knob:
	extends RefCounted

	var uniform := ""
	## Its name on screen, the shader's own: never translated.
	var label := ""
	var low := 0.0
	var high := 1.0
	var step := 0.01
	var start := 0.5
	## Written after its value: a unit.
	var unit := ""

	## [param value] held to the slider.
	func held(value: float) -> float:
		return clampf(snappedf(value - low, step) + low, low, high)

	## [param value] as the slider writes it.
	func written(value: float) -> String:
		return String.num(value, clampi(ceili(-log(step) / log(10.0) - 0.001), 0, 4)) + unit

	## A slider along [param range_of]: its lowest, its highest, its step and its start.
	static func along(range_of: Vector4, written_after := "") -> Knob:
		var knob := Knob.new()
		knob.low = range_of.x
		knob.high = range_of.y
		knob.step = range_of.z
		knob.start = range_of.w
		knob.unit = written_after
		return knob


class Slot:
	extends RefCounted

	var name: String
	var type: String
	var count := 0
	var feed: Feed
	var at := 0


## [param text] read, with its description beside it ([param beside], shader.gallery's `meta.json`) when it has one.
static func read(text: String, beside := {}) -> GlslSource:
	var read_one := GlslSource.new()
	read_one._read(text, beside)
	return read_one


## The block's bytes: the sliders at [param values] (their start where it holds none), over [param size] pixels, at
## [param seconds], in [param palette] (none: the shader's own colours).
func block(values: Dictionary, size: Vector2, seconds: float, palette: Array[Color]) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(_places * 16)
	_encode(bytes, 0, [size.x, size.y])
	var knob := 0
	var coloured := 0
	for slot in _slots:
		var at := slot.at * 16
		match slot.feed:
			Feed.KNOB:
				var value: float = values.get(slot.name, knobs[knob].start)
				knob += 1
				if slot.type == "float":
					bytes.encode_float(at, value)
				else:
					bytes.encode_s32(at, roundi(value))
			Feed.TIME:
				bytes.encode_float(at, seconds)
			Feed.RESOLUTION:
				_encode(bytes, at, [size.x, size.y, 1.0])
			Feed.ONE:
				bytes.encode_float(at, 1.0)
			Feed.PALETTE, Feed.COLOUR:
				for i in maxi(slot.count, 1):
					if palette.is_empty() and slot.feed == Feed.PALETTE:
						break
					var colour := Color.WHITE if palette.is_empty() else palette[(coloured + i) % palette.size()]
					_encode(bytes, at + i * 16, [colour.r, colour.g, colour.b])
					if slot.type == "vec4":
						bytes.encode_float(at + i * 16 + 12, 1.0)
				coloured += maxi(slot.count, 1)
	return bytes


static func _encode(bytes: PackedByteArray, at: int, numbers: Array[float]) -> void:
	for i in numbers.size():
		bytes.encode_float(at + i * 4, numbers[i])


func _read(text: String, beside: Dictionary) -> void:
	text = text.trim_prefix("\ufeff").replace("\r\n", "\n")
	described = beside
	var header := _header.search(text)
	if header and described.is_empty():
		var parsed: Variant = JSON.parse_string(header.get_string(1))
		if parsed is Dictionary:
			described = parsed
	if text.length() > LONGEST:
		problem = "This shader is too long"
		return
	for found in _uniform.search_all(text):
		_declare(found.get_string(1), found.get_string(2), found.get_string(3))
		if problem:
			return
	var body := _without(_uniform, _without(_comments, _without(_uniform, text)))
	if _has(body, "\\b(?:texture2D|textureCube|texture|texelFetch|sampler2D|samplerCube|iChannel\\d)\\b"):
		problem = "This shader needs pictures, which a background cannot have"
		return
	var shadertoy := _has(body, "\\bvoid\\s+mainImage\\s*\\(") and not _has(body, "\\bvoid\\s+main\\s*\\(")
	if not shadertoy and not _has(body, "\\bvoid\\s+main\\s*\\("):
		problem = "This is not a GLSL fragment shader"
		return
	if shadertoy:
		for name: String in _SHADERTOY:
			if _has(body, "\\b%s\\b" % name) and not _slots.any(func(slot: Slot) -> bool: return slot.name == name):
				_declare(_SHADERTOY[name], name, "")
	code = _rewritten(body, shadertoy)


## The uniforms of one line: [param names], as declared, of [param type], with the comment [param said] after them.
func _declare(type: String, names: String, said: String) -> void:
	if type not in _TYPES:
		problem = "This shader needs pictures, which a background cannot have" if type.begins_with("sampler") \
			else "This shader asks for something a background cannot give"
		return
	for part in _without(_comments, names).split(","):
		var found := _declared.search(part)
		if not found:
			problem = "This is not a GLSL fragment shader"
			return
		var slot := Slot.new()
		slot.name = found.get_string(1)
		slot.type = type
		slot.count = found.get_string(2).to_int()
		slot.at = _places
		slot.feed = _feed_of(slot)
		if slot.feed == Feed.KNOB:
			knobs.append(_knob(slot, found.get_string(3), said))
		_slots.append(slot)
		_places += maxi(slot.count, 1)


static func _feed_of(slot: Slot) -> Feed:
	if _FED.has(slot.name):
		return _FED[slot.name]
	if slot.count > 0 or slot.type == "vec2":
		return Feed.COLOUR if slot.type in ["vec3", "vec4"] else Feed.NOTHING
	return Feed.COLOUR if slot.type in ["vec3", "vec4"] else Feed.KNOB


## The slider of [param slot]: as described, else started at [param given] or at what the comment [param said] tells.
func _knob(slot: Slot, given: String, said: String) -> Knob:
	var knob := Knob.new()
	knob.uniform = slot.name
	knob.label = slot.name.trim_prefix("u_").capitalize()
	var params: Variant = described.get("params")
	if params is Array:
		for each: Variant in params:
			var told_of: Dictionary = each if each is Dictionary else {}
			if told_of.get("uniform") == slot.name:
				_described_knob(knob, told_of)
				return knob
	var whole := slot.type != "float"
	var default := _said_default.search(said)
	var told := given if given else default.get_string(1) if default else ""
	var spread := _said_range.search(said)
	knob.start = told.to_float() if told else (1.0 if whole else 0.5)
	if slot.type == "bool":
		knob.high = 1.0
	elif spread and spread.get_string(1).to_float() < spread.get_string(2).to_float():
		knob.low = spread.get_string(1).to_float()
		knob.high = spread.get_string(2).to_float()
		knob.start = clampf(knob.start, knob.low, knob.high) if told else (knob.low + knob.high) / 2.0
	else:
		knob.low = minf(0.0, knob.start * 2.0)
		knob.high = maxf(knob.start * 2.0, 0.0 if knob.start < 0.0 else 1.0)
	# A count is told without a point: "default 9".
	whole = whole or (not told.is_empty() and not told.contains(".") and absf(knob.start) >= 2.0)
	knob.step = 1.0 if whole else (knob.high - knob.low) / 100.0
	return knob


static func _described_knob(knob: Knob, told: Dictionary) -> void:
	knob.label = str(told.get("label", knob.label)).left(40)
	knob.low = _number(told, "min", 0.0)
	knob.high = maxf(_number(told, "max", 1.0), knob.low + 0.001)
	var whole_way := knob.high - knob.low
	knob.step = clampf(_number(told, "step", whole_way / 100.0), whole_way / 1000.0, whole_way)
	knob.start = clampf(_number(told, "default", knob.low), knob.low, knob.high)


static func _number(told: Dictionary, key: String, missing: float) -> float:
	var value: Variant = told.get(key)
	if value is float or value is int:
		var number: float = value
		return number
	return missing


## [param body], its comments and uniforms gone, as Vulkan's GLSL: the image's first line is its top there, the last
## one on the web.
func _rewritten(body: String, shadertoy: bool) -> String:
	body = _replaced(body, "(?m)^[ \\t]*#[ \\t]*(?:version|extension)[^\\n]*$", "")
	body = _replaced(body, "\\bprecision\\s+\\w+\\s+\\w+\\s*;", "")
	var varied := PackedStringArray()
	for found in RegEx.create_from_string("(?m)^[ \\t]*(?:varying|in)\\s+(?:\\w+p\\s+)?vec2\\s+(\\w+)\\s*;").search_all(body):
		varied.append(found.get_string(1))
	body = _replaced(body, "(?m)^[ \\t]*(?:varying|in)\\s+(?:\\w+p\\s+)?(vec2\\s+\\w+\\s*;)", "$1")
	var colour := "cw_colour"
	var out := RegEx.create_from_string("(?m)^[ \\t]*(?:layout\\s*\\([^)]*\\)\\s*)?out\\s+(?:\\w+p\\s+)?vec4\\s+(\\w+)\\s*;").search(body)
	if out:
		colour = out.get_string(1)
		body = body.replace(out.get_string(), "vec4 %s;" % colour)
	body = _replaced(body, "\\bgl_FragColor\\b|\\bgl_FragData\\s*\\[\\s*0\\s*\\]", "cw_colour")
	body = _replaced(body, "\\bgl_FragCoord\\b", "cw_coord")
	body = _replaced(body, "\\b(%s)\\b" % _KEPT, "cw_$1")
	body = _replaced(body, "\\bvoid\\s+main\\s*\\(\\s*(?:void)?\\s*\\)", "void cw_main()")
	var lines := PackedStringArray(["#version 450", "layout(location = 0) out vec4 cw_out;"])
	lines.append("layout(set = 0, binding = 0, std140) uniform CwBlock {\n\tvec4 cw_size;")
	for slot in _slots:
		lines.append("\tlayout(offset = %d) %s %s%s;" % [slot.at * 16, slot.type, slot.name,
			"[%d]" % slot.count if slot.count else ""])
	lines.append_array(["};", "vec4 cw_colour;", "vec4 cw_coord;", body])
	if shadertoy:
		lines.append("void cw_main() { mainImage(cw_colour, cw_coord.xy); }")
	lines.append("void main() {\n\tcw_coord = vec4(gl_FragCoord.x, cw_size.y - gl_FragCoord.y, 0.0, 1.0);")
	for name in varied:
		lines.append("\t%s = cw_coord.xy / cw_size.xy;" % name)
	lines.append("\tcw_main();\n\tcw_out = vec4(clamp(%s.rgb, 0.0, 1.0), 1.0);\n}\n" % colour)
	return "\n".join(lines)


static func _has(text: String, pattern: String) -> bool:
	return RegEx.create_from_string(pattern).search(text) != null


static func _replaced(text: String, pattern: String, by: String) -> String:
	return RegEx.create_from_string(pattern).sub(text, by, true)


static func _without(what: RegEx, text: String) -> String:
	return what.sub(text, " ", true)
