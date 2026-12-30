# SPDX-License-Identifier: GPL-3.0-or-later
class_name TileGrid
extends Control
## Pictures with their names in rows, as a phone shows its apps: the device's apps ([AllAppsScreen]), the player's
## folders ([FoldersScreen]) and the games to put in one ([FolderGamesScreen]). One control draws the rows in view
## alone, a library having thousands of games. The directions move the cursor, repeating while held; a finger dragged
## scrolls the rows, and lifted on a tile presses it.

## The tile with the cursor is another one.
signal moved
## A finger pressed the tile with the cursor.
signal tapped

const COLUMNS := 6
## The symbol of the apps, drawn as nine dots.
const ALL := "all"
const _CELL := Vector2(200.0, 208.0)
const _PICTURE := 124.0
const _PICTURE_TOP := 16.0
const _RADIUS := 27.0
const _CURSOR_RADIUS := 24.0
const _NAME_PX := 21.0
const _NOTE_PX := 16.0
const _BIG_PX := 46.0
const _MARK := 17.0
## What four pictures leave between them and round them on a folder's plate.
const _GAP := 9.0
const _DRAG_START_PX := 12.0
## A picture read, on its longer side.
const _PIXELS := 256

## The colour of the marks and of the cursor's ring.
var gel := StudioTokens.NEUTRAL:
	set(value):
		gel = value
		if _cursor:
			_cursor.tint = Backdrop.palette.gel(gel)
		queue_redraw()
## The tile with the cursor.
var index := 0

var _tiles: Array[Tile] = []
## The first row in view.
var _first := 0
var _across := HeldDirection.new({&"ui_left": -1, &"ui_right": 1})
var _down := HeldDirection.new({&"ui_up": -1, &"ui_down": 1})
## The direction held, in tiles; none when still.
var _going := 0
var _repeat := CarouselLayout.Repeat.new()
var _reader := ImageReader.new()
## The pictures read, by path; none for one that cannot be.
var _pictures: Dictionary[String, Texture2D] = {}
var _cursor: SatinPanel.Backing
var _ink := Control.new()
var _pressed_at := Vector2.INF
var _dragged := 0.0
var _dragging := false


func _ready() -> void:
	focus_mode = FOCUS_ALL
	add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		set_focus_neighbor(side, ^".")
	add_child(_reader)
	_reader.read.connect(func(path: String, picture: Texture2D) -> void:
		_pictures[path] = picture
		_ink.queue_redraw())
	_cursor = SatinPanel.Backing.new(self, StudioTokens.Look.FOCUS)
	_ink.mouse_filter = MOUSE_FILTER_IGNORE
	_ink.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_ink)
	_ink.draw.connect(_draw_tiles)
	resized.connect(_place)
	set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and _cursor:
		gel = gel
		_ink.queue_redraw()
	elif what == NOTIFICATION_APPLICATION_PAUSED or (what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()):
		_across.let_go()
		_down.let_go()
		_going = 0
		set_process(false)


func _process(delta: float) -> void:
	if _going != 0 and _repeat.due(delta):
		_step(_going)


func _gui_input(event: InputEvent) -> void:
	var way := event.is_action(&"ui_left") or event.is_action(&"ui_right") or event.is_action(&"ui_up") or event.is_action(&"ui_down")
	if way:
		accept_event()
		if event.is_echo():
			return
		var pushed := false
		if _across.update(event):
			pushed = _across.held
			_going = _across.direction if pushed else 0
		if _down.update(event):
			pushed = pushed or _down.held
			_going = _down.direction * COLUMNS if _down.held else 0
		set_process(_going != 0)
		if pushed:
			_repeat.start()
			_step(_going)
		return
	var press := event as InputEventMouseButton
	if press and press.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if press.pressed:
			_pressed_at = press.position
			_dragged = 0.0
			_dragging = false
		elif not _dragging and _tile_at(_pressed_at) >= 0 and _tile_at(_pressed_at) == _tile_at(press.position):
			go_to(_tile_at(press.position))
			tapped.emit()
	var drag := event as InputEventMouseMotion
	if drag and drag.button_mask & MOUSE_BUTTON_MASK_LEFT:
		accept_event()
		_drag(drag)


## Shows [param tiles], the cursor on the tile [param at].
func show_tiles(tiles: Array[Tile], at := 0) -> void:
	_tiles = tiles
	index = clampi(at, 0, maxi(_tiles.size() - 1, 0))
	_scroll_to(_row_of(index) - floori(_in_view() / 2.0))
	_place()
	moved.emit()


## The tile with the cursor; none when there are none.
func current() -> Tile:
	return _tiles[index] if index < _tiles.size() else null


## The cursor a page of rows further [param way] (-1 up, 1 down).
func turn_page(way: int) -> void:
	var from := index
	go_to(clampi(index + way * _in_view() * COLUMNS, 0, maxi(_tiles.size() - 1, 0)))
	if index != from:
		Sounds.play(SoundEffects.Cue.MOVE)


func go_to(tile: int) -> void:
	index = tile
	_scroll_to(clampi(_first, _row_of(index) - _in_view() + 1, _row_of(index)))
	_place()
	moved.emit()


## Draws the tiles again, one of them changed.
func refresh() -> void:
	_ink.queue_redraw()


func _step(by: int) -> void:
	var to := index + by
	# Down from a row whose next one is shorter goes to its last tile.
	if by == COLUMNS and to >= _tiles.size() and _row_of(index) < _row_of(_tiles.size() - 1):
		to = _tiles.size() - 1
	if to < 0 or to >= _tiles.size():
		return
	go_to(to)
	Sounds.play(SoundEffects.Cue.MOVE)


func _drag(drag: InputEventMouseMotion) -> void:
	_dragging = _dragging or drag.position.distance_to(_pressed_at) > _DRAG_START_PX
	_dragged += drag.relative.y
	while _dragging and absf(_dragged) >= _CELL.y / 2.0:
		var way := -1 if _dragged > 0.0 else 1
		_dragged += way * _CELL.y / 2.0
		_scroll_to(_first + way)
		var row := clampi(_row_of(index), _first, _first + _in_view() - 1)
		go_to(mini(row * COLUMNS + index % COLUMNS, _tiles.size() - 1))


func _row_of(tile: int) -> int:
	return floori(float(tile) / COLUMNS)


func _scroll_to(row: int) -> void:
	_first = clampi(row, 0, maxi(_row_of(_tiles.size() - 1) + 1 - _in_view(), 0))


func _in_view() -> int:
	return maxi(int(size.y / _CELL.y), 1)


func _left() -> float:
	return (size.x - COLUMNS * _CELL.x) / 2.0


func _box_of(tile: int) -> Rect2:
	return Rect2(Vector2(_left() + tile % COLUMNS * _CELL.x, (_row_of(tile) - _first) * _CELL.y), _CELL)


func _tile_at(point: Vector2) -> int:
	var column := floori((point.x - _left()) / _CELL.x)
	var row := floori(point.y / _CELL.y)
	var tile := (_first + row) * COLUMNS + column
	return tile if column >= 0 and column < COLUMNS and row >= 0 and row < _in_view() and tile < _tiles.size() else -1


func _place() -> void:
	if _tiles.is_empty():
		_cursor.clear()
	else:
		_cursor.place(_box_of(index).grow(-5.0), _CURSOR_RADIUS)
	_ink.queue_redraw()


func _draw_tiles() -> void:
	var last := mini((_first + _in_view()) * COLUMNS, _tiles.size())
	for tile in range(_first * COLUMNS, last):
		_draw_tile(_tiles[tile], _box_of(tile), tile == index)
	var middle := size.x / 2.0
	if _first > 0:
		FormPaint.chevron(_ink, Vector2(middle, -12.0), Vector2(0.0, 7.0), Vector2(11.0, 0.0), Backdrop.palette.mute, 3.5, false)
	if last < _tiles.size():
		FormPaint.chevron(_ink, Vector2(middle, _in_view() * _CELL.y + 12.0), Vector2(0.0, -7.0), Vector2(11.0, 0.0),
			Backdrop.palette.mute, 3.5, false)


func _draw_tile(tile: Tile, box: Rect2, on: bool) -> void:
	var picture := Rect2(box.position + Vector2((box.size.x - _PICTURE) / 2.0, _PICTURE_TOP), Vector2.ONE * _PICTURE)
	if tile.symbol:
		_draw_plate(picture, Color(Backdrop.palette.ink, 0.1))
		if tile.symbol == ALL:
			for dot in 9:
				var at := Vector2(dot % 3 - 1, floori(dot / 3.0) - 1) * _PICTURE * 0.2
				_ink.draw_circle(picture.get_center() + at, _PICTURE * 0.055, Backdrop.palette.ink, true, -1.0, true)
		else:
			_draw_big(tile.symbol, picture)
	elif tile.inside:
		_draw_plate(picture, Color(Backdrop.palette.ink, 0.12))
		var side := (_PICTURE - 3.0 * _GAP) / 2.0
		for at in mini(tile.inside.size(), 4):
			var corner := picture.position + Vector2.ONE * _GAP + Vector2(at % 2, floori(at / 2.0)) * (side + _GAP)
			_draw_picture(tile.inside[at], Rect2(corner, Vector2.ONE * side), _RADIUS * 0.5, 1.0)
	else:
		_draw_picture(tile.picture, picture, _RADIUS, 0.45 if tile.gone else 1.0)
	var room := box.size.x - 24.0
	var title := StudioText.new(tile.title, StudioTokens.Face.JAKARTA_800 if on else StudioTokens.Face.JAKARTA_700, _NAME_PX)
	title.fit(room)
	var top := picture.end.y + 8.0
	title.draw(_ink, Vector2(box.get_center().x - title.width / 2.0, top), Backdrop.palette.mute if tile.gone else Backdrop.palette.ink)
	if tile.note:
		var note := StudioText.new(tile.note, StudioTokens.Face.JAKARTA_500, _NOTE_PX)
		note.fit(room)
		note.draw(_ink, Vector2(box.get_center().x - note.width / 2.0, top + title.height - 3.0), Backdrop.palette.mute)
	if tile.marked:
		var mark := picture.position + Vector2(picture.size.x - 5.0, 5.0)
		_ink.draw_circle(mark, _MARK + 3.0, Color.WHITE, true, -1.0, true)
		_ink.draw_circle(mark, _MARK, Backdrop.palette.gel(gel), true, -1.0, true)
		_ink.draw_polyline(PackedVector2Array([mark + Vector2(-7.5, 0.5), mark + Vector2(-2.0, 6.0), mark + Vector2(8.0, -5.5)]),
			Color.WHITE, 3.5, true)


## [param shown] whole in [param box], its corners rounded; on a plate with its first letter without a picture.
func _draw_picture(shown: Picture, box: Rect2, radius: float, alpha: float) -> void:
	var path := shown.path
	if path and path not in _pictures and not _reader.is_reading(path):
		_reader.request(path, path, shown.name, _PIXELS)
	var texture: Texture2D = _pictures.get(path)
	if not texture:
		_draw_plate(box, Color(Backdrop.palette.gel(shown.gel), 0.85 * alpha), radius)
		if not path:
			_draw_big(shown.name.left(1).to_upper(), box, Color.WHITE)
		return
	var wide := texture.get_size()
	var fitted := wide * minf(box.size.x / wide.x, box.size.y / wide.y)
	_draw_plate(Rect2(box.get_center() - fitted / 2.0, fitted), Color(1.0, 1.0, 1.0, alpha), radius, texture)


func _draw_big(letter: String, box: Rect2, ink := Backdrop.palette.ink) -> void:
	var text := StudioText.new(letter, StudioTokens.Face.JAKARTA_800, _BIG_PX * box.size.x / _PICTURE)
	text.draw(_ink, box.get_center() - Vector2(text.width, text.height) / 2.0, ink)


func _draw_plate(box: Rect2, color: Color, radius := _RADIUS, texture: Texture2D = null) -> void:
	radius = minf(radius, minf(box.size.x, box.size.y) / 2.0)
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	for corner in 4:
		var centre := box.position + Vector2(box.size.x - radius if corner in [0, 1] else radius,
			box.size.y - radius if corner in [1, 2] else radius)
		for step in 9:
			var point := centre + Vector2.from_angle(-PI / 2.0 + (corner + step / 8.0) * PI / 2.0) * radius
			points.append(point)
			uvs.append((point - box.position) / box.size)
	if texture:
		_ink.draw_colored_polygon(points, color, uvs, texture)
	else:
		_ink.draw_colored_polygon(points, color)


## The picture of a game or of an app.
class Picture:
	extends RefCounted

	## The file of the picture; empty for none.
	var path: String
	## What it shows, whose first letter stands for a missing picture on a plate of [member gel].
	var name: String
	var gel: Color

	func _init(file: String, of: String, plate := StudioTokens.NEUTRAL) -> void:
		path = file
		name = of
		gel = plate


## One tile: an app, a game, a folder showing what it holds, or a symbol for what is none.
class Tile:
	extends RefCounted

	var title: String
	var note := ""
	## What its owner knows it by.
	var id := ""
	var picture := Picture.new("", "")
	## The pictures of what a folder holds, four at most drawn; none for no folder.
	var inside: Array[Picture] = []
	## Drawn large instead of a picture: a plus.
	var symbol := ""
	## Whether it carries the tick.
	var marked := false
	## Whether what it shows is not there any more.
	var gone := false
