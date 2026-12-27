# SPDX-License-Identifier: GPL-3.0-or-later
class_name ShaderTuneScreen
extends Page
## The sliders of the player's shader shown now ([OwnShader]), at the right of the screen, the shader itself behind them
## following each. Under its author's sliders come its colours, its pace and its strength, the same for every shader;
## then what to do with it. It answers what was asked: [constant VARIATION], [constant REMOVE], or nothing when B goes
## back. What is moved stays moved.

## A slider moved.
signal moved

const VARIATION := &"variation"
const REMOVE := &"remove"
const _RESET := "reset"
## A direction held repeats its step, in seconds: after the first wait, then at each beat.
const _REPEAT_AFTER_S := 0.38
const _REPEAT_S := 0.05

var _shader: OwnShader
var _way := HeldDirection.new({&"ui_left": -1, &"ui_right": 1})
var _until_repeat := 0.0
## The line removing the shader was pressed once: once more removes it.
var _sure := false

@onready var _title: Label = %Title
@onready var _note: Label = %Note
@onready var _rows: VBoxContainer = %Rows


func _ready() -> void:
	add_to_group(SoundEffects.MOVES)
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
	if is_visible_in_tree() and event.is_action_pressed(&"screen_back"):
		get_viewport().set_input_as_handled()
		Sounds.play(SoundEffects.Cue.BACK)
		done.emit(&"")


## Opens on the [OwnShader] [param request].
func _open(request: Variant) -> void:
	_shader = request
	_title.text = _shader.name
	var author: Variant = _shader.about.get("author", "")
	_note.text = str(author).left(60)
	_fill()
	(_rows.get_child(0) as Control).grab_focus()


func _fill() -> void:
	for row in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	_sure = false
	for knob in _shader.glsl().knobs:
		_slide(knob.label, knob, _shader.value_of(knob), func(value: float) -> void: _shader.values[knob.uniform] = value)
	var colours := OwnShader.COLOURS.keys()
	_slide(tr("Colours"), _along(Vector4(0.0, colours.size() - 1.0, 1.0, 0.0)), colours.find(_shader.colour),
		func(value: float) -> void: _shader.colour = colours[roundi(value)], PackedStringArray(OwnShader.COLOURS.values()))
	if Backdrop.veil:
		_slide(tr("Speed"), _along(OwnShader.PACE), _shader.pace, func(value: float) -> void: _shader.pace = value)
	_slide(tr("Strength"), _along(OwnShader.STRENGTH), _shader.strength, func(value: float) -> void: _shader.strength = value)
	_act(VARIATION, tr("Save as a variation"))
	_act(_RESET, tr("Put everything back"))
	_act(REMOVE, tr("Remove this shader"))
	for row: Control in _rows.get_children():
		row.focus_neighbor_left = ^"."
		row.focus_neighbor_right = ^"."
	(_rows.get_child(0) as Control).focus_neighbor_top = ^"."
	(_rows.get_child(-1) as Control).focus_neighbor_bottom = ^"."


func _slide(named: String, knob: GlslSource.Knob, stands_at: float, takes: Callable, names := PackedStringArray()) -> void:
	var row := SliderRow.new(named, knob, stands_at, names)
	row.name = "Slider%d" % _rows.get_child_count()
	row.moved.connect(func(value: float) -> void:
		takes.call(value)
		Cyclorama.draw_own()
		moved.emit())
	_rows.add_child(row)


func _act(asks_for: String, said: String) -> void:
	var row := ShaderRow.new(asks_for, said, SliderRow.SIZE.x)
	row.name = asks_for.capitalize()
	row.pressed.connect(_on_asked.bind(row))
	_rows.add_child(row)


func _on_asked(row: ShaderRow) -> void:
	Sounds.play(SoundEffects.Cue.SELECT)
	if row.id == _RESET:
		_shader.reset()
		Cyclorama.draw_own()
		moved.emit()
		_fill()
		(_rows.get_node("Reset") as Control).grab_focus()
	elif row.id == String(REMOVE) and not _sure:
		_sure = true
		row.text = tr("Press again to remove it")
		row.queue_redraw()
	else:
		done.emit(StringName(row.id))


func _push() -> void:
	var row := get_viewport().gui_get_focus_owner() as SliderRow
	if row and phase == Phase.LIVE:
		row.push(_way.direction)


static func _along(range_of: Vector4) -> GlslSource.Knob:
	var knob := GlslSource.Knob.new()
	knob.low = range_of.x
	knob.high = range_of.y
	knob.step = range_of.z
	knob.start = range_of.w
	return knob
