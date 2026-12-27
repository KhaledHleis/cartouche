# SPDX-License-Identifier: GPL-3.0-or-later
class_name AppsScreen
extends Page
## The apps of the Android console: its shortcuts, then every app of the device ([AppsList]). A puts an app on the
## console or takes it off, kept as B leaves the page; X makes a shortcut of it, an app launched with arguments of its
## own: its name is typed, then its arguments, written as `am start` takes them. A on a shortcut changes it, X takes it
## off. R3 asks to remove the console. It answers how it closed ([enum Outcome]), what it kept in [member kept].

enum Outcome { DONE, REMOVE }
enum Step { LIST, NAME, ARGUMENTS }

## The platform of the Android console, as `AppEntry.PLATFORM` names it.
const PLATFORM := "android"
## The source of the label an app has of its own, as the plugin names it.
const ICON := "app"

var android: AndroidServices = Android
## The library as the page last changed it, with the console's labels; none while it changed nothing.
var kept: AndroidServices.LibraryAnswer
var _step := Step.LIST
## The apps on the console as stored, and as the page has them now.
var _stored: Array[String] = []
var _chosen: Array[String] = []
## The shortcuts listed, by game id.
var _shortcuts: Array = []
## Whether the device's apps are listed.
var _listed := false
## The shortcut being written.
var _shortcut := AndroidServices.AppShortcut.new()
## The name of the app it opens.
var _app_name := ""
## Counts the lists asked for: only the last one's answer is shown.
var _asked := 0

@onready var _title: StudioLabel = %Title
@onready var _note: Label = %Note
@onready var _list: AppsList = %List
@onready var _hints: Control = %Hints
@onready var _use: ButtonHint = %Use
@onready var _shortcut_hint: ButtonHint = %Shortcut
@onready var _naming: NameEditor = %Naming
@onready var _arguments: NameEditor = %Arguments


func _ready() -> void:
	_arguments.arguments = true
	_naming.submitted.connect(_submit)
	_arguments.submitted.connect(_submit)
	_list.moved.connect(_show_hints)
	_list.tapped.connect(_press)
	_list.gel = ConsoleManifest.gel_of(PLATFORM)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or holds_presses():
		return
	var presses := _presses()
	for action in presses:
		if event.is_action_pressed(action):
			get_viewport().set_input_as_handled()
			presses[action].call()
			return


## What each press does on the step shown.
func _presses() -> Dictionary[StringName, Callable]:
	if _step == Step.LIST:
		return {&"ui_accept": _press, &"open_properties": _shortcut_or_remove, &"box_close_up": _ask_removal,
			&"previous_letter": _list.turn_page.bind(-1), &"next_letter": _list.turn_page.bind(1), &"screen_back": _leave}
	var editor := _naming if _step == Step.NAME else _arguments
	var presses: Dictionary[StringName, Callable] = {&"open_properties": editor.erase, &"open_settings": editor.space,
		&"form_submit": _submit, &"previous_letter": editor.move_caret.bind(-1), &"next_letter": editor.move_caret.bind(1),
		&"screen_back": _step_back}
	if _step == Step.ARGUMENTS:
		presses[&"box_close_up"] = _paste
	return presses


## Opened for the console's apps; for an [AddConsole.Kept], back from the confirmation of its removal as it was left.
func _open(request: Variant) -> void:
	if request is AddConsole.Kept:
		var back: AddConsole.Kept = request
		_show_list()
		if back.failed:
			_note.text = tr("The console could not be removed.")
		return
	kept = null
	_listed = false
	_list.show_lines([])
	_show_list()
	_note.text = tr("Reading the apps…")
	_read()


## The device's apps and the console's shortcuts, the cursor on the shortcut just made ([param made]), or where it was.
func _read(made := false) -> void:
	_asked += 1
	var asked := _asked
	var answer := await android.installed_apps()
	if asked != _asked:
		return
	if not answer.ok:
		Diagnostics.trace("apps", "not listed (%s): %s" % [answer.code, answer.detail])
		_note.text = tr("The apps could not be read.")
		return
	if not _listed:
		_stored.clear()
		for app in answer.apps:
			if app.chosen:
				_stored.append(app.component)
		_chosen = _stored.duplicate()
	_listed = true
	var known := _shortcuts
	_shortcuts = answer.shortcuts.map(func(shortcut: AndroidServices.AppShortcut) -> String: return shortcut.game_id)
	var lines := _lines_of(answer)
	var new_one := lines.find_custom(func(line: AppsList.Line) -> bool:
		return line.shortcut != null and line.shortcut.game_id not in known) if made else -1
	_list.show_lines(lines, new_one if new_one >= 0 else _list.index)
	Diagnostics.trace("apps", "%d apps, %d shortcuts" % [answer.apps.size(), answer.shortcuts.size()])
	if _step == Step.LIST:
		_tell_count()


func _lines_of(answer: AndroidServices.AppsAnswer) -> Array[AppsList.Line]:
	var lines: Array[AppsList.Line] = []
	var apps: Dictionary[String, AndroidServices.InstalledApp] = {}
	for app in answer.apps:
		apps[app.component] = app
	for shortcut in answer.shortcuts:
		var line := AppsList.Line.new()
		line.title = shortcut.name
		line.component = shortcut.component
		line.shortcut = shortcut
		var app: AndroidServices.InstalledApp = apps.get(shortcut.component)
		line.icon = app.icon if app else ""
		line.gone = app == null or not app.installed
		line.note = " · ".join([app.name if app else tr("Not installed"), shortcut.arguments].filter(
			func(part: String) -> bool: return not part.is_empty()))
		lines.append(line)
	for app in answer.apps:
		var line := AppsList.Line.new()
		line.title = app.name
		line.component = app.component
		line.icon = app.icon
		line.chosen = app.component in _chosen
		line.gone = not app.installed
		line.note = "" if app.installed else tr("Not installed")
		lines.append(line)
	return lines


func _show_list() -> void:
	_step = Step.LIST
	_title.text = tr("Android apps")
	_naming.hide()
	_arguments.hide()
	_list.show()
	_hints.show()
	_tell_count()
	_list.grab_focus()
	_show_hints()


func _tell_count() -> void:
	_note.text = tr_n("{count} app on the console", "{count} apps on the console", _chosen.size()).format({"count": _chosen.size()})


## What A and X do on the line with the cursor.
func _show_hints() -> void:
	var line := _list.current()
	_use.visible = line != null
	_shortcut_hint.visible = line != null
	if line:
		_use.text = "Edit" if line.shortcut else "Take off" if line.chosen else "Put on"
		_shortcut_hint.text = "Remove" if line.shortcut else "New shortcut"


func _press() -> void:
	var line := _list.current()
	if line == null or holds_presses():
		return
	if line.shortcut:
		_write(line.shortcut, line.title)
		return
	line.chosen = not line.chosen
	Sounds.play(SoundEffects.Cue.TOGGLE if line.chosen else SoundEffects.Cue.UNTOGGLE)
	if line.chosen:
		_chosen.append(line.component)
	else:
		_chosen.erase(line.component)
	_list.refresh()
	_tell_count()
	_show_hints()


## X: a shortcut of the app with the cursor, or the shortcut with the cursor taken off.
func _shortcut_or_remove() -> void:
	var line := _list.current()
	if line == null:
		return
	if line.shortcut:
		Sounds.play(SoundEffects.Cue.REMOVE)
		await _keep(android.remove_app.bind(line.shortcut.game_id), false)
		return
	if line.gone:
		return
	var shortcut := AndroidServices.AppShortcut.new()
	shortcut.component = line.component
	_write(shortcut, line.title)


## The name of [param shortcut] typed first, of the app [param app_name] for a new one.
func _write(shortcut: AndroidServices.AppShortcut, app_name: String) -> void:
	Sounds.play(SoundEffects.Cue.OPEN)
	_shortcut = shortcut
	_app_name = app_name
	_naming.open(shortcut.name, app_name)
	_arguments.open(shortcut.arguments, "")
	_ask_name()


func _ask_name() -> void:
	_step = Step.NAME
	_title.text = tr("Change the shortcut") if _shortcut.game_id else tr("New shortcut")
	_note.text = tr("Its name on the console")
	_list.hide()
	_hints.hide()
	_arguments.hide()
	_naming.show()
	_naming.focus_keys()


func _ask_arguments() -> void:
	_step = Step.ARGUMENTS
	_title.text = _name_typed()
	_note.text = tr("An address to open, or options as am start takes them: -d address, -a action, --es name text")
	_naming.hide()
	_arguments.show()
	_arguments.focus_keys()


func _name_typed() -> String:
	var typed := _naming.typed().strip_edges()
	return typed if typed else _app_name


func _submit() -> void:
	if holds_presses():
		return
	Sounds.play(SoundEffects.Cue.SELECT)
	if _step == Step.NAME:
		_ask_arguments()
		return
	var shortcut := AndroidServices.AppShortcut.new()
	shortcut.game_id = _shortcut.game_id
	shortcut.component = _shortcut.component
	shortcut.name = _name_typed()
	shortcut.arguments = _arguments.typed().strip_edges()
	await _keep(android.save_shortcut.bind(shortcut), shortcut.game_id.is_empty())


## Runs [param change] on the console's shortcuts, then lists them again, the cursor on the one just [param made]; what
## is wrong is told where the page stands.
func _keep(change: Callable, made: bool) -> void:
	var answers: Array[AndroidServices.LibraryAnswer] = []
	await busy_while(func() -> void: answers.append(await change.call()))
	var answer := answers[0]
	if not answer.ok:
		Diagnostics.trace("apps", "not kept (%s): %s" % [answer.code, answer.detail])
		Sounds.play(SoundEffects.Cue.ERROR)
		_note.text = tr("These arguments are not written right: {detail}").format({"detail": answer.detail}) \
			if answer.code == AndroidServices.Result.BAD_ARGUMENTS else tr("The console could not be saved.")
		return
	kept = answer
	_show_list()
	await _read(made)


## R3 while typing arguments: what the device's clipboard holds.
func _paste() -> void:
	_arguments.insert(DisplayServer.clipboard_get())


## B while typing: a step back.
func _step_back() -> void:
	Sounds.play(SoundEffects.Cue.BACK)
	if _step == Step.ARGUMENTS:
		_ask_name()
	else:
		_show_list()


func _ask_removal() -> void:
	Sounds.play(SoundEffects.Cue.REMOVE)
	done.emit(Outcome.REMOVE)


## B on the list: the apps put on or taken off are kept first; they stay to be tried again when they cannot be.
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
	done.emit(Outcome.DONE)
