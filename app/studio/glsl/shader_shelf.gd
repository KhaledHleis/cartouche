# SPDX-License-Identifier: GPL-3.0-or-later
class_name ShaderShelf
extends RefCounted
## The background shaders the player brought in and their variations, in the order they came, and the one shown. The
## plugin keeps them as one text ([method written]).

## The most shaders kept.
const MOST := 200

## The player's shelf, read as the app starts.
static var current := ShaderShelf.new()

static var _numbered := RegEx.create_from_string("^(.*\\S)\\s+(\\d+)$")

var shaders: Array[OwnShader] = []
## The one shown; none: the wall the settings chose.
var shown: OwnShader


## The shelf [param text] holds; what cannot be read in it is left out.
static func of(text: String) -> ShaderShelf:
	var shelf := ShaderShelf.new()
	if text.is_empty():
		return shelf
	var parsed: Variant = JSON.parse_string(text)
	var kept: Dictionary = parsed if parsed is Dictionary else {}
	var listed: Variant = kept.get("shaders")
	var entries: Array = listed if listed is Array else []
	for entry: Variant in entries:
		if entry is Dictionary:
			var held: Dictionary = entry
			var shader := OwnShader.of(held)
			if shader.source and shader.id > 0 and not shelf.find(shader.id):
				shelf.shaders.append(shader)
	var chosen: Variant = kept.get("shown", 0)
	if chosen is float:
		var number: float = chosen
		shelf.shown = shelf.find(roundi(number))
	return shelf


func written() -> String:
	return JSON.stringify({"shown": shown.id if shown else 0,
		"shaders": shaders.map(func(shader: OwnShader) -> Dictionary: return shader.to_wire())})


func find(id: int) -> OwnShader:
	for shader in shaders:
		if shader.id == id:
			return shader
	return null


## Puts [param shader] at the end of the shelf, under [param named] or that name and the next number free.
func add(shader: OwnShader, named: String) -> void:
	shader.id = 1
	for each in shaders:
		shader.id = maxi(shader.id, each.id + 1)
	shader.name = free_name(named)
	shaders.append(shader)


func remove(shader: OwnShader) -> void:
	shaders.erase(shader)
	if shown == shader:
		shown = null


## [param named] when no shader has it, else its next number: "Wax", "Wax 2", "Wax 3".
func free_name(named: String) -> String:
	named = named.strip_edges().left(40)
	var taken := shaders.map(func(shader: OwnShader) -> String: return shader.name)
	if named not in taken:
		return named
	var numbered := _numbered.search(named)
	var base := numbered.get_string(1) if numbered else named
	var number := 2
	while "%s %d" % [base, number] in taken:
		number += 1
	return "%s %d" % [base, number]
