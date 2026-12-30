# SPDX-License-Identifier: GPL-3.0-or-later
class_name LookPanel
extends Control
## The sliders of the shelf shown, at the right of the games screen, the games behind them following each: how big their
## models are and how much room they leave ([ShelfLook]); on a shelf with Android apps, what their tiles are made of too
## ([TileFinish]). Left and right move a slider, up and down go from one to the next, B closes the panel.

## A slider moved: the row follows it.
signal moved
signal closed

const _RESET := "reset"
## The names of the finish's sliders, in their order.
const _NAMES: Dictionary[StringName, String] = {
	&"hue": "Hue", &"colour": "Colour", &"brightness": "Brightness", &"gloss": "Glossiness", &"metal": "Metal",
	&"varnish": "Varnish", &"glow": "Glow", &"thickness": "Thickness", &"icon_size": "Icon size", &"icon_gloss": "Icon glossiness",
	&"icon_varnish": "Icon varnish",
}
const _DEGREES: Array[StringName] = [&"hue"]
## A direction held repeats its step, in seconds: after the first wait, then at each beat.
const _REPEAT_AFTER_S := 0.38
const _REPEAT_S := 0.05

var _look: ShelfLook
var _finish: TileFinish
## The sliders by what they move, those of a preset moved with it.
var _sliders: Dictionary[StringName, SliderRow] = {}
var _way := HeldDirection.new({&"ui_left": -1, &"ui_right": 1})
var _until_repeat := 0.0

@onready var _title: Label = %LookTitle
@onready var _rows: VBoxContainer = %LookRows


func _ready() -> void:
	hide()
	set_process(false)


func _input(event: InputEvent) -> void:
	# Read hidden too, so that a release is never missed.
	var pushed := _way.update(event) and _way.held
	set_process(_way.held and is_visible_in_tree())
	if not is_visible_in_tree() or not (event.is_action(&"ui_left") or event.is_action(&"ui_right")):
		return
	get_viewport().set_input_as_handled()
	if pushed:
		_until_repeat = _REPEAT_AFTER_S
		_push()


func _process(delta: float) -> void:
	_until_repeat -= delta
	if _until_repeat <= 0.0:
		_until_repeat = _REPEAT_S
		_push()


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and (event.is_action_pressed(&"screen_back") or event.is_action_pressed(&"open_look")):
		get_viewport().set_input_as_handled()
		Sounds.play(SoundEffects.Cue.BACK)
		hide()
		closed.emit()


## Opens on [param look], the shelf named [param named]'s, and on [param finish] when apps stand on it (none otherwise).
func open(named: String, look: ShelfLook, finish: TileFinish) -> void:
	_look = look
	_finish = finish
	_title.text = named
	_fill()
	show()
	(_rows.get_child(0) as Control).grab_focus()


func _fill() -> void:
	for row in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	_sliders.clear()
	_slide(&"size", tr("Size"), ShelfLook.SIZE, "%", _look.size * 100.0, func(value: float) -> void: _look.size = value / 100.0)
	_slide(&"spacing", tr("Spacing"), ShelfLook.SPACING, "%", _look.spacing * 100.0,
		func(value: float) -> void: _look.spacing = value / 100.0)
	if _finish:
		_fill_finish()
	var reset := ShaderRow.new(_RESET, tr("Put everything back"), SliderRow.SIZE.x)
	reset.pressed.connect(_put_back)
	_rows.add_child(reset)
	for row: Control in _rows.get_children():
		row.focus_neighbor_left = ^"."
		row.focus_neighbor_right = ^"."
	(_rows.get_child(0) as Control).focus_neighbor_top = ^"."
	reset.focus_neighbor_bottom = ^"."


func _fill_finish() -> void:
	var presets := PackedStringArray(["Your own"])
	presets.append_array(PackedStringArray(TileFinish.PRESETS.keys()))
	var made_of := _slide(&"preset", tr("Material"), Vector4(0.0, presets.size() - 1.0, 1.0, 0.0), "", 0.0,
		func(value: float) -> void: _use_preset(roundi(value) - 1), presets)
	made_of.stand(TileFinish.PRESETS.keys().find(_finish.preset()) + 1)
	for key in _NAMES:
		_slide(key, tr(_NAMES[key]), TileFinish.RANGES[key], "°" if key in _DEGREES else "%", _finish.values[key],
			func(value: float) -> void:
				_finish.values[key] = value
				made_of.stand(TileFinish.PRESETS.keys().find(_finish.preset()) + 1))


func _slide(key: StringName, named: String, along: Vector4, unit: String, at: float, takes: Callable,
		names := PackedStringArray()) -> SliderRow:
	var row := SliderRow.new(named, GlslSource.Knob.along(along, unit), at, names)
	row.name = String(key).to_pascal_case()
	row.moved.connect(func(value: float) -> void:
		takes.call(value)
		moved.emit())
	_rows.add_child(row)
	_sliders[key] = row
	return row


## The tile made of the preset at [param at]; at none of them, it stays as it is.
func _use_preset(at: int) -> void:
	if at < 0:
		return
	var preset: String = TileFinish.PRESETS.keys()[at]
	_finish.use_preset(preset)
	for key in TileFinish.PRESET_KEYS:
		_sliders[key].stand(_finish.values[key])


func _put_back() -> void:
	Sounds.play(SoundEffects.Cue.SELECT)
	_look.reset()
	if _finish:
		_finish.reset()
	_fill()
	(_rows.get_child(-1) as Control).grab_focus()
	moved.emit()


func _push() -> void:
	var row := get_viewport().gui_get_focus_owner() as SliderRow
	if row and _rows.is_ancestor_of(row):
		row.push(_way.direction)
