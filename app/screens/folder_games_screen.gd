# SPDX-License-Identifier: GPL-3.0-or-later
class_name FolderGamesScreen
extends Page
## What one folder holds ([GameFolder]): every game and app of the library as a tile, those in it ticked. A puts one in or
## takes it out; L2 and R2 show one console's alone, or all again; Y changes the folder's name, R3 pressed twice deletes
## it, never the games. It answers whether to delete it.

## The folder changed.
signal changed

enum Step { GRID, NAME }

## The picture of a game ([code](game) -> TileGrid.Picture[/code]).
var picture_of := func(game: AndroidServices.Game) -> TileGrid.Picture: return TileGrid.Picture.new("", game.title)
var library: AndroidServices.Library
var _folder: GameFolder
var _step := Step.GRID
## The console shown alone, as its place in the library's shelves; -1 for all of them.
var _console := -1
## R3 was pressed once: once more deletes the folder.
var _sure := false
var _triggers := HeldDirection.new({&"console_previous": -1, &"console_next": 1})
var _names: Dictionary[String, String] = {}

@onready var _title: StudioLabel = %Title
@onready var _note: Label = %Note
@onready var _grid: TileGrid = %Grid
@onready var _hints: Control = %Hints
@onready var _use: ButtonHint = %Use
@onready var _naming: NameEditor = %Naming


func _ready() -> void:
	_naming.submitted.connect(_submit)
	_grid.moved.connect(_show_hints)
	_grid.tapped.connect(_press)


func _unhandled_input(event: InputEvent) -> void:
	# Read hidden too, so that a release is never missed.
	var switched := _triggers.update(event) and _triggers.held
	if not is_visible_in_tree() or holds_presses():
		return
	if switched and _step == Step.GRID:
		get_viewport().set_input_as_handled()
		_switch(_triggers.direction)
		return
	var presses := _presses()
	for action in presses:
		if event.is_action_pressed(action):
			get_viewport().set_input_as_handled()
			presses[action].call()
			return


func _presses() -> Dictionary[StringName, Callable]:
	if _step == Step.NAME:
		return {&"open_properties": _naming.erase, &"open_settings": _naming.space, &"form_submit": _submit,
			&"previous_letter": _naming.move_caret.bind(-1), &"next_letter": _naming.move_caret.bind(1), &"screen_back": _show_grid}
	return {&"ui_accept": _press, &"open_settings": _ask_name, &"box_close_up": _delete, &"screen_back": _leave,
		&"previous_letter": _grid.turn_page.bind(-1), &"next_letter": _grid.turn_page.bind(1)}


## Opened for a [GameFolder].
func _open(request: Variant) -> void:
	_folder = request
	_console = -1
	_names.clear()
	for platform in Android.catalog.platforms:
		_names[platform.id] = platform.name
	_grid.index = 0
	_fill()
	_show_grid()


func _fill() -> void:
	var tiles: Array[TileGrid.Tile] = []
	for at in library.shelves.size():
		if _console >= 0 and at != _console:
			continue
		var shelf := library.shelves[at]
		for game in shelf.games:
			var tile := TileGrid.Tile.new()
			tile.id = game.id
			tile.title = game.title
			tile.note = _names.get(shelf.platform_id, "")
			tile.picture = picture_of.call(game)
			tile.marked = _folder.holds(game.id)
			tiles.append(tile)
	_grid.show_tiles(tiles)


func _show_grid() -> void:
	_step = Step.GRID
	_sure = false
	_naming.hide()
	_grid.show()
	_hints.show()
	_title.text = _folder.name
	_tell()
	_grid.grab_focus()
	_show_hints()


func _tell() -> void:
	var count := _folder.shown(library).size()
	var of: String = tr("All consoles") if _console < 0 else _names.get(library.shelves[_console].platform_id, "")
	_note.text = "%s · %s" % [of, tr_n("{count} item in the folder", "{count} items in the folder", count).format({"count": count})]


func _show_hints() -> void:
	var tile := _grid.current()
	_use.visible = tile != null
	if tile:
		_use.text = "Take out" if tile.marked else "Put in"
	if _sure:
		_sure = false
		_tell()


func _press() -> void:
	var tile := _grid.current()
	if tile == null:
		return
	tile.marked = _folder.toggle(tile.id)
	Sounds.play(SoundEffects.Cue.TOGGLE if tile.marked else SoundEffects.Cue.UNTOGGLE)
	changed.emit()
	_grid.refresh()
	_show_hints()
	_tell()


## The games of the console before or after, all of them between the last and the first.
func _switch(way: int) -> void:
	Sounds.play(SoundEffects.Cue.MOVE)
	_console = posmod(_console + 1 + way, library.shelves.size() + 1) - 1
	_fill()
	_tell()


func _ask_name() -> void:
	Sounds.play(SoundEffects.Cue.OPEN)
	_step = Step.NAME
	_note.text = tr("Its name")
	_grid.hide()
	_hints.hide()
	_naming.open(_folder.name, _folder.name)
	_naming.show()
	_naming.focus_keys()


func _submit() -> void:
	Sounds.play(SoundEffects.Cue.SELECT)
	var typed := _naming.typed().strip_edges().left(GameFolders.LONGEST_NAME)
	if typed:
		_folder.name = typed
		changed.emit()
	_show_grid()


func _delete() -> void:
	Sounds.play(SoundEffects.Cue.REMOVE)
	if _sure:
		done.emit(true)
		return
	_sure = true
	_note.text = tr("Press again to delete the folder: its games stay in their consoles")


func _leave() -> void:
	Sounds.play(SoundEffects.Cue.BACK)
	done.emit(false)
