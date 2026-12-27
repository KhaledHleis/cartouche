# SPDX-License-Identifier: GPL-3.0-or-later
class_name ShaderListScreen
extends Page
## A list of shaders to pick from: the player's own with the ways to bring one in, or shader.gallery's ([Offer]). It
## answers the [member ShaderRow.id] picked, empty when B goes back. Left and right jump [constant _JUMP] lines.

const _JUMP := 8

var _way := HeldDirection.new({&"ui_left": -1, &"ui_right": 1})

@onready var _title: Label = %Title
@onready var _note: Label = %Note
@onready var _rows: VBoxContainer = %Rows


func _ready() -> void:
	add_to_group(SoundEffects.MOVES)


## Left and right are taken before the focus looks for a neighbour.
func _input(event: InputEvent) -> void:
	# A stick sends a stream of events while it is held: only its push jumps, and a key's repeats.
	var pushed := _way.update(event) and _way.held
	if not is_visible_in_tree() or holds_presses() or not (event.is_action(&"ui_left") or event.is_action(&"ui_right")):
		return
	get_viewport().set_input_as_handled()
	if pushed or event.is_echo():
		var focused := get_viewport().gui_get_focus_owner()
		var to := focused.get_index() + _way.direction * _JUMP
		(_rows.get_child(clampi(to, 0, _rows.get_child_count() - 1)) as Control).grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed(&"screen_back"):
		get_viewport().set_input_as_handled()
		Sounds.play(SoundEffects.Cue.BACK)
		done.emit("")


## The line under the title: what goes on, or why nothing came.
func say(note: String) -> void:
	_note.text = note


func _open(request: Variant) -> void:
	var offer: Offer = request
	_title.text = offer.title
	say(offer.note)
	for row in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	for row in offer.rows:
		row.name = "Row%d" % _rows.get_child_count()
		row.pressed.connect(func() -> void:
			Sounds.play(SoundEffects.Cue.SELECT)
			done.emit(row.id))
		_rows.add_child(row)
	# Up and down stop at the ends.
	offer.rows[0].focus_neighbor_top = ^"."
	offer.rows[-1].focus_neighbor_bottom = ^"."
	var focused := offer.rows[0]
	for row in offer.rows:
		if row.id == offer.focus:
			focused = row
	focused.grab_focus()


## What the page is opened for: its title and its note, its lines, and the id of the one to start on.
class Offer:
	extends RefCounted

	var title: String
	var note: String
	var rows: Array[ShaderRow]
	var focus: String

	func _init(titled: String, noted: String, offered: Array[ShaderRow], starts_on := "") -> void:
		title = titled
		note = noted
		rows = offered
		focus = starts_on
