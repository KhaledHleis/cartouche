# SPDX-License-Identifier: GPL-3.0-or-later
class_name DesktopApps
extends RefCounted
## The made-up device apps [DesktopPlugin] answers with, and the entries of its Android console: apps and shortcuts, kept
## in the library it is given until the app quits. Each app's icon is a plain drawing, kept in the run's own data as
## the plugin keeps the device's.

const PLATFORM := "android"
const _FOLDER := "user://demo-apps"
const _PIXELS := 512
## The apps, by the name shown: the icon's two colours and what is drawn on them, in a box of 100.
const _APPS: Dictionary[String, Array] = {
	"Calendar": ["#ff7a59", "#e4423a", '<rect x="26" y="30" width="48" height="44" rx="6"/>'
		+ '<rect x="34" y="22" width="6" height="14"/><rect x="60" y="22" width="6" height="14"/>'
		+ '<rect x="32" y="44" width="36" height="24" fill="#e4423a"/>'],
	"Camera": ["#5a6472", "#2f3640", '<rect x="22" y="34" width="56" height="38" rx="8"/>'
		+ '<rect x="40" y="26" width="20" height="12" rx="3"/>'
		+ '<circle cx="50" cy="53" r="13" fill="#2f3640"/><circle cx="50" cy="53" r="7"/>'],
	"Maps": ["#5ecb7d", "#1f9d57", '<path d="M50 20 C35 20 27 31 27 43 C27 59 50 80 50 80 C50 80 73 59 73 43 C73 31 65 20 50 20 Z"/>'
		+ '<circle cx="50" cy="42" r="9" fill="#1f9d57"/>'],
	"Music": ["#a06bff", "#5b32d6", '<rect x="40" y="26" width="6" height="42"/><rect x="66" y="22" width="6" height="40"/>'
		+ '<path d="M40 26 L72 18 L72 30 L40 38 Z"/><circle cx="37" cy="68" r="9"/><circle cx="63" cy="62" r="9"/>'],
	"Notes": ["#ffd257", "#f2a516", '<rect x="28" y="22" width="44" height="56" rx="6"/>'
		+ '<rect x="36" y="36" width="28" height="4" fill="#f2a516"/>'
		+ '<rect x="36" y="47" width="28" height="4" fill="#f2a516"/><rect x="36" y="58" width="18" height="4" fill="#f2a516"/>'],
	"Photos": ["#ff8fc0", "#d63a86", '<rect x="22" y="28" width="56" height="44" rx="7"/>'
		+ '<path d="M28 66 L44 46 L54 58 L62 50 L72 66 Z" fill="#d63a86"/>'
		+ '<circle cx="63" cy="40" r="5" fill="#d63a86"/>'],
	"Video player": ["#ff6262", "#b91d3c", '<path d="M38 28 L74 50 L38 72 Z"/>'],
	"Weather": ["#6cc4ff", "#2277dd", '<circle cx="62" cy="38" r="13" fill="#ffd257"/><circle cx="40" cy="58" r="14"/>'
		+ '<circle cx="58" cy="56" r="16"/><rect x="38" y="58" width="24" height="14"/>'],
	"Web browser": ["#4cc3d9", "#16718f", '<circle cx="50" cy="50" r="28"/>'
		+ '<path d="M62 38 L55 55 L38 62 L45 45 Z" fill="#16718f"/>'],
}

## The entries' app and arguments (none for the app itself), by game id.
var _entries: Dictionary[String, Dictionary] = {}
## The labels in use other than the app's icon, by game id.
var _own: Dictionary[String, String] = {}
var _made := 0


## The device's apps, as [method choose] takes them.
func every() -> PackedStringArray:
	return PackedStringArray(_APPS.keys().map(_component))


## Whether the console holds anything.
func is_used() -> bool:
	return not _entries.is_empty()


func installed(library: Dictionary) -> Dictionary:
	var chosen: Array[String] = []
	var shortcuts: Array[Dictionary] = []
	for game: Dictionary in _games(library):
		var id: String = game["id"]
		var entry := _entries[id]
		if entry.has("arguments"):
			shortcuts.append({"game_id": id, "name": game["title"], "component": entry["component"], "arguments": entry["arguments"]})
		else:
			chosen.append(str(entry["component"]))
	var apps := _APPS.keys().map(func(name: String) -> Dictionary:
		return {"component": _component(name), "name": name, "icon": _icon(name), "chosen": _component(name) in chosen, "installed": true})
	return {"ok": true, "apps": apps, "shortcuts": shortcuts}


## The apps [param components] on the console of [param library], in place of those there, its shortcuts staying.
func choose(library: Dictionary, components: PackedStringArray) -> Dictionary:
	for id: String in _entries.keys():
		if not _entries[id].has("arguments") and str(_entries[id]["component"]) not in components:
			_take_off(library, id)
	for component in components:
		var id := "android/" + component
		if not _entries.has(id):
			_put(library, id, _name(component), {"component": component})
	return _answer(library)


func save(library: Dictionary, sent: Dictionary) -> Dictionary:
	var arguments: String = sent["arguments"]
	var first := arguments.get_slice(" ", 0)
	if first and first not in ["-a", "-d", "-t", "-c", "-f", "--es", "--ei", "--ez", "--el", "--ef", "--esa"] and "://" not in first:
		return {"ok": false, "code": AndroidServices.Result.BAD_ARGUMENTS, "detail": "Unsupported option " + first}
	var id: String = sent.get("game_id", "")
	if id.is_empty():
		_made += 1
		id = "android/shortcut/%d" % _made
	_put(library, id, str(sent["name"]), {"component": sent["component"], "arguments": arguments})
	return _answer(library)


func remove(library: Dictionary, id: String) -> Dictionary:
	_take_off(library, id)
	return _answer(library)


## Whether [param id] is an entry of the console.
func has(id: String) -> bool:
	return _entries.has(id)


## The app's icon, as the one image its label can show beside the user's own.
func variants(id: String) -> Dictionary:
	return {"ok": true, "variants": [{"region": "", "source": "app", "source_name": "Android", "path": _icon_of(id)}]}


func restore_icon(library: Dictionary, id: String) -> Dictionary:
	_own.erase(id)
	_game(library, id).erase("label_own")
	return {"ok": true, "art": {"game_id": id, "path": _icon_of(id)}}


## A picture of the user's own, made up: a drawing in place of the one the system's picker would give.
func picture() -> Dictionary:
	var drawn := '<rect x="0" y="0" width="100" height="100" fill="#1c2340"/><circle cx="50" cy="44" r="24" fill="#ffcf4a"/>' \
		+ '<path d="M0 100 L0 74 L26 54 L48 74 L70 50 L100 78 L100 100 Z" fill="#ff6b8b"/>'
	return {"ok": true, "path": _draw("own-picture", drawn), "width": _PIXELS, "height": _PIXELS}


## The picture [method picture] gave on the label of [param id], the square seen [param zoom] times closer round
## [param centre].
func keep_picture(library: Dictionary, id: String, zoom: float, centre: Vector2) -> Dictionary:
	var image := Image.load_from_file(str(picture()["path"]))
	var side := int(_PIXELS / maxf(zoom, 1.0))
	var at := Vector2i((centre * _PIXELS - Vector2.ONE * side / 2.0).clampf(0.0, _PIXELS - side))
	_own[id] = _FOLDER.path_join("label-%d.png" % Time.get_ticks_usec())
	image.get_region(Rect2i(at, Vector2i(side, side))).save_png(_own[id])
	_game(library, id)["label_own"] = true
	return {"ok": true, "art": {"game_id": id, "path": _own[id]}}


## The console taken off the ring: its entries go with it.
func clear() -> void:
	_entries.clear()
	_own.clear()


func _answer(library: Dictionary) -> Dictionary:
	var art := _entries.keys().map(func(id: String) -> Dictionary: return {"game_id": id, "path": _own.get(id, _icon_of(id))})
	return {"ok": true, "library": library, "art": art}


func _put(library: Dictionary, id: String, title: String, entry: Dictionary) -> void:
	var known := _entries.has(id)
	_entries[id] = entry
	if known:
		_game(library, id)["title"] = title
	else:
		var games: Array = library["games"]
		var indexes: Array = _shelf(library)["game_indexes"]
		indexes.append(games.size())
		games.append({"id": id, "platform_id": PLATFORM, "title": title, "regions": [], "medium": "app_tile", "last_disc": 0})
	_sort(library)


func _take_off(library: Dictionary, id: String) -> void:
	_entries.erase(id)
	_own.erase(id)
	var games: Array = library["games"]
	var indexes: Array = _shelf(library)["game_indexes"]
	var kept := indexes.filter(func(index: int) -> bool: return games[index]["id"] != id)
	_shelf(library)["game_indexes"] = kept


## The console's entries by their name, as the plugin orders a shelf.
func _sort(library: Dictionary) -> void:
	var games: Array = library["games"]
	var indexes: Array = _shelf(library)["game_indexes"]
	indexes.sort_custom(func(a: int, b: int) -> bool: return str(games[a]["title"]).naturalnocasecmp_to(str(games[b]["title"])) < 0)


func _games(library: Dictionary) -> Array:
	var games: Array = library["games"]
	var indexes: Array = _shelf(library).get("game_indexes", [])
	return indexes.map(func(index: int) -> Dictionary: return games[index])


func _game(library: Dictionary, id: String) -> Dictionary:
	var games: Array = library["games"]
	return games[games.find_custom(func(game: Dictionary) -> bool: return game["id"] == id)]


func _shelf(library: Dictionary) -> Dictionary:
	var shelves: Array = library["shelves"]
	var at := shelves.find_custom(func(shelf: Dictionary) -> bool: return shelf["platform_id"] == PLATFORM)
	return shelves[at] if at >= 0 else {}


static func _component(name: String) -> String:
	var word := name.to_lower().replace(" ", "")
	return "demo.%s/demo.%s.Main" % [word, word]


static func _name(component: String) -> String:
	for name in _APPS:
		if _component(name) == component:
			return name
	return component


func _icon_of(id: String) -> String:
	return _icon(_name(str(_entries[id]["component"])))


static func _icon(name: String) -> String:
	var drawn := _APPS[name]
	return _draw(_component(name).get_slice("/", 0), '<defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1">'
		+ '<stop offset="0" stop-color="%s"/>' % drawn[0]
		+ '<stop offset="1" stop-color="%s"/></linearGradient></defs><rect width="100" height="100" fill="url(#g)"/>' % drawn[1]
		+ '<g fill="#ffffff">%s</g>' % drawn[2])


## The picture [param name] of the drawing [param shapes], made once.
static func _draw(name: String, shapes: String) -> String:
	var path := _FOLDER.path_join(name + ".png")
	if not FileAccess.file_exists(path):
		DirAccess.make_dir_recursive_absolute(_FOLDER)
		var image := Image.new()
		image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" width="100" height="100">%s</svg>' % shapes,
			_PIXELS / 100.0)
		image.resize(_PIXELS, _PIXELS)
		image.save_png(path)
	return path
