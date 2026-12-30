# SPDX-License-Identifier: GPL-3.0-or-later
class_name FoldersScreen
extends Page
## The player's folders ([GameFolders]) as tiles, from the consoles screen: every app of the device first, then each
## folder, showing the first games it holds, then a new one. Opened for a game of the games screen, it shows the folders
## alone, those holding it ticked: A puts it in one or takes it out. A new folder's name is typed first. It answers what
## is asked ([Asked]), or nothing when B goes back.

## The folders changed.
signal changed

enum What { OPEN, GAMES, APPS }
enum Step { GRID, NAME }

const _APPS := "apps"
const _NEW := "new"

## The picture of a game ([code](game) -> TileGrid.Picture[/code]).
var picture_of := func(game: AndroidServices.Game) -> TileGrid.Picture: return TileGrid.Picture.new("", game.title)
var _step := Step.GRID
var _shown: Shown

@onready var _title: StudioLabel = %Title
@onready var _note: Label = %Note
@onready var _grid: TileGrid = %Grid
@onready var _hints: Control = %Hints
@onready var _use: ButtonHint = %Use
@onready var _edit: ButtonHint = %Edit
@onready var _naming: NameEditor = %Naming


func _ready() -> void:
	_naming.submitted.connect(_submit)
	_grid.moved.connect(_show_hints)
	_grid.tapped.connect(_press)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or holds_presses():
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
	return {&"ui_accept": _press, &"open_properties": _change, &"screen_back": _leave, &"previous_letter": _grid.turn_page.bind(-1),
		&"next_letter": _grid.turn_page.bind(1)}


## Opened for a [Shown].
func _open(request: Variant) -> void:
	_shown = request
	_show_grid()


func _show_grid() -> void:
	_step = Step.GRID
	_naming.hide()
	_grid.show()
	_hints.show()
	_title.text = tr("Put in a folder") if _shown.game else tr("Folders and apps")
	_note.text = _shown.game.title if _shown.game else tr("A folder holds games of any console, and apps")
	var tiles: Array[TileGrid.Tile] = []
	if not _shown.game:
		var apps := TileGrid.Tile.new()
		apps.id = _APPS
		apps.title = tr("All apps")
		apps.note = tr("On this device")
		apps.symbol = TileGrid.ALL
		tiles.append(apps)
	var at := 0
	for folder in _shown.folders.folders:
		if folder.id == _shown.at:
			at = tiles.size()
		tiles.append(_tile_of(folder))
	if _shown.folders.folders.size() < GameFolders.MOST:
		var fresh := TileGrid.Tile.new()
		fresh.id = _NEW
		fresh.title = tr("New folder")
		fresh.symbol = "+"
		tiles.append(fresh)
	_grid.show_tiles(tiles, at)
	_grid.grab_focus()
	_show_hints()


func _tile_of(folder: GameFolder) -> TileGrid.Tile:
	var tile := TileGrid.Tile.new()
	tile.id = str(folder.id)
	tile.title = folder.name
	var games := folder.shown(_shown.library)
	tile.note = tr_n("{count} item", "{count} items", games.size()).format({"count": games.size()})
	tile.marked = _shown.game != null and folder.holds(_shown.game.id)
	for game: AndroidServices.Game in games.slice(0, 4):
		var picture: TileGrid.Picture = picture_of.call(game)
		tile.inside.append(picture)
	if games.is_empty():
		tile.symbol = "–"
	return tile


func _show_hints() -> void:
	var tile := _grid.current()
	var folder := tile != null and tile.id not in [_APPS, _NEW]
	_edit.visible = folder and _shown.game == null
	_use.text = "Open" if not _shown.game or not folder else "Take out" if tile.marked else "Put in"


func _press() -> void:
	var tile := _grid.current()
	if tile == null or holds_presses():
		return
	if tile.id == _NEW:
		Sounds.play(SoundEffects.Cue.OPEN)
		_ask_name()
		return
	if tile.id == _APPS:
		Sounds.play(SoundEffects.Cue.SELECT)
		done.emit(Asked.new(What.APPS, null))
		return
	var folder := _shown.folders.find(tile.id.to_int())
	_shown.at = folder.id
	if _shown.game:
		Sounds.play(SoundEffects.Cue.TOGGLE if folder.toggle(_shown.game.id) else SoundEffects.Cue.UNTOGGLE)
		changed.emit()
		_show_grid()
		return
	Sounds.play(SoundEffects.Cue.SELECT)
	# With nothing to show, its games are chosen first.
	done.emit(Asked.new(What.GAMES if folder.shown(_shown.library).is_empty() else What.OPEN, folder))


## X on a folder: its name and what it holds.
func _change() -> void:
	var tile := _grid.current()
	if tile == null or _shown.game or tile.id in [_APPS, _NEW]:
		return
	Sounds.play(SoundEffects.Cue.OPEN)
	done.emit(Asked.new(What.GAMES, _shown.folders.find(tile.id.to_int())))


func _ask_name() -> void:
	_step = Step.NAME
	_title.text = tr("New folder")
	_note.text = tr("Its name")
	_grid.hide()
	_hints.hide()
	_naming.open("", tr("New folder"))
	_naming.show()
	_naming.focus_keys()


func _submit() -> void:
	Sounds.play(SoundEffects.Cue.SELECT)
	var typed := _naming.typed().strip_edges()
	var folder := _shown.folders.add(typed if typed else tr("New folder"))
	_shown.at = folder.id
	if _shown.game:
		folder.toggle(_shown.game.id)
	changed.emit()
	if _shown.game:
		_show_grid()
	else:
		_naming.hide()
		done.emit(Asked.new(What.GAMES, folder))


func _leave() -> void:
	Sounds.play(SoundEffects.Cue.BACK)
	done.emit(null)


## What the page opens on: the folders and the library they name games of, the cursor on the folder [member at] when it
## is one, and the game to put in some; none to open them.
class Shown:
	extends RefCounted

	var folders: GameFolders
	var library: AndroidServices.Library
	var at := 0
	var game: AndroidServices.Game

	func _init(all: GameFolders, of: AndroidServices.Library, cursor := 0, put: AndroidServices.Game = null) -> void:
		folders = all
		library = of
		at = cursor
		game = put


## What is asked: a folder opened, its games and its name changed, or the device's apps.
class Asked:
	extends RefCounted

	var what: What
	var folder: GameFolder

	func _init(asks: What, of: GameFolder) -> void:
		what = asks
		folder = of
