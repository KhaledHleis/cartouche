# SPDX-License-Identifier: GPL-3.0-or-later
class_name WallRow
extends Control
## One setting of the wall ([constant ShaderWall.SETTINGS]) on its page: its name, and its value between two chevrons.
## Left and right go to the value before and after, round the ends; so does a finger on either half of the value, and A
## goes to the one after. Focusable; the focus is a ring.

## The value moved to.
signal stepped(key: StringName, value: StringName)

const _PAD := 28.0
const _NAME_PX := 28.0
const _VALUE_PX := 26.0
## The value's part of the row, chevrons included.
const _VALUE_WIDTH := 330.0
const _CHEVRON := Vector2(7.0, 8.0)

## The setting's key, and its name on screen (a msgid).
@export var key := &""
@export var label := ""

var value := &"":
	set(shown):
		value = shown
		queue_redraw()


func _ready() -> void:
	focus_mode = FOCUS_ALL
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	FocusScale.new().watch(self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if event.is_action_pressed(&"ui_accept"):
		accept_event()
		step(1)
	elif click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		grab_focus()
		if click.position.x >= size.x - _VALUE_WIDTH:
			step(-1 if click.position.x < size.x - _VALUE_WIDTH / 2.0 else 1)


## Goes to the value [param way] (-1 before, 1 after), round the ends.
func step(way: int) -> void:
	var values: Array = ShaderWall.SETTINGS[key].keys()
	value = values[posmod(values.find(value) + way, values.size())]
	stepped.emit(key, value)


func _draw() -> void:
	var box := Rect2(Vector2.ZERO, size)
	draw_style_box(get_theme_stylebox(&"normal", &"Field"), box)
	if has_focus():
		draw_style_box(get_theme_stylebox(&"focus", &"Field"), box)
	var middle := size.y / 2.0
	var named := StudioText.new(tr(label), StudioTokens.Face.JAKARTA_800, _NAME_PX)
	named.fit(size.x - _VALUE_WIDTH - _PAD)
	named.draw(self, Vector2(_PAD, middle - named.height / 2.0), Backdrop.palette.ink)
	var value_name: String = ShaderWall.SETTINGS[key][value]
	var shown := StudioText.new(tr(value_name), StudioTokens.Face.JAKARTA_700, _VALUE_PX)
	shown.fit(_VALUE_WIDTH - 2.0 * (_PAD + 3.0 * _CHEVRON.x))
	var centre := size.x - _VALUE_WIDTH / 2.0
	var ink := Backdrop.palette.ink if has_focus() else Backdrop.palette.mute
	shown.draw(self, Vector2(centre - shown.width / 2.0, middle - shown.height / 2.0), ink)
	for way: int in [-1, 1]:
		FormPaint.chevron(self, Vector2(centre + way * (_VALUE_WIDTH / 2.0 - _PAD), middle), Vector2(-way * _CHEVRON.x, 0.0),
			Vector2(0.0, _CHEVRON.y), ink, 3.5)
