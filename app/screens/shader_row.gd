# SPDX-License-Identifier: GPL-3.0-or-later
class_name ShaderRow
extends Button
## One line of the pages of the player's own shaders: what it is, a value at its right or a tick on the one in use. A or
## a tap asks for it. The line draws its own text; the button's [member text] holds it, for the screen readers.

const _PAD := 28.0
const _TEXT_PX := 26.0
const _VALUE_PX := 22.0
const _TICK := 40.0

## What it asks for.
var id := ""
## Written at its right, already in the player's language.
var value := "":
	set(shown):
		value = shown
		queue_redraw()
var ticked := false


func _init(asks_for := "", said := "", width := 760.0) -> void:
	id = asks_for
	text = said
	FormPaint.plain(self)
	clip_text = true
	custom_minimum_size = Vector2(width, 64.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_FOCUS_ENTER or what == NOTIFICATION_FOCUS_EXIT or what == NOTIFICATION_THEME_CHANGED:
		queue_redraw()


func _draw() -> void:
	var box := Rect2(Vector2.ZERO, size)
	draw_style_box(ThemeDB.get_project_theme().get_stylebox(&"normal", &"Field"), box)
	if has_focus():
		draw_style_box(ThemeDB.get_project_theme().get_stylebox(&"focus", &"Field"), box)
	var middle := size.y / 2.0
	var room := size.x - 2.0 * _PAD - (_TICK if ticked else 0.0)
	if value:
		var shown := StudioText.new(value, StudioTokens.Face.JAKARTA_700, _VALUE_PX)
		shown.fit(room * 0.5)
		shown.draw(self, Vector2(size.x - _PAD - shown.width, middle - shown.height / 2.0), Backdrop.palette.mute)
		room -= shown.width + _PAD
	var said := StudioText.new(text, StudioTokens.Face.JAKARTA_800, _TEXT_PX)
	said.fit(room)
	said.draw(self, Vector2(_PAD, middle - said.height / 2.0), Backdrop.palette.ink)
	if ticked:
		var at := Vector2(size.x - _PAD - 20.0, middle)
		draw_polyline([at, at + Vector2(7.0, 7.0), at + Vector2(20.0, -8.0)], Backdrop.palette.ink, 3.5, true)
