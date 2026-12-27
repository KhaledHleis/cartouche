# SPDX-License-Identifier: GPL-3.0-or-later
extends GdUnitTestSuite
## The page of the Android console's apps: an app put on or taken off is kept as the page is left, and only when
## something changed; a shortcut is named, then given its arguments, those refused staying to be corrected; its removal
## and the console's are asked; what cannot be read or kept is said, B still leaving.

const Fixtures := preload("res://test/screens/fixtures.gd")
const _SCREEN := preload("res://screens/apps_screen.tscn")


## A device with three apps, the first on the console, and what it is asked to keep.
class Phone extends AndroidServices:
	var chosen: Array[PackedStringArray] = []
	var saved: Array[AppShortcut] = []
	var removed: Array[String] = []
	var shortcuts: Array[Dictionary] = []
	var refuses := &""

	func installed_apps() -> AppsAnswer:
		if refuses == &"list":
			return AppsAnswer.new({"ok": false, "code": Result.UNAVAILABLE})
		return AppsAnswer.new({"ok": true, "shortcuts": shortcuts, "apps": [
			{"component": "a/a.Main", "name": "Atlas", "chosen": true, "installed": true},
			{"component": "b/b.Main", "name": "Ballads", "chosen": false, "installed": true},
			{"component": "c/c.Main", "name": "Clock", "chosen": false, "installed": true}]})

	func choose_apps(components: PackedStringArray) -> LibraryAnswer:
		chosen.append(components)
		return _kept()

	func save_shortcut(shortcut: AppShortcut) -> LibraryAnswer:
		saved.append(shortcut)
		if refuses.is_empty():
			shortcuts = [{"game_id": "s", "name": shortcut.name, "component": shortcut.component, "arguments": shortcut.arguments}]
		return _kept()

	func remove_app(game_id: String) -> LibraryAnswer:
		removed.append(game_id)
		shortcuts = []
		return _kept()

	func _kept() -> LibraryAnswer:
		return LibraryAnswer.new({"ok": true} if refuses.is_empty() else {"ok": false, "code": refuses, "detail": "Unsupported option x"})


var _phone: Phone
var _page: AppsScreen
var _answered: Array = []


func before_test() -> void:
	_phone = auto_free(Phone.new())
	_page = auto_free(_SCREEN.instantiate())
	_page.android = _phone
	add_child(_page)
	_answered = []
	_page.done.connect(func(outcome: Variant) -> void: _answered.append(outcome))
	_page.present()


func test_apps_put_on_and_taken_off_are_kept_together_as_the_page_is_left() -> void:
	assert_str(_note()).is_equal("1 app on the console")
	await Fixtures.joypad(self, JOY_BUTTON_A)
	await Fixtures.action(self, &"ui_down")
	await Fixtures.joypad(self, JOY_BUTTON_A)
	assert_array(_phone.chosen).is_empty()
	await Fixtures.action(self, &"screen_back")
	assert_array(_phone.chosen).contains_exactly([PackedStringArray(["b/b.Main"])])
	assert_array(_answered).contains_exactly([AppsScreen.Outcome.DONE])
	assert_object(_page.kept).is_not_null()


func test_left_as_it_was_nothing_is_kept() -> void:
	await Fixtures.joypad(self, JOY_BUTTON_A)
	await Fixtures.joypad(self, JOY_BUTTON_A)
	await Fixtures.action(self, &"screen_back")
	assert_array(_phone.chosen).is_empty()
	assert_object(_page.kept).is_null()
	assert_int(_answered.size()).is_equal(1)


func test_a_shortcut_is_named_after_its_app_unless_typed_then_takes_its_arguments() -> void:
	await Fixtures.action(self, &"open_properties")
	assert_bool(_naming().is_visible_in_tree()).is_true()
	await Fixtures.action(self, &"form_submit")
	assert_bool(_arguments().is_visible_in_tree()).is_true()
	_arguments().insert("-d https://example.org\n--es Mode Night")
	await Fixtures.action(self, &"form_submit")
	assert_int(_phone.saved.size()).is_equal(1)
	assert_str(_phone.saved[0].name).is_equal("Atlas")
	assert_str(_phone.saved[0].component).is_equal("a/a.Main")
	assert_str(_phone.saved[0].arguments).is_equal("-d https://example.org --es Mode Night")
	assert_str(_phone.saved[0].game_id).is_empty()
	# Back on the list, the cursor on the shortcut made.
	assert_object(_list().current().shortcut).is_not_null()


func test_arguments_are_typed_with_no_capital_even_after_a_space() -> void:
	await Fixtures.action(self, &"open_properties")
	await Fixtures.action(self, &"form_submit")
	await Fixtures.joypad(self, JOY_BUTTON_A)
	await Fixtures.action(self, &"open_settings")
	await Fixtures.joypad(self, JOY_BUTTON_A)
	assert_str(_arguments().typed()).is_equal("a a")


func test_arguments_refused_are_said_and_stay_to_be_corrected() -> void:
	_phone.refuses = AndroidServices.Result.BAD_ARGUMENTS
	await Fixtures.action(self, &"open_properties")
	await Fixtures.action(self, &"form_submit")
	_arguments().insert("x")
	await Fixtures.action(self, &"form_submit")
	assert_str(_note()).contains("Unsupported option x")
	assert_bool(_arguments().is_visible_in_tree()).is_true()
	assert_str(_arguments().typed()).is_equal("x")


func test_b_steps_back_from_the_arguments_to_the_name_to_the_apps() -> void:
	await Fixtures.action(self, &"open_properties")
	await Fixtures.action(self, &"form_submit")
	await Fixtures.action(self, &"screen_back")
	assert_bool(_naming().is_visible_in_tree()).is_true()
	await Fixtures.action(self, &"screen_back")
	assert_bool(_list().has_focus()).is_true()
	assert_array(_answered).is_empty()


func test_a_shortcut_is_changed_with_a_and_removed_with_x() -> void:
	_phone.shortcuts = [{"game_id": "s", "name": "Night", "component": "b/b.Main", "arguments": "-a x.Y"}]
	_page.present()
	await Fixtures.joypad(self, JOY_BUTTON_A)
	assert_str(_naming().typed()).is_equal("Night")
	await Fixtures.action(self, &"form_submit")
	assert_str(_arguments().typed()).is_equal("-a x.Y")
	await Fixtures.action(self, &"form_submit")
	assert_str(_phone.saved[0].game_id).is_equal("s")
	await Fixtures.action(self, &"open_properties")
	assert_array(_phone.removed).contains_exactly(["s"])
	assert_object(_list().current().shortcut).is_null()


func test_r3_asks_to_remove_the_console() -> void:
	await Fixtures.action(self, &"box_close_up")
	assert_array(_answered).contains_exactly([AppsScreen.Outcome.REMOVE])


func test_apps_that_cannot_be_read_or_kept_are_said_and_b_leaves() -> void:
	_phone.refuses = AndroidServices.Result.UNAVAILABLE
	await Fixtures.joypad(self, JOY_BUTTON_A)
	await Fixtures.action(self, &"screen_back")
	assert_str(_note()).is_equal("The console could not be saved.")
	assert_array(_answered).is_empty()
	await Fixtures.action(self, &"screen_back")
	assert_int(_answered.size()).is_equal(1)
	_phone.refuses = &"list"
	_page.present()
	assert_str(_note()).is_equal("The apps could not be read.")
	await Fixtures.action(self, &"screen_back")
	assert_int(_answered.size()).is_equal(2)


func _note() -> String:
	return (_page.get_node("%Note") as Label).text


func _list() -> AppsList:
	return _page.get_node("%List") as AppsList


func _naming() -> NameEditor:
	return _page.get_node("%Naming") as NameEditor


func _arguments() -> NameEditor:
	return _page.get_node("%Arguments") as NameEditor
