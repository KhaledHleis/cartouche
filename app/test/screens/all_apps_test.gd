# SPDX-License-Identifier: GPL-3.0-or-later
extends GdUnitTestSuite
## Every app of the device: listed, opened with A whether the Android console has it or not, put on the console with X
## and kept as the page is left; an app gone meanwhile is said.

const Fixtures := preload("res://test/screens/fixtures.gd")
const _SCREEN := preload("res://screens/all_apps_screen.tscn")


class Phone extends AndroidServices:
	var opened: Array[String] = []
	var chosen: Array[PackedStringArray] = []
	var gone := false

	func installed_apps() -> AppsAnswer:
		return AppsAnswer.new({"ok": true, "shortcuts": [], "apps": [
			{"component": "a/a.Main", "name": "Atlas", "chosen": true, "installed": true},
			{"component": "p/p.Store", "name": "Play Store", "chosen": false, "installed": true},
			{"component": "z/z.Main", "name": "Zebra", "chosen": true, "installed": false}]})

	func open_app(component: String) -> Result:
		opened.append(component)
		return Result.new({"ok": false, "code": Result.NOT_INSTALLED} if gone else {"ok": true})

	func choose_apps(components: PackedStringArray) -> LibraryAnswer:
		chosen.append(components)
		return LibraryAnswer.new({"ok": true})


var _phone: Phone
var _page: AllAppsScreen
var _left := 0


func before_test() -> void:
	_phone = auto_free(Phone.new())
	_page = auto_free(_SCREEN.instantiate())
	_page.android = _phone
	_page.on_ring = true
	add_child(_page)
	_left = 0
	_page.done.connect(func(_outcome: Variant) -> void: _left += 1)
	_page.present()


func test_a_opens_any_app_and_the_page_stays() -> void:
	assert_str(_note()).is_equal("2 apps on the device")
	await Fixtures.action(self, &"ui_right")
	await Fixtures.joypad(self, JOY_BUTTON_A)
	assert_array(_phone.opened).contains_exactly(["p/p.Store"])
	assert_int(_left).is_equal(0)


func test_an_app_gone_meanwhile_is_said() -> void:
	_phone.gone = true
	await Fixtures.joypad(self, JOY_BUTTON_A)
	assert_str(_note()).is_equal("This app is no longer installed.")


func test_x_puts_an_app_on_the_console_kept_as_b_leaves_with_those_already_there() -> void:
	await Fixtures.action(self, &"ui_right")
	await Fixtures.action(self, &"open_properties")
	assert_array(_phone.chosen).is_empty()
	await Fixtures.action(self, &"screen_back")
	assert_array(_phone.chosen).contains_exactly([PackedStringArray(["a/a.Main", "z/z.Main", "p/p.Store"])])
	assert_int(_left).is_equal(1)


func test_left_as_it_was_or_without_the_console_nothing_is_kept() -> void:
	_page.on_ring = false
	await Fixtures.action(self, &"open_properties")
	await Fixtures.action(self, &"screen_back")
	assert_array(_phone.chosen).is_empty()
	assert_int(_left).is_equal(1)


func _note() -> String:
	return (_page.get_node("%Note") as Label).text
