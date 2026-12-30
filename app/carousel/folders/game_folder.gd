# SPDX-License-Identifier: GPL-3.0-or-later
class_name GameFolder
extends RefCounted
## One of the player's folders: games of any console and apps, in the order they were put in, named by their id. A game
## may be in several folders; one that is not in the library now (its card is out) stays in, and shows again once back.

var id := 0
var name := ""
var games: Array[String] = []


## The folder [param kept] holds; none when it is no folder.
static func of(kept: Dictionary) -> GameFolder:
	var number: Variant = kept.get("id")
	var held: Variant = kept.get("games")
	if number is not float or held is not Array:
		return null
	var folder := GameFolder.new()
	var whole: float = number
	folder.id = roundi(whole)
	folder.name = str(kept.get("name", "")).left(GameFolders.LONGEST_NAME)
	var listed: Array = held
	for game: Variant in listed:
		if game is String and game not in folder.games:
			folder.games.append(game)
	return folder


func written() -> Dictionary:
	return {"id": id, "name": name, "games": games}


func holds(game_id: String) -> bool:
	return game_id in games


## Puts [param game_id] in, or takes it out when it is in; whether it is in now.
func toggle(game_id: String) -> bool:
	if holds(game_id):
		games.erase(game_id)
		return false
	games.append(game_id)
	return true


## The games of [param library] in the folder, in its order; those the library does not have now are left out.
func shown(library: AndroidServices.Library) -> Array[AndroidServices.Game]:
	var by_id: Dictionary[String, AndroidServices.Game] = {}
	for shelf in library.shelves:
		for game in shelf.games:
			by_id[game.id] = game
	var found: Array[AndroidServices.Game] = []
	for game_id in games:
		if game_id in by_id:
			found.append(by_id[game_id])
	return found


## Whether it holds apps of the Android console and nothing else: it stands on that console's shelf too.
func is_of_apps() -> bool:
	return not games.is_empty() and games.all(func(game_id: String) -> bool: return game_id.begins_with(AppsScreen.PLATFORM + "/"))
