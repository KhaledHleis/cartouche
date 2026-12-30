# SPDX-License-Identifier: GPL-3.0-or-later
class_name TileFinish
extends RefCounted
## What the tiles of the Android apps are made of, as the player set it: the colour, shine and thickness of the tile,
## and how its icon shines. Every value is a plain number, as [LookPanel]'s sliders move it and [ShelfLooks] keeps it.

## The materials to start from, by name: hue (degrees), colour, brightness, gloss, metal, varnish and glow (percent).
## The thickness and the icon's shine stay as they are.
const PRESETS: Dictionary[String, Array] = {
	"Plastic": [220.0, 4.0, 85.0, 60.0, 0.0, 0.0, 0.0],
	"Matte": [220.0, 6.0, 80.0, 5.0, 0.0, 0.0, 0.0],
	"Piano black": [230.0, 25.0, 6.0, 90.0, 0.0, 100.0, 0.0],
	"Steel": [215.0, 6.0, 78.0, 68.0, 100.0, 0.0, 0.0],
	"Gold": [42.0, 62.0, 95.0, 74.0, 100.0, 20.0, 0.0],
	"Copper": [18.0, 58.0, 85.0, 66.0, 100.0, 10.0, 0.0],
	"Candy": [345.0, 72.0, 95.0, 80.0, 0.0, 100.0, 0.0],
	"Car paint": [212.0, 88.0, 65.0, 62.0, 55.0, 100.0, 0.0],
	"Neon": [165.0, 85.0, 100.0, 50.0, 0.0, 0.0, 70.0],
}
## The values a preset sets, in the order of its numbers.
const PRESET_KEYS: Array[StringName] = [&"hue", &"colour", &"brightness", &"gloss", &"metal", &"varnish", &"glow"]
## Every value: its lowest, its highest, a slider's step, and where it starts.
const RANGES: Dictionary[StringName, Vector4] = {
	&"hue": Vector4(0.0, 360.0, 5.0, 220.0),
	&"colour": Vector4(0.0, 100.0, 1.0, 4.0),
	&"brightness": Vector4(0.0, 100.0, 1.0, 85.0),
	&"gloss": Vector4(0.0, 100.0, 1.0, 60.0),
	&"metal": Vector4(0.0, 100.0, 1.0, 0.0),
	&"varnish": Vector4(0.0, 100.0, 1.0, 0.0),
	&"glow": Vector4(0.0, 100.0, 1.0, 0.0),
	&"thickness": Vector4(30.0, 300.0, 5.0, 100.0),
	&"icon_size": Vector4(40.0, 100.0, 1.0, 100.0),
	&"icon_gloss": Vector4(0.0, 100.0, 1.0, 60.0),
	&"icon_varnish": Vector4(0.0, 100.0, 1.0, 40.0),
}
## The strongest light a glowing tile gives.
const _GLOW := 1.6

var values: Dictionary[StringName, float] = {}


func _init() -> void:
	reset()


## Every value where it starts: the tile as Cartouche made it.
func reset() -> void:
	for key in RANGES:
		values[key] = RANGES[key].w


## What [param kept] holds ([method written]); what cannot be read in it stays where it starts.
static func of(kept: Dictionary) -> TileFinish:
	var finish := TileFinish.new()
	for key in RANGES:
		var value: Variant = kept.get(String(key))
		if value is float or value is int:
			var number: float = value
			finish.values[key] = clampf(number, RANGES[key].x, RANGES[key].y)
	return finish


func written() -> Dictionary:
	var out := {}
	for key in values:
		out[String(key)] = values[key]
	return out


func use_preset(named: String) -> void:
	var numbers := PRESETS[named]
	for at in PRESET_KEYS.size():
		values[PRESET_KEYS[at]] = numbers[at]


## The name of the preset the tile stands at; empty when it was moved off them all.
func preset() -> String:
	for named in PRESETS:
		var numbers := PRESETS[named]
		var same := true
		for at in PRESET_KEYS.size():
			var number: float = numbers[at]
			same = same and is_equal_approx(values[PRESET_KEYS[at]], number)
		if same:
			return named
	return ""


func color() -> Color:
	return Color.from_hsv(fposmod(values[&"hue"], 360.0) / 360.0, values[&"colour"] / 100.0, values[&"brightness"] / 100.0)


## The tile's thickness, as a part of the one it is modelled with.
func thickness() -> float:
	return values[&"thickness"] / 100.0


## How wide the icon is on the tile, as a part of its whole face: smaller, more of the tile shows round it.
func icon_size() -> float:
	return values[&"icon_size"] / 100.0


## The parameters of `solid.gdshader` the tile is drawn with.
func shell_parameters() -> Dictionary[StringName, Variant]:
	return {
		&"albedo": color(),
		&"roughness": 1.0 - values[&"gloss"] / 100.0,
		&"metallic": values[&"metal"] / 100.0,
		&"clearcoat": values[&"varnish"] / 100.0,
		&"clearcoat_roughness": 0.06,
		&"emission": color(),
		&"emission_energy": values[&"glow"] / 100.0 * _GLOW,
	}


## The parameters of `label.gdshader` its icon is drawn with.
func icon_parameters() -> Dictionary[StringName, Variant]:
	return {&"roughness": 1.0 - values[&"icon_gloss"] / 100.0, &"varnish": values[&"icon_varnish"] / 100.0}
