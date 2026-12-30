# SPDX-License-Identifier: GPL-3.0-or-later
class_name ShelfLooks
extends RefCounted
## The looks the player gave the shelves: how the games of each console stand ([ShelfLook]), by platform id, how those
## of the folders do ([constant FOLDERS]), and what the tiles of the Android apps are made of ([TileFinish]). The
## plugin keeps them as one text it never reads ([method written], [method AndroidServices.keep_text]).

## The name of the text, as the plugin keeps it.
const TEXT := &"looks"
## What the look shared by every folder is kept under: no platform has this id.
const FOLDERS := "folders"

var finish := TileFinish.new()

var _shelves: Dictionary[String, ShelfLook] = {}


## The looks [param text] holds; what cannot be read in it is left as it starts.
static func of(text: String) -> ShelfLooks:
	var looks := ShelfLooks.new()
	var parsed: Variant = JSON.parse_string(text) if text else null
	if parsed is not Dictionary:
		return looks
	var kept: Dictionary = parsed
	var shelves: Variant = kept.get("shelves")
	if shelves is Dictionary:
		var by_id: Dictionary = shelves
		for id: Variant in by_id:
			if by_id[id] is Dictionary:
				var entry: Dictionary = by_id[id]
				looks._shelves[str(id)] = ShelfLook.of(entry)
	var tile: Variant = kept.get("tile")
	if tile is Dictionary:
		var values: Dictionary = tile
		looks.finish = TileFinish.of(values)
	return looks


func written() -> String:
	var shelves := {}
	for id in _shelves:
		if not _shelves[id].is_plain():
			shelves[id] = _shelves[id].written()
	return JSON.stringify({"shelves": shelves, "tile": finish.written()})


## The look of the shelf [param id] (a platform id, or [constant FOLDERS]), the one to change.
func shelf(id: String) -> ShelfLook:
	if id not in _shelves:
		_shelves[id] = ShelfLook.new()
	_shelves[id].mixed = id == FOLDERS
	return _shelves[id]
