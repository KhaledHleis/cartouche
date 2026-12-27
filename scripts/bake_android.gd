# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## Models the Android console and the medium of its apps, both Cartouche's own: every part is a rounded slab, written as
## a mesh file (`app/carousel/consoles/android/meshes/<part>.res`, `app/carousel/media/app_tile/app_tile_<part>.res`) in
## the app's units. Their scenes, colours and seat are written by hand beside them. Run it after changing a size, then
## the console's fingerprint and its plinth pictures (docs/adding-a-launch-animation.md, "The fingerprint"):
##   godot --headless --path app -s "$PWD/scripts/godot_tool.gd" -- "$PWD/scripts/bake_android.gd"

const MM := MeshBuilder.UNITS_PER_MM
const CONSOLE := "res://carousel/consoles/android/meshes/%s.res"
const TILE := "res://carousel/media/app_tile/app_tile_%s.res"
## The steps of a quarter turn: of an outline's corner, then of the round of an edge.
const FINE := Vector2i(8, 4)
const PLAIN := Vector2i(5, 2)
## The screen's icons, by colour: their places on it, in columns and rows from its lower left.
const ICONS: Dictionary[String, Array] = {
	"icons_blue": [Vector2i(0, 0), Vector2i(2, 1)],
	"icons_green": [Vector2i(1, 0), Vector2i(3, 1)],
	"icons_yellow": [Vector2i(2, 0), Vector2i(0, 1)],
	"icons_red": [Vector2i(3, 0), Vector2i(1, 1)],
}

var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _faces := PackedInt32Array()


func _ready() -> void:
	for path: String in [CONSOLE, TILE]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	_slab(Vector3(74, 156, 9), 13, 2.6, Vector3.ZERO, Basis(), FINE)
	_save(CONSOLE % "body")
	_slab(Vector3(68.4, 150.4, 1), 10.2, 0.3, Vector3(0, 0, 4.5))
	_save(CONSOLE % "glass")
	_slab(Vector3(64, 146, 0.4), 8, 0.1, Vector3(0, 0, 5))
	_save(CONSOLE % "screen")
	for icons in ICONS:
		for place: Vector2i in ICONS[icons]:
			_slab(Vector3(10.5, 10.5, 0.4), 3, 0.1, Vector3(-21.6 + 14.4 * place.x, -58.0 + 17.0 * place.y, 5.2))
		_save(CONSOLE % icons)
	_slab(Vector3(3.6, 3.6, 0.4), 1.79, 0.1, Vector3(0, 67, 5.2))
	_save(CONSOLE % "front_camera")
	var side := Basis(Vector3.UP, PI / 2)
	_slab(Vector3(2.8, 22, 2.4), 1.3, 0.5, Vector3(36.8, 50, 0), side)
	_save(CONSOLE % "volume")
	# On its own pivot: the launch presses it.
	_slab(Vector3(2.8, 13, 2.4), 1.3, 0.5, Vector3.ZERO, side)
	_save(CONSOLE % "power")
	_slab(Vector3(30, 30, 2.4), 8, 0.8, Vector3(-16, 56, -5.2))
	_save(CONSOLE % "camera")
	for lens: Vector2 in [Vector2(-23, 63), Vector2(-9, 63), Vector2(-23, 49)]:
		_slab(Vector3(10, 10, 1.2), 4.9, 0.3, Vector3(lens.x, lens.y, -6.4))
	_save(CONSOLE % "lenses")

	_slab(Vector3(40, 40, 5), 9.6, 1, Vector3.ZERO, Basis(), FINE)
	_save(TILE % "shell")
	_slab(Vector3(37.6, 37.6, 0.1), 8.6, 0.02, Vector3(0, 0, 2.52), Basis(), Vector2i(FINE.x, 1))
	_save(TILE % "label")
	get_tree().quit()


## Adds a slab of [param size] millimetres centred on [param centre], turned by [param turned]: its outline's corners of
## radius [param corner], its edges rounded by [param edge], each round drawn in [param steps].
func _slab(size: Vector3, corner: float, edge: float, centre := Vector3.ZERO, turned := Basis(),
		steps := PLAIN) -> void:
	var first := _points.size()
	var around := 4 * (steps.x + 1)
	var rings := 2 * (steps.y + 1)
	for ring in rings:
		var front := ring > steps.y
		# From the back's rim out to the side, then from the side in to the front's.
		var step := ring - (steps.y + 1 if front else steps.y)
		var lift := PI / 2 * step / steps.y
		var inset := edge * (1.0 - cos(lift))
		var depth := (size.z / 2 - edge) * (1.0 if front else -1.0) + edge * sin(lift)
		for at in around:
			var quarter := floori(at / float(steps.x + 1))
			var angle := PI / 2 * (quarter + (at % (steps.x + 1)) / float(steps.x))
			var way := Vector2.from_angle(angle)
			var middle := Vector2(size.x / 2 - corner, size.y / 2 - corner) \
				* Vector2(1 if quarter in [0, 3] else -1, 1 if quarter < 2 else -1)
			var place := middle + way * (corner - inset)
			_points.append((turned * Vector3(place.x, place.y, depth) + centre) * MM)
			_normals.append(turned * Vector3(way.x * cos(lift), way.y * cos(lift), sin(lift)).normalized())
	for ring in rings - 1:
		for at in around:
			var a := first + ring * around + at
			var b := first + ring * around + (at + 1) % around
			_faces.append_array([a, a + around, b, b, a + around, b + around])
	for front: bool in [false, true]:
		var rim := first + (rings - 1) * around if front else first
		var hub := _points.size()
		_points.append((turned * Vector3(0, 0, size.z / 2 * (1.0 if front else -1.0)) + centre) * MM)
		_normals.append(turned * Vector3(0, 0, 1.0 if front else -1.0))
		for at in around:
			var pair := [rim + (at + 1) % around, rim + at] if front else [rim + at, rim + (at + 1) % around]
			_faces.append_array([hub, pair[0], pair[1]])


## Writes what was added as the mesh file [param path], its UVs over its bounds, as a label is drawn, and starts anew.
func _save(path: String) -> void:
	var box := AABB(_points[0], Vector3.ZERO)
	for point in _points:
		box = box.expand(point)
	var uvs := PackedVector2Array()
	for point in _points:
		uvs.append(Vector2((point.x - box.position.x) / box.size.x, (box.end.y - point.y) / box.size.y))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = _faces
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	ResourceSaver.save(mesh, path)
	print("%s: %d triangles" % [path.get_file(), floori(_faces.size() / 3.0)])
	_points.clear()
	_normals.clear()
	_faces.clear()
