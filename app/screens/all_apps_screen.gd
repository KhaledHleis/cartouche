# SPDX-License-Identifier: GPL-3.0-or-later
class_name AllAppsScreen
extends Page
## Every app of the device the home screen opens, games or not, as tiles by their name: A or a tap opens one, on top of
## Cartouche, which stands there still once the app is left. X puts it on the Android console, or takes it off, when that
## console is on the ring; what is changed is kept as B leaves the page.

var android: AndroidServices = Android
## Whether the Android console is on the ring.
var on_ring := false
## The library with the console's apps as the page left them, with its labels; none while it changed nothing.
var kept: AndroidServices.LibraryAnswer
var _stored: Array[String] = []
var _chosen: Array[String] = []
var _listed := false
## Counts the lists asked for: only the last one's answer is shown.
var _asked := 0

@onready var _note: Label = %Note
@onready var _grid: TileGrid = %Grid
@onready var _put: ButtonHint = %Put
@onready var _use: ButtonHint = %Use


func _ready() -> void:
	_grid.moved.connect(_show_hints)
	_grid.tapped.connect(_press)
	_grid.gel = ConsoleManifest.gel_of(AppsScreen.PLATFORM)


# An app may have been installed or removed meanwhile.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and is_visible_in_tree() and phase == Phase.LIVE:
		_read()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or holds_presses():
		return
	var presses: Dictionary[StringName, Callable] = {&"ui_accept": _press, &"open_properties": _toggle, &"screen_back": _leave,
		&"previous_letter": _grid.turn_page.bind(-1), &"next_letter": _grid.turn_page.bind(1)}
	for action in presses:
		if event.is_action_pressed(action):
			get_viewport().set_input_as_handled()
			presses[action].call()
			return


func _open(_request: Variant) -> void:
	kept = null
	_listed = false
	_grid.show_tiles([])
	_grid.grab_focus()
	_note.text = tr("Reading the apps…")
	_read()


func _read() -> void:
	_asked += 1
	var asked := _asked
	var answer := await android.installed_apps()
	if asked != _asked:
		return
	if not answer.ok:
		Diagnostics.trace("apps", "not listed (%s): %s" % [answer.code, answer.detail])
		_note.text = tr("The apps could not be read.")
		return
	var here := answer.apps.filter(func(app: AndroidServices.InstalledApp) -> bool: return app.installed)
	if not _listed:
		_stored.clear()
		for app in answer.apps:
			if app.chosen:
				_stored.append(app.component)
		_chosen = _stored.duplicate()
	_listed = true
	var tiles: Array[TileGrid.Tile] = []
	for app: AndroidServices.InstalledApp in here:
		var tile := TileGrid.Tile.new()
		tile.id = app.component
		tile.title = app.name
		tile.picture = TileGrid.Picture.new(app.icon, app.name, _grid.gel)
		tile.marked = on_ring and app.component in _chosen
		tiles.append(tile)
	_grid.show_tiles(tiles, _grid.index)
	_note.text = tr_n("{count} app on the device", "{count} apps on the device", tiles.size()).format({"count": tiles.size()})


func _show_hints() -> void:
	var tile := _grid.current()
	_use.visible = tile != null
	_put.visible = tile != null and on_ring
	if tile:
		_put.text = "Take off the console" if tile.marked else "Put on the console"


func _press() -> void:
	var tile := _grid.current()
	if tile == null or holds_presses():
		return
	Sounds.play(SoundEffects.Cue.LAUNCH)
	Diagnostics.trace("apps", "opening %s" % tile.id)
	var answer := await android.open_app(tile.id)
	if not answer.ok:
		Diagnostics.trace("apps", "%s not opened (%s): %s" % [tile.id, answer.code, answer.detail])
		Sounds.play(SoundEffects.Cue.ERROR)
		_note.text = tr("This app is no longer installed.") if answer.code == AndroidServices.Result.NOT_INSTALLED \
			else tr("The app could not be opened.")


func _toggle() -> void:
	var tile := _grid.current()
	if tile == null or not on_ring:
		return
	tile.marked = not tile.marked
	Sounds.play(SoundEffects.Cue.TOGGLE if tile.marked else SoundEffects.Cue.UNTOGGLE)
	if tile.marked:
		_chosen.append(tile.id)
	else:
		_chosen.erase(tile.id)
	_grid.refresh()
	_show_hints()


func _leave() -> void:
	Sounds.play(SoundEffects.Cue.BACK)
	_asked += 1
	var chosen := _chosen.duplicate()
	chosen.sort()
	var stored := _stored.duplicate()
	stored.sort()
	if _listed and chosen != stored:
		var answers: Array[AndroidServices.LibraryAnswer] = []
		await busy_while(func() -> void: answers.append(await android.choose_apps(PackedStringArray(_chosen))))
		if not answers[0].ok:
			Diagnostics.trace("apps", "not kept (%s): %s" % [answers[0].code, answers[0].detail])
			# Pressed again, B leaves with nothing changed.
			_stored = _chosen.duplicate()
			_note.text = tr("The console could not be saved.")
			return
		kept = answers[0]
	done.emit(null)
