# SPDX-License-Identifier: GPL-3.0-or-later
class_name SliderRow
extends Control
## One slider of a page of them ([ShaderTuneScreen], [LookPanel]): its name, a track filled up to where it stands, its value.
## Left and right move it a step ([method push]); a finger on the track puts it where it is.

signal moved(value: float)

const SIZE := Vector2(600.0, 58.0)
## At most this many presses from one end to the other.
const _PRESSES := 50.0
const _PAD := 22.0
const _NAME_PX := 23.0
const _VALUE_PX := 20.0
const _TRACK := Rect2(292.0, 26.0, 170.0, 6.0)
const _KNOB := 9.0

## Its name, already in the player's language; a shader's own slider has no other than its author's.
var label := ""
var knob: GlslSource.Knob
var value := 0.0
## Named values instead of numbers, by place: the slider goes round them.
var names := PackedStringArray()

var _dragging := false


func _init(named: String, along: GlslSource.Knob, stands_at: float, values := PackedStringArray()) -> void:
	label = named
	knob = along
	value = stands_at
	names = values
	custom_minimum_size = SIZE
	focus_mode = FOCUS_ALL
	mouse_filter = MOUSE_FILTER_PASS


func _notification(what: int) -> void:
	if what == NOTIFICATION_FOCUS_ENTER or what == NOTIFICATION_FOCUS_EXIT or what == NOTIFICATION_THEME_CHANGED:
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click and click.button_index == MOUSE_BUTTON_LEFT:
		_dragging = click.pressed and click.position.x >= _TRACK.position.x - 2.0 * _KNOB
		if click.pressed:
			grab_focus()
	var motion := event as InputEventMouseMotion
	if _dragging and (click or motion):
		accept_event()
		var at := click.position.x if click else motion.position.x
		_go(lerpf(knob.low, knob.high, clampf((at - _TRACK.position.x) / _TRACK.size.x, 0.0, 1.0)))


## Moves it [param way] (-1 or 1), a step.
func push(way: int) -> void:
	if names:
		_go(posmod(roundi(value) + way, names.size()))
		return
	# A fine slider takes several of its steps at once.
	var steps := maxf(1.0, roundf((knob.high - knob.low) / _PRESSES / knob.step))
	_go(value + way * steps * knob.step)


## Stands it at [param at], told to nobody: what it moves was changed elsewhere.
func stand(at: float) -> void:
	value = at
	queue_redraw()


## What it stands at, as shown.
func written() -> String:
	return tr(names[roundi(value)]) if names else knob.written(value)


func _go(to: float) -> void:
	to = knob.held(to)
	if not is_equal_approx(to, value):
		value = to
		queue_redraw()
		moved.emit(value)


func _draw() -> void:
	var box := Rect2(Vector2.ZERO, size)
	draw_style_box(get_theme_stylebox(&"normal", &"Field"), box)
	if has_focus():
		draw_style_box(get_theme_stylebox(&"focus", &"Field"), box)
	var middle := size.y / 2.0
	var ink := Backdrop.palette.ink
	var said := StudioText.new(label, StudioTokens.Face.JAKARTA_800, _NAME_PX)
	said.fit(_TRACK.position.x - 2.0 * _PAD)
	said.draw(self, Vector2(_PAD, middle - said.height / 2.0), ink)
	var shown := StudioText.new(written(), StudioTokens.Face.JAKARTA_700, _VALUE_PX)
	if names:
		shown.fit(size.x - _TRACK.position.x - 4.0 * _PAD)
		var centre := (_TRACK.position.x + size.x - _PAD) / 2.0
		shown.draw(self, Vector2(centre - shown.width / 2.0, middle - shown.height / 2.0), ink)
		for way: int in [-1, 1]:
			var at := centre + way * ((size.x - _PAD - _TRACK.position.x) / 2.0 - 8.0)
			FormPaint.chevron(self, Vector2(at, middle), Vector2(-way * 6.0, 0.0), Vector2(0.0, 7.0), ink, 3.0)
		return
	shown.fit(size.x - _TRACK.end.x - 1.5 * _PAD)
	shown.draw(self, Vector2(size.x - _PAD - shown.width, middle - shown.height / 2.0), ink)
	var along := (value - knob.low) / (knob.high - knob.low)
	var from := Vector2(_TRACK.position.x, middle)
	var stands := from + Vector2(_TRACK.size.x * along, 0.0)
	draw_line(from, from + Vector2(_TRACK.size.x, 0.0), Color(ink, 0.22), _TRACK.size.y)
	draw_line(from, stands, ink, _TRACK.size.y)
	draw_circle(stands, _KNOB, ink, true, -1.0, true)
