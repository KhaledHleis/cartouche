# SPDX-License-Identifier: GPL-3.0-or-later
class_name ScreenFlow
extends Control
## The screens in front of the carousel, over its background: on a first launch, the welcome until a
## button is pressed, the button style and image region, then the curtain
## permission when Android does not allow it yet; while no console has games, "No console" and the
## form adding one and its arrival on the carousel, or the way up to the server's consoles. Later, the settings (Y):
## the button style, the edges' smoothing,
## the theme, the background and its motion, the region labels' images prefer, the RomM server paired and the credits; the form
## adding one more console (the "+" above the consoles), or one of the server's consoles (A on it, above the ring); the
## same form editing the console the ring shows (X), which it saves or removes; the RomM server's page, from a chip
## while no server is paired. One screen shows at a time, with the focus on it. Closes once the carousel can be used.

## A console was saved or removed: [param library] is the library now.
signal library_edited(library: AndroidServices.Library)
## The labels [param labels] of the Android console's apps are stored, their games in the library edited last.
signal labels_found(labels: Array[AndroidServices.Art])
## The welcome, which has no top bar, is over.
signal welcome_closed
## A screen shows, over the carousel's background: the carousel shows nothing else meanwhile.
signal covering
## The form adding a console, given up, starts to go.
signal form_leaving
## The console edited is shown as the model in [param folder] on the ring, for a look or back.
signal model_shown(folder: String)
## The form adding a console has its type chosen.
signal platform_chosen(platform_id: String)
## A switch of the games row ([member ShelfRow.games_float], [member ShelfRow.games_in_line]) is kept [param on]: the row
## shows so from now on.
signal row_switch_kept(switch: StringName, on: bool)
## A setting of the server's games, `notifications` or `after_download`, is kept as [param value].
signal server_setting_kept(key: StringName, value: Variant)

## The lines of the player's shaders that are no shader ([method _own_shaders]).
const _NO_SHADER := "none"
const _FROM_GALLERY := "gallery"
const _FROM_FILE := "file"
const _PASTED := "paste"
## How long after the last slider moved the shaders are kept.
const _SHELF_KEPT_AFTER_S := 1.5

## Whether the first launch's welcome waits for a button; off to measure starts.
@export var welcome_waits := true

var android: AndroidServices = Android:
	set(services):
		android = services
		if is_node_ready():
			_permission.android = services
			_add_console.android = services
			_server.android = services
			_apps.android = services
			_all_apps.android = services
## Milliseconds since the start, as a held save's two seconds are counted: the engine's clock, a fake one in tests.
var clock := Callable(Time, &"get_ticks_msec")
## Drops the console added from the server's consoles onto the ring ([code](library, platform_id) -> void[/code]),
## returning once it is there. Required before [method add_from_server].
var drop: Callable
## Brings the added console to the hero, through the placing ring from the third console
## ([code](library, platform_id) -> bool[/code]): true once placed, false when the user goes back to the form, which
## comes back ([method bring_back_form]) as the console flies to it. Required before [method run].
var place: Callable
## Takes "No console" up to the server's consoles, through the server's page first while none is paired
## ([code]() -> bool[/code]): true once one of them was added onto the ring, false once back down with none. Required
## before [method run].
var climb: Callable
## Where the consoles screen shows the selected console, on the screen.
var console_point := Vector2(640, 478)
## The player's folders, the carousel's own, which the pages changing them keep.
var folders := GameFolders.new()
## The picture of a game on a tile ([code](game) -> TileGrid.Picture[/code]).
var picture_of: Callable:
	set(of):
		picture_of = of
		_folders_page.picture_of = of
		_folder_games.picture_of = of
## The library as the carousel shows it, kept up to date by the screens that change it.
var library: AndroidServices.Library

## The current flow has already brought its added console to the hero position.
var arrived := false

## Whether the settings open now left no console with games at some point.
var _emptied := false
## The settings as stored: the start's answer, each value saved since kept in it.
var _stored: AndroidServices.SettingsAnswer
## The save of the settings under way: its one owner, the card reading it.
var _held := HeldSave.new(func() -> int: return clock.call())
## Counts the sounds' level saves: only the last one's refusal puts the level back, the others' are past.
var _level_saves := 0
## The same of the saves of the wall's settings.
var _wall_saves := 0
## The page in front, the last one opened.
var _page: Page
## Runs from the last slider moved to the shelf kept.
var _shelf_timer := Timer.new()

@onready var _welcome: Welcome = %Welcome
@onready var _button_style: ButtonStyleScreen = %ButtonStyle
@onready var _edge_smoothing: EdgeSmoothingScreen = %EdgeSmoothing
@onready var _backdrop: BackdropScreen = %Backdrop
@onready var _wall: WallScreen = %Wall
@onready var _shaders: ShaderListScreen = %Shaders
@onready var _tune: ShaderTuneScreen = %ShaderTune
@onready var _permission: CurtainPermission = %Permission
@onready var _no_console: NoConsole = %NoConsole
@onready var _add_console: AddConsole = %AddConsole
@onready var _region_screen: CardChoiceScreen = %PreferredRegion
@onready var _language_screen: CardChoiceScreen = %Language
@onready var _server: ServerScreen = %Server
@onready var _apps: AppsScreen = %Apps
@onready var _folders_page: FoldersScreen = %Folders
@onready var _folder_games: FolderGamesScreen = %FolderGames
@onready var _all_apps: AllAppsScreen = %AllApps
@onready var _credits: CreditsScreen = %Credits
@onready var _pending: Label = %Saving
@onready var _settings: SettingsMenu = %Settings
@onready var _confirm: ConfirmRemoval = %Confirm


func _ready() -> void:
	_settings.held = _held
	_settings.sound_level_changed.connect(_change_sound_level)
	_wall.changed.connect(_change_wall)
	_tune.moved.connect(func() -> void: _shelf_timer.start(_SHELF_KEPT_AFTER_S))
	_folders_page.changed.connect(_keep_folders)
	_folder_games.changed.connect(_keep_folders)
	_shelf_timer.one_shot = true
	_shelf_timer.timeout.connect(_keep_shelf)
	_tune.add_child(_shelf_timer)
	_add_console.leaving.connect(func() -> void:
		if not _add_console.is_editing():
			form_leaving.emit())
	_add_console.model_shown.connect(model_shown.emit)
	_add_console.platform_chosen.connect(platform_chosen.emit)
	_add_console.phase_changed.connect(func() -> void: _pending.visible = _add_console.phase == Page.Phase.BUSY)


## Goes on until the library can be used, completing setup on first launch, the welcome first.
func run(settings: AndroidServices.SettingsAnswer) -> void:
	arrived = false
	_stored = settings
	Sounds.level = settings.sound_level
	# Before the welcome: every text drawn from here on is in the language the user chose.
	Locale.apply(settings.language)
	if settings.first_launch and welcome_waits:
		_welcome.show()
		await _welcome.passed()
	# Shown once: what it holds (its worm, its large glyphs) is let go.
	_welcome.queue_free()
	welcome_closed.emit()
	if settings.first_launch:
		await _choose_button_style(false, false)
		await _choose_preferred_region(true)
		await _save(&"button_style", Controls.style)
		if not android.curtain_allowed():
			await _present(_permission)
	if not _has_games():
		await _add_first_console()
	_close()


## The settings over the carousel, until B closes them; then, when no console has games any more,
## "No console" until one is added. Returns whether the carousel must come in again: it was left
## with no console meanwhile.
func open_settings() -> bool:
	arrived = false
	_emptied = false
	await _settings_menu()
	if not _has_games():
		await _add_first_console()
	_close()
	return _emptied


## The form adding one more console, over the carousel, until it is added and placed, or given up; whether one was.
func add_console() -> bool:
	var added := false
	var outcome := await _form_closed(library.on_ring())
	while outcome == AddConsole.Outcome.DONE:
		library = _add_console.library
		var platform_id := _add_console.platform_id
		added = await place.call(library, platform_id)
		_add_console.came_back()
		if added:
			await _choose_apps_of(platform_id)
			break
		outcome = await _form_closed_again()
	_close()
	return added


## The form adding [param platform_id], a console of the server, then its drop onto the ring: how the server's games of
## it are to come ([member AddConsole.server_games]), or none when it was given up.
func add_from_server(platform_id: String) -> StringName:
	var games := &""
	if await _form_closed(AddConsole.FromServer.new(platform_id)) == AddConsole.Outcome.DONE:
		library = _add_console.library
		await drop.call(library, platform_id)
		games = _add_console.server_games
	_close()
	return games


## The RomM server's page, opened by a chip while no server is paired: whether one is once it closes.
func pair_server() -> bool:
	var paired: Variant = await _present(_server, ServerScreen.ON_THE_WAY)
	_close()
	return paired == true


## The player's folders and the device's apps, the cursor on the folder [param at] when it is one: the folder opened,
## which the carousel shows, or none once B goes back.
func browse_folders(at := 0) -> GameFolder:
	var asked := FoldersScreen.Asked.new(FoldersScreen.What.GAMES, folders.find(at))
	while true:
		var on := asked.folder.id if asked.folder else 0
		asked = await _present(_folders_page, FoldersScreen.Shown.new(folders, library, on))
		if asked == null:
			break
		match asked.what:
			FoldersScreen.What.OPEN:
				break
			FoldersScreen.What.GAMES:
				await _change_folder(asked.folder)
			FoldersScreen.What.APPS:
				await _open_apps()
	_close()
	return asked.folder if asked else null


## What [param folder] holds and its name, until B, or until it is deleted.
func edit_folder(folder: GameFolder) -> void:
	await _change_folder(folder)
	_close()


func _change_folder(folder: GameFolder) -> void:
	_folder_games.library = library
	if await _present(_folder_games, folder):
		folders.remove(folder)
		_keep_folders()


## The folders [param game] is put in and taken out of, until B.
func put_in_folders(game: AndroidServices.Game) -> void:
	await _present(_folders_page, FoldersScreen.Shown.new(folders, library, 0, game))
	_close()


## Every app of the device, until B; those put on the Android console meanwhile show there.
func _open_apps() -> void:
	_all_apps.on_ring = library.shelves.any(func(shelf: AndroidServices.Shelf) -> bool: return shelf.platform_id == AppsScreen.PLATFORM)
	await _present(_all_apps)
	if _all_apps.kept:
		_edited(_all_apps.kept.library)
		labels_found.emit(_all_apps.kept.art)


func _keep_folders() -> void:
	var kept := await android.keep_text(GameFolders.TEXT, folders.written())
	if not kept.ok:
		Diagnostics.trace("screens", "folders not kept (%s): %s" % [kept.code, kept.detail])


## [param emptied], a library a re-read left without games, shown; then "No console" until one is added.
func show_emptied(emptied: AndroidServices.Library) -> void:
	arrived = false
	_edited(emptied)
	await _add_first_console()
	_close()


## The form editing the console of [param platform_id], the one the ring shows, until it is saved, given up or
## removed; then, when no console has games any more, "No console" until one is added. Returns whether the carousel
## must come in again (see [method open_settings]).
func edit_console(platform_id: String) -> bool:
	arrived = false
	_emptied = false
	for platform in android.catalog.platforms:
		if platform.id == platform_id:
			if platform_id == AppsScreen.PLATFORM:
				await _edit_apps(platform)
			else:
				await _edit_platform(platform)
	if not _has_games():
		await _add_first_console()
	_close()
	return _emptied


## The form shows again, filled as it was, as the console flies back to it; it takes no press until the console is back.
func bring_back_form() -> void:
	show()
	_add_console.come_back()


## The presses of a page coming back in, or with something it started under way, are held; the settings' page held by
## its save, and no other, is let go by B two seconds on, the save going on.
func _input(event: InputEvent) -> void:
	if _page != null and (_page.phase == Page.Phase.ENTERING or _page.phase == Page.Phase.BUSY) \
			and (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion
			or event is InputEventAction or event is InputEventScreenTouch or event is InputEventMouseButton):
		get_viewport().set_input_as_handled()
		if _page.phase == Page.Phase.BUSY and _page == _held.page and event.is_action_pressed(&"screen_back") \
				and _held.lasted():
			_page.phase = Page.Phase.LIVE


## Whether the form is leaving while its save or scan is pending.
## Whether the settings' card is in front.
func shows_settings() -> bool:
	return visible and _page == _settings


func is_playing() -> bool:
	return _pending.visible


func _close() -> void:
	Diagnostics.trace("screens", "closed")
	hide()
	_pending.hide()


func _has_games() -> bool:
	return not library.shelves.is_empty()


## The button style, saved once chosen; with [param can_go_back], B leaves it as it was.
func _choose_button_style(can_go_back := false, keep := true) -> void:
	_button_style.can_go_back = can_go_back
	var style: StringName = await _present(_button_style)
	if style.is_empty():
		return
	var kept := Controls.style
	_draw_buttons(style)
	# The button style marks the setup complete: the first launch saves it after the region's choice.
	if keep:
		await _save_held(&"button_style", style, func(saved: bool) -> void:
			if not saved:
				_draw_buttons(kept))


func _draw_buttons(style: StringName) -> void:
	Controls.style = style
	get_tree().call_group(ButtonGlyph.GROUP, &"queue_redraw")


## Saves [param value] as the setting [param key]; whether it was kept (a refusal is traced).
func _save(key: StringName, value: Variant) -> bool:
	var saved := await android.save_setting(key, value)
	if not saved.ok:
		Diagnostics.trace("screens", "%s not saved (%s): %s" % [key, saved.code, saved.detail])
	return saved.ok


## Saves [param value] as the setting [param key] from the settings, which hold their presses until the plugin
## answers: [param kept] then takes whether it was kept, whenever that is. Returns once it answered, or, from a page,
## once B let the page go two seconds on ([method _input]); at once from the card, which holds its own.
func _save_held(key: StringName, value: Variant, kept: Callable) -> void:
	_held.start(key, null if _page == _settings else _page)
	var answered := func() -> void:
		var saved := await _save(key, value)
		_held.end()
		kept.call(saved)
		_settings.show_choices(_stored.preferred_region, _stored.language, _stored.after_download)
	if _page == _settings:
		answered.call()
	else:
		await _page.busy_while(answered)


## The edges' smoothing, drawn and saved once chosen; B leaves it as it was.
func _choose_edge_smoothing() -> void:
	var smoothing: StringName = await _present(_edge_smoothing)
	if smoothing.is_empty():
		return
	var kept := EdgeSmoothingScreen.of(get_viewport())
	_smooth(smoothing)
	await _save_held(&"edge_smoothing", smoothing, func(saved: bool) -> void:
		if not saved:
			_smooth(kept))


func _smooth(smoothing: StringName) -> void:
	EdgeSmoothingScreen.smooth(get_viewport(), EdgeSmoothingScreen.MSAA[smoothing])
	get_tree().call_group(&"edge_smoothing", &"smoothing_changed")


## The themes' cards: each one chosen shows at once on every screen and is kept, the cards staying on screen, the
## focus on it, to compare; one the plugin does not keep shows no more. B goes back.
func _choose_backdrop() -> void:
	var choice: StringName = await _present(_backdrop)
	while not choice.is_empty():
		var shown := Backdrop.choice
		Diagnostics.trace("backdrop", Backdrop.show(choice, Backdrop.veil))
		await _save_held(&"backdrop", choice, func(saved: bool) -> void:
			if not saved:
				Diagnostics.trace("backdrop", Backdrop.show(shown, Backdrop.veil))
				if _page == _backdrop:
					_backdrop.focus())
		# Let go by B while its save goes on: back to the card.
		if _held.pending():
			return
		choice = await _backdrop.done


## The wall with its setting [param key] at [param value], shown at once on every screen and kept; refused, back to the
## wall kept, unless changed since.
func _change_wall(key: StringName, value: StringName) -> void:
	Diagnostics.trace("backdrop", "%s=%s: %s" % [key, value,
		Backdrop.show(Backdrop.choice, Backdrop.veil, Backdrop.wall.with(key, value))])
	_wall_saves += 1
	var asked := _wall_saves
	if await _save(key, value):
		_stored.set(key, value)
	elif asked == _wall_saves:
		Diagnostics.trace("backdrop", Backdrop.show(Backdrop.choice, Backdrop.veil, ShaderWall.of(_stored)))
		_wall.refresh()
		_settings.show_choices(_stored.preferred_region, _stored.language, _stored.after_download)


## The player's own shaders until B: one of them shown and its sliders, one brought in, or none.
func _own_shaders() -> void:
	var shelf := ShaderShelf.current
	var note := ""
	var focus := str(shelf.shown.id) if shelf.shown else ""
	while true:
		var asked: String = await _present(_shaders, ShaderListScreen.Offer.new(tr("Your shaders"), note, _shelf_rows(shelf), focus))
		focus = asked
		note = ""
		match asked:
			"":
				return
			_NO_SHADER:
				Backdrop.show_own(null)
				shelf.shown = null
				_keep_shelf()
				return
			_FROM_GALLERY:
				note = await _browse_gallery(shelf)
			_FROM_FILE:
				note = await _bring_in(shelf, android.pick_shader)
			_PASTED:
				var pasted := AndroidServices.ShaderText.new({"ok": true, "source": DisplayServer.clipboard_get()})
				note = await _bring_in(shelf, func() -> AndroidServices.ShaderText: return pasted)
			_:
				note = tr(Backdrop.show_own(shelf.find(asked.to_int())))
				if note.is_empty():
					shelf.shown = Backdrop.own
					await _tune_shader(shelf)
		if shelf.shown:
			focus = str(shelf.shown.id)


## The lines of the player's shaders: none, each of them, then the ways to bring one in.
func _shelf_rows(shelf: ShaderShelf) -> Array[ShaderRow]:
	var rows: Array[ShaderRow] = [ShaderRow.new(_NO_SHADER, tr("No shader"))]
	rows[0].ticked = shelf.shown == null
	for shader in shelf.shaders:
		var row := ShaderRow.new(str(shader.id), shader.name)
		row.ticked = shader == shelf.shown
		rows.append(row)
	if shelf.shaders.size() < ShaderShelf.MOST:
		rows.append(ShaderRow.new(_FROM_GALLERY, tr("Browse shader.gallery")))
		rows.append(ShaderRow.new(_FROM_FILE, tr("Open a GLSL file")))
		rows.append(ShaderRow.new(_PASTED, tr("Paste GLSL copied from a page")))
	return rows


## shader.gallery's list until B, each shader picked brought in and its sliders shown. Returns why it cannot be read.
func _browse_gallery(shelf: ShaderShelf) -> String:
	var listed: Array[AndroidServices.ShaderText] = []
	_shaders.say(tr("Reading shader.gallery…"))
	await _shaders.busy_while(func() -> void: listed.append(await android.gallery_shaders()))
	if listed.is_empty() or not listed[0].ok:
		return tr("shader.gallery cannot be reached")
	var parsed: Variant = JSON.parse_string(listed[0].source)
	var manifest: Dictionary = parsed if parsed is Dictionary else {}
	var held: Variant = manifest.get("shaders")
	var slugs: Array = held if held is Array else []
	if slugs.is_empty():
		return tr("shader.gallery cannot be reached")
	slugs.sort()
	var note := ""
	var slug := ""
	while true:
		var rows: Array[ShaderRow] = []
		for each: Variant in slugs:
			rows.append(ShaderRow.new(str(each), str(each).capitalize()))
		slug = await _present(_shaders, ShaderListScreen.Offer.new("shader.gallery", note, rows, slug))
		if slug.is_empty():
			return ""
		note = await _bring_in(shelf, android.gallery_shader.bind(slug))
	return ""


## Brings in the shader [param from] answers with, shows it and opens its sliders. Returns why it could not, if so.
func _bring_in(shelf: ShaderShelf, from: Callable) -> String:
	var came: Array[AndroidServices.ShaderText] = []
	_shaders.say(tr("One moment…"))
	await _shaders.busy_while(func() -> void: came.append(await from.call()))
	if came.is_empty() or not came[0].ok:
		var code: String = came[0].code if came else ""
		return "" if code == "cancelled" else tr("shader.gallery cannot be reached") if code == "server_unreachable" \
			else tr("This file cannot be read")
	var shader := OwnShader.new()
	shader.source = came[0].source
	var about: Variant = JSON.parse_string(came[0].about) if came[0].about else null
	if about is Dictionary:
		shader.about = about
	var problem := Backdrop.show_own(shader)
	if problem:
		Diagnostics.trace("backdrop", "%s: %s %s" % [came[0].name, problem, Backdrop.refusal])
		return tr(problem)
	shader.about = shader.glsl().described
	shelf.add(shader, str(shader.about.get("name", came[0].name if came[0].name else tr("Shader"))))
	shelf.shown = shader
	await _tune_shader(shelf)
	return ""


## The sliders of the shader shown until B, each variation saved then having its own. The shelf is kept only once the
## shader has been on screen a while: one that would freeze the graphics chip is not shown again at the next start.
func _tune_shader(shelf: ShaderShelf) -> void:
	while true:
		var shader := shelf.shown
		var before := shader.copy()
		var asked: StringName = await _present(_tune, shader)
		_shelf_timer.stop()
		match asked:
			ShaderTuneScreen.VARIATION:
				var variation := shader.copy()
				# The shader varied goes back to where it was.
				shader.stand_as(before)
				shelf.add(variation, shader.name)
				shelf.shown = variation
				Backdrop.show_own(variation)
				_keep_shelf()
			ShaderTuneScreen.REMOVE:
				shelf.remove(shader)
				Backdrop.show_own(null)
				_keep_shelf()
				return
			_:
				_keep_shelf()
				return


func _keep_shelf() -> void:
	var kept := await android.keep_shaders(ShaderShelf.current.written())
	if not kept.ok:
		Diagnostics.trace("screens", "shaders not kept (%s): %s" % [kept.code, kept.detail])


## The region labels' images prefer, saved once another is chosen, and shown once saved: the plugin
## looks again for the labels it changes.
func _choose_preferred_region(first_launch := false) -> void:
	_region_screen.can_go_back = not first_launch
	var region: String = await _present(_region_screen,
		CardChoiceScreen.Offer.new(_stored.preferred_region, _stored.preferred_regions, SettingsMenu.region_name))
	if region == _stored.preferred_region and not first_launch:
		return
	await _save_held(&"preferred_region", region, func(saved: bool) -> void:
		if saved or first_launch:
			_stored.preferred_region = region)


## "No console" until the form adds one and it glides to the carousel, or one of the server's consoles drops onto it.
## Returns at once when a console of the settings finds games.
func _add_first_console() -> void:
	while true:
		var choice: StringName = await _present(_no_console)
		if choice == &"settings":
			await _settings_menu()
			if _has_games():
				return
			continue
		if choice == &"server":
			hide()
			arrived = await climb.call()
			if arrived:
				return
			continue
		if await _form_closed(library.on_ring()) == AddConsole.Outcome.DONE:
			break
	library = _add_console.library
	var platform_id := _add_console.platform_id
	arrived = await place.call(library, platform_id)
	if arrived:
		await _choose_apps_of(platform_id)


## "Settings" until B; a switch whose save is still under way shows as asked, and holds the card until answered.
func _settings_menu() -> void:
	var switches := SettingsMenu.switches()
	for key in switches:
		_settings.snap_switch(key, _switched(key) != (key == _held.key))
	_settings.sound_level = Sounds.level
	var focus := &"button_style"
	# Rows turned on the card itself: the card stays.
	var stays := switches + [&"after_download"]
	var own_asked := &""
	while true:
		_settings.row_of(&"server").show_value(ServerScreen.summary(android.server_link()))
		if focus in stays:
			focus = await _settings.done
		else:
			focus = await _present(_settings,
				SettingsMenu.Shown.new(focus, _stored.preferred_region, _stored.language, _stored.after_download))
		if focus in switches:
			_turn_switch(focus)
			continue
		match focus:
			&"close":
				for key in switches:
					_settings.slide_switch(key, _switched(key))
				return
			&"button_style":
				await _choose_button_style(true)
			&"graphics":
				await _choose_edge_smoothing()
			&"backdrop":
				await _choose_backdrop()
			&"wall":
				while await _present(_wall, own_asked) == WallScreen.OWN:
					own_asked = WallScreen.OWN
					await _own_shaders()
				own_asked = &""
			&"region":
				await _choose_preferred_region()
			&"language":
				await _choose_language()
			&"after_download":
				_turn_after_download()
			&"server":
				await _present(_server)
			&"credits":
				await _present(_credits)


## Whether the switch [param key] (a setting's key) is on as stored.
func _switched(key: StringName) -> bool:
	return _stored.get(key)


## The language the app's text is written in, chosen from its own page: applied once saved.
func _choose_language() -> void:
	_language_screen.can_go_back = true
	var language: String = await _present(_language_screen,
		CardChoiceScreen.Offer.new(_stored.language, _stored.languages, Locale.name_of))
	if language != _stored.language:
		await _save_held(&"language", language, func(saved: bool) -> void:
			if saved:
				_stored.language = language
				Locale.apply(language))


## What becomes of a game downloaded, turned to the other way and saved, the card staying on it: kept once saved.
func _turn_after_download() -> void:
	var after := &"wait" if _stored.after_download == &"put_in" else &"put_in"
	_save_held(&"after_download", after, func(saved: bool) -> void:
		if saved:
			_stored.after_download = after
			server_setting_kept.emit(&"after_download", after)
			Diagnostics.trace("settings", "after_download=%s" % after))


## The sounds at [param steps] at once, heard so, and kept; refused, back to the level kept, unless changed since.
func _change_sound_level(steps: int) -> void:
	Sounds.level = steps
	Sounds.play(SoundEffects.Cue.VOLUME)
	_level_saves += 1
	var asked := _level_saves
	if await _save(&"sound_level", steps):
		_stored.sound_level = steps
	elif asked == _level_saves:
		Sounds.level = _stored.sound_level
		_settings.sound_level = Sounds.level


## Turns the settings' switch [param switch] (a setting's key) over from what is stored: slid there at once, saved,
## then kept once saved, the backdrop moving and the games row showing so; slid back to what is stored when not.
## The answer is applied whenever it comes, the settings closed meanwhile or not.
func _turn_switch(switch: StringName) -> void:
	var target := not _switched(switch)
	Sounds.play(SoundEffects.Cue.TOGGLE if target else SoundEffects.Cue.UNTOGGLE)
	_settings.slide_switch(switch, target)
	_save_held(switch, target, func(saved: bool) -> void:
		if saved:
			_stored.set(switch, target)
			if switch == &"pixel_veil":
				Diagnostics.trace("backdrop", Backdrop.show(Backdrop.choice, target))
			elif switch == &"notifications":
				server_setting_kept.emit(switch, target)
			else:
				row_switch_kept.emit(switch, target)
			Diagnostics.trace("settings", "%s=%s" % [switch, str(target)])
		_settings.slide_switch(switch, _switched(switch)))


## The form editing [param platform], until it is saved, given up, or the console removed.
func _edit_platform(platform: AndroidServices.Platform) -> void:
	var setup := library.setup_of(platform.id)
	var folder := await _folder_of(setup)
	var outcome := await _form_closed(AddConsole.Edit.new(platform.id, setup, folder))
	while outcome == AddConsole.Outcome.REMOVE:
		var remove: bool = await _present(_confirm, ConfirmRemoval.Asked.new(platform.name,
			library.games_of(platform.id).size(), folder.volume if folder.has_volume else &""))
		var failed := false
		if remove:
			var removed := await android.remove_platform(platform.id)
			if removed.ok:
				_edited(removed.library)
				return
			Diagnostics.trace("screens", "%s not removed (%s): %s" % [platform.id, removed.code, removed.detail])
			failed = true
		# Back from the confirmation: the form as it was left.
		outcome = await _form_closed(AddConsole.Kept.new(failed))


## The Android console just added: its apps are chosen at once.
func _choose_apps_of(platform_id: String) -> void:
	for platform in android.catalog.platforms:
		if platform.id == platform_id and platform_id == AppsScreen.PLATFORM:
			await _edit_apps(platform)


## The apps of the Android console, [param platform], until they are kept, or the console removed.
func _edit_apps(platform: AndroidServices.Platform) -> void:
	var outcome: AppsScreen.Outcome = await _present(_apps)
	while outcome == AppsScreen.Outcome.REMOVE:
		var failed := false
		if await _present(_confirm, ConfirmRemoval.Asked.new(platform.name, 0, ConfirmRemoval.APPS)):
			var removed := await android.remove_platform(platform.id)
			if removed.ok:
				_edited(removed.library)
				return
			Diagnostics.trace("screens", "%s not removed (%s): %s" % [platform.id, removed.code, removed.detail])
			failed = true
		outcome = await _present(_apps, AddConsole.Kept.new(failed))
	var kept := _apps.kept
	if kept == null:
		return
	# The console edited stays the one shown.
	kept.library.selected_shelf = maxi(kept.library.shelves.find_custom(func(shelf: AndroidServices.Shelf) -> bool:
		return shelf.platform_id == platform.id), 0)
	_edited(kept.library)
	labels_found.emit(kept.art)


## How the form, opened for [param request] ([method AddConsole._open]), closed, once what it saved is taken: a
## console added is shown by the caller (its arrival on the carousel, or the consoles coming back on it).
func _form_closed(request: Variant) -> AddConsole.Outcome:
	var outcome: AddConsole.Outcome = await _present(_add_console, request)
	return _closed_with(outcome)


## The same of the form the ring sent back, which shows as it was left.
func _form_closed_again() -> AddConsole.Outcome:
	var outcome: AddConsole.Outcome = await _add_console.done
	return _closed_with(outcome)


func _closed_with(outcome: AddConsole.Outcome) -> AddConsole.Outcome:
	if _add_console.library != null and (outcome != AddConsole.Outcome.DONE or _add_console.is_editing()):
		_edited(_add_console.library)
	return outcome


## The folder of [param setup] as Android describes it, or as its address names it when its
## access is gone or cannot be listed now.
func _folder_of(setup: AndroidServices.PlatformSetup) -> AndroidServices.Folder:
	var kept := await android.persisted_folders()
	for folder in kept.folders:
		if folder.uri == setup.folder_uri:
			return folder
	return AndroidServices.Folder.new({"uri": setup.folder_uri, "name": setup.folder_uri.uri_decode().get_file()})


func _edited(changed: AndroidServices.Library) -> void:
	library = changed
	_emptied = _emptied or not _has_games()
	library_edited.emit(changed)


## Shows [param page] alone, opened for [param request], and returns its answer: the only way a page opens.
func _present(page: Page, request: Variant = null) -> Variant:
	for child: Control in get_children():
		child.visible = child == page
	_page = page
	show()
	covering.emit()
	Diagnostics.trace("screens", "showing %s" % page.name)
	return await page.present(request)


## A save of the settings under way, one at a time: the settings hold their presses until it is answered or, once it
## has lasted [constant ESCAPE_MS], B; its answer is applied whenever it comes.
class HeldSave:
	const ESCAPE_MS := 2000

	## The setting saved, empty when none; the page it holds, null for the card, which holds its own.
	var key := &""
	var page: Page
	var _started_ms := 0
	var _clock: Callable

	func _init(clock: Callable) -> void:
		_clock = clock

	func start(saved: StringName, holding: Page) -> void:
		key = saved
		page = holding
		_started_ms = _clock.call()

	func end() -> void:
		key = &""
		page = null

	func pending() -> bool:
		return not key.is_empty()

	## Whether the save under way has lasted [constant ESCAPE_MS]: B lets its presses go then.
	func lasted() -> bool:
		return pending() and _clock.call() - _started_ms >= ESCAPE_MS
