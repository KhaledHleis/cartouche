# SPDX-License-Identifier: GPL-3.0-or-later
class_name FolderTile
extends RefCounted
## A folder of Android apps ([method GameFolder.is_of_apps]) on that console's shelf: a tile after its apps, its icon
## made of the first four apps' own. The row takes it for a game of the console, which no library holds: whoever acts on
## the selected game asks first whether it is one ([method is_one]).

const _ID := "folder/"
const _FOLDER := "user://folder-icons"
const _PIXELS := 512
const _ICON := 208
const _GAP := 32
const _CORNER := 48
const _PLATE := Color(0.90, 0.91, 0.94)


static func is_one(game: AndroidServices.Game) -> bool:
	return game.id.begins_with(_ID)


## The id of the folder [param game] stands for.
static func folder_of(game: AndroidServices.Game) -> int:
	return game.id.trim_prefix(_ID).to_int()


static func of(folder: GameFolder) -> AndroidServices.Game:
	return AndroidServices.Game.new({"id": _ID + str(folder.id), "platform_id": AppsScreen.PLATFORM, "title": folder.name,
		"medium": "app_tile"})


## The icon of [param folder], from the first four of [param icons] (the files of its apps' icons): drawn once, then
## kept until what it holds changes.
static func art(folder: GameFolder, icons: PackedStringArray) -> AndroidServices.Art:
	var drawn := icons.slice(0, 4)
	var stamps := Array(drawn).map(func(icon: String) -> String: return "%s@%d" % [icon, FileAccess.get_modified_time(icon)])
	var path := _FOLDER.path_join("%d-%x.png" % [folder.id, hash(stamps)])
	if not FileAccess.file_exists(path):
		_forget(folder.id)
		DirAccess.make_dir_recursive_absolute(_FOLDER)
		_draw(drawn).save_png(path)
	return AndroidServices.Art.new({"game_id": _ID + str(folder.id), "path": path})


## Deletes the icons [param folder_id] had before.
static func _forget(folder_id: int) -> void:
	for file in DirAccess.get_files_at(_FOLDER):
		if file.begins_with("%d-" % folder_id):
			DirAccess.remove_absolute(_FOLDER.path_join(file))


static func _draw(icons: PackedStringArray) -> Image:
	var plate := Image.create_empty(_PIXELS, _PIXELS, false, Image.FORMAT_RGBA8)
	plate.fill(_PLATE)
	var mask := _rounded()
	for at in icons.size():
		var icon := Image.load_from_file(icons[at])
		if not icon or icon.is_empty():
			continue
		icon.convert(Image.FORMAT_RGBA8)
		icon.resize(_ICON, _ICON, Image.INTERPOLATE_LANCZOS)
		var corner := Vector2i(at % 2, floori(at / 2.0)) * (_ICON + _GAP) + Vector2i.ONE * _GAP
		# Over its own copy on the plate's colour: an icon's own clear corners stay clear.
		var cut := Image.create_empty(_ICON, _ICON, false, Image.FORMAT_RGBA8)
		cut.blit_rect_mask(icon, mask, Rect2i(0, 0, _ICON, _ICON), Vector2i.ZERO)
		plate.blend_rect(cut, Rect2i(0, 0, _ICON, _ICON), corner)
	return plate


## A square of [constant _ICON] pixels, its corners rounded and clear.
static func _rounded() -> Image:
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d"><rect width="%d" height="%d" rx="%d" fill="#fff"/></svg>'
	var mask := Image.new()
	mask.load_svg_from_string(svg % [_ICON, _ICON, _ICON, _ICON, _CORNER])
	mask.convert(Image.FORMAT_RGBA8)
	return mask
