# SPDX-License-Identifier: GPL-3.0-or-later
class_name ShelfLook
extends RefCounted
## How the games of one console stand on their shelf, as the player set it: the size of their models and the room from
## one to the next, both a part of what Cartouche gives them.

## The lowest, the highest, a slider's step and the start of each, in percent.
const SIZE := Vector4(40.0, 160.0, 2.0, 100.0)
const SPACING := Vector4(50.0, 220.0, 5.0, 100.0)

var size := 1.0
var spacing := 1.0
## Whether the games stand one beside the other all the same way, whatever their media: a folder mixes them.
var mixed := false


static func of(kept: Dictionary) -> ShelfLook:
	var look := ShelfLook.new()
	look.size = _held(kept.get("size"), SIZE)
	look.spacing = _held(kept.get("spacing"), SPACING)
	return look


func written() -> Dictionary:
	return {"size": roundi(size * 100.0), "spacing": roundi(spacing * 100.0)}


func is_plain() -> bool:
	return is_equal_approx(size, 1.0) and is_equal_approx(spacing, 1.0)


func reset() -> void:
	size = 1.0
	spacing = 1.0


static func _held(value: Variant, along: Vector4) -> float:
	if value is not float and value is not int:
		return along.w / 100.0
	var percent: float = value
	return clampf(percent, along.x, along.y) / 100.0
