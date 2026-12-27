# SPDX-License-Identifier: GPL-3.0-or-later
class_name OwnShader
extends RefCounted
## A background shader the player brought in, or a variation of one: its text, what came with it, and where its sliders
## stand. [ShaderShelf] keeps them; [Backdrop] shows one.

## The colours a shader is given, by their key, and their name on screen: the ones its author chose, then a wall's.
const COLOURS: Dictionary[StringName, String] = {&"own": "The shader's own", &"console": "The console's", &"ember": "Ember",
	&"deep_sea": "Deep sea", &"forest": "Forest", &"violet": "Violet", &"rose": "Rose", &"mono": "Grey"}
## Its pace and how much of it shows over the theme, whatever the shader: their least, most, step and start.
const PACE := Vector4(0.1, 2.0, 0.1, 1.0)
const STRENGTH := Vector4(0.1, 1.0, 0.05, 0.7)

var id := 0
var name := ""
var source := ""
## What came with it (shader.gallery's `meta.json`).
var about := {}
## Its sliders moved, by uniform; the others stand at their start.
var values := {}
var colour := &"own"
var pace := PACE.w
var strength := STRENGTH.w

var _read: GlslSource


## The shader [param kept] holds, as [method to_wire] wrote it.
static func of(kept: Dictionary) -> OwnShader:
	var shader := OwnShader.new()
	shader.id = roundi(_number(kept, "id", 0.0))
	shader.name = str(kept.get("name", ""))
	shader.source = str(kept.get("source", ""))
	shader.about = _object(kept, "about")
	var moved := _object(kept, "values")
	for uniform: String in moved:
		shader.values[uniform] = _number(moved, uniform, 0.0)
	var coloured := StringName(str(kept.get("colour", "")))
	shader.colour = coloured if coloured in COLOURS else &"own"
	shader.pace = clampf(_number(kept, "pace", PACE.w), PACE.x, PACE.y)
	shader.strength = clampf(_number(kept, "strength", STRENGTH.w), STRENGTH.x, STRENGTH.y)
	return shader


func to_wire() -> Dictionary:
	return {"id": id, "name": name, "source": source, "about": about, "values": values.duplicate(), "colour": String(colour),
		"pace": pace, "strength": strength}


func copy() -> OwnShader:
	return OwnShader.of(to_wire())


## Its text as the graphics chip takes it, read once.
func glsl() -> GlslSource:
	if not _read:
		_read = GlslSource.read(source, about)
	return _read


func value_of(knob: GlslSource.Knob) -> float:
	return knob.held(_number(values, knob.uniform, knob.start))


## Everything back where the shader starts.
func reset() -> void:
	values.clear()
	colour = &"own"
	pace = PACE.w
	strength = STRENGTH.w


## Its sliders put where [param other]'s stand.
func stand_as(other: OwnShader) -> void:
	values = other.values.duplicate()
	colour = other.colour
	pace = other.pace
	strength = other.strength


## The colours to give it, the selected console's gel being [param gel]; none for its own.
func palette(gel: Color) -> Array[Color]:
	if colour == &"own":
		return []
	var hues := ShaderWall.hues(colour, gel)
	return [hues[0], hues[1], hues[0].lerp(Color.WHITE, 0.4), hues[0].lerp(hues[1], 0.5)]


## A look that came with it ([code]post[/code] in shader.gallery's description), 1 when it tells none.
func look(key: String) -> float:
	return clampf(_number(_object(about, "post"), key, 1.0), 0.0, 3.0)


static func _object(held: Dictionary, key: String) -> Dictionary:
	var value: Variant = held.get(key)
	return value if value is Dictionary else {}


static func _number(held: Dictionary, key: String, missing: float) -> float:
	var value: Variant = held.get(key)
	if value is float or value is int:
		var number: float = value
		return number if is_finite(number) else missing
	return missing
