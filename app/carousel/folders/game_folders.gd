# SPDX-License-Identifier: GPL-3.0-or-later
class_name GameFolders
extends RefCounted
## The player's folders ([GameFolder]), in the order they were made. The plugin keeps them as one text it never reads
## ([method written], [method AndroidServices.keep_text]).

## The name of the text, as the plugin keeps it.
const TEXT := &"folders"
const LONGEST_NAME := 60
## The most folders kept.
const MOST := 200

var folders: Array[GameFolder] = []


## The folders [param text] holds; what cannot be read in it is left out.
static func of(text: String) -> GameFolders:
	var read := GameFolders.new()
	var parsed: Variant = JSON.parse_string(text) if text else null
	var kept: Dictionary = parsed if parsed is Dictionary else {}
	var listed: Variant = kept.get("folders")
	var entries: Array = listed if listed is Array else []
	for entry: Variant in entries:
		if entry is Dictionary:
			var held: Dictionary = entry
			var folder := GameFolder.of(held)
			if folder and folder.id > 0 and not read.find(folder.id):
				read.folders.append(folder)
	return read


func written() -> String:
	return JSON.stringify({"folders": folders.map(func(folder: GameFolder) -> Dictionary: return folder.written())})


func find(id: int) -> GameFolder:
	for folder in folders:
		if folder.id == id:
			return folder
	return null


## A new folder named [param named], empty, at the end.
func add(named: String) -> GameFolder:
	var folder := GameFolder.new()
	folder.id = 1
	for each in folders:
		folder.id = maxi(folder.id, each.id + 1)
	folder.name = named.strip_edges().left(LONGEST_NAME)
	folders.append(folder)
	return folder


func remove(folder: GameFolder) -> void:
	folders.erase(folder)


## The folders standing on the Android console's shelf after its apps ([method GameFolder.is_of_apps]) with an app of
## [param library] at least.
func of_apps(library: AndroidServices.Library) -> Array[GameFolder]:
	return folders.filter(func(folder: GameFolder) -> bool:
		return folder.is_of_apps() and not folder.shown(library).is_empty())
