# SPDX-License-Identifier: GPL-3.0-or-later
class_name WallScreen
extends Page
## "Which background?": a row for each setting of the wall ([WallRow]), over the wall itself, which shows each value as
## soon as it is gone to. The rows that would change nothing now are left out ([method ShaderWall.settings]). B goes back.

## The setting [param key] goes to [param value].
signal changed(key: StringName, value: StringName)

## Left or right on a row: a stick held sends a stream of events, only its push is a step.
var _way := HeldDirection.new({&"ui_left": -1, &"ui_right": 1})

@onready var _rows: VBoxContainer = %Rows


func _ready() -> void:
	add_to_group(SoundEffects.MOVES)
	for row: WallRow in _rows.get_children():
		row.stepped.connect(_on_stepped)


func _input(event: InputEvent) -> void:
	# Read hidden too, so that a release is never missed.
	var pushed := _way.update(event) and _way.held
	if not is_visible_in_tree() or not (event.is_action_pressed(&"ui_left", true) or event.is_action_pressed(&"ui_right", true)):
		return
	get_viewport().set_input_as_handled()
	var row := get_viewport().gui_get_focus_owner() as WallRow
	# A key held repeats its step.
	if row and (pushed or event.is_echo()):
		row.step(_way.direction)


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed(&"screen_back"):
		get_viewport().set_input_as_handled()
		Sounds.play(SoundEffects.Cue.BACK)
		done.emit(null)


## The rows as the wall shown has them.
func refresh() -> void:
	var shown := Backdrop.wall.settings(Backdrop.veil)
	for row: WallRow in _rows.get_children():
		row.value = Backdrop.wall.get(row.key)
		row.visible = row.key in shown
	var focused := get_viewport().gui_get_focus_owner()
	if is_visible_in_tree() and (focused == null or not is_ancestor_of(focused)):
		(_rows.get_child(0) as Control).grab_focus()


func _open(_request: Variant) -> void:
	refresh()
	(_rows.get_child(0) as Control).grab_focus()


func _on_stepped(key: StringName, value: StringName) -> void:
	Sounds.play(SoundEffects.Cue.SELECT)
	changed.emit(key, value)
	refresh()
