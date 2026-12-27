# SPDX-License-Identifier: GPL-3.0-or-later
class_name AppsList
extends Control
## The apps and shortcuts the Android console can hold, one line each on a card: its icon, its name, and at the right a
## mark filled for an app on the console, or a chevron for a shortcut, whose arguments stand under its name. One
## control draws the lines in view alone, a device having hundreds of apps. Up and down move the cursor, a held direction
## repeating; a finger dragged scrolls the lines, and lifted on one presses it.

## The line with the cursor is another one.
signal moved
## A finger pressed the line with the cursor.
signal tapped

const _PAD := 20.0
const _LINE := 84.0
const _ICON := 60.0
const _ICON_RADIUS := 14.0
const _ICON_X := 24.0
const _TEXT_X := 108.0
const _NAME_PX := 28.0
const _NOTE_PX := 20.0
const _RIGHT := 28.0
const _MARK := 17.0
const _RADIUS := 17.92
const _CARD_RADIUS := 28.16
const _DRAG_START_PX := 12.0
## The icon of a line, on its longer side.
const _ICON_PIXELS := 128

## The colour of the marks and of the cursor's ring.
var gel := StudioTokens.NEUTRAL:
	set(value):
		gel = value
		if _cursor:
			_cursor.tint = Backdrop.palette.gel(gel)
		queue_redraw()
## The line with the cursor.
var index := 0

var _lines: Array[Line] = []
## The first line in view.
var _first := 0
var _way := HeldDirection.new({&"ui_up": -1, &"ui_down": 1})
var _repeat := CarouselLayout.Repeat.new()
var _icons := ImageReader.new()
## The icons read, by path; none for one that cannot be.
var _textures: Dictionary[String, Texture2D] = {}
var _card: SatinPanel.Backing
var _cursor: SatinPanel.Backing
## The cursor's own item: over the card, under the lines.
var _under := Control.new()
var _ink := Control.new()
var _pressed_at := Vector2.INF
var _dragged := 0.0
var _dragging := false


func _ready() -> void:
	focus_mode = FOCUS_ALL
	add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		set_focus_neighbor(side, ^".")
	add_child(_icons)
	_icons.read.connect(func(path: String, icon: Texture2D) -> void:
		_textures[path] = icon
		_ink.queue_redraw())
	_card = SatinPanel.Backing.new(self, StudioTokens.Look.SATIN)
	for layer: Control in [_under, _ink]:
		layer.mouse_filter = MOUSE_FILTER_IGNORE
		layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		add_child(layer)
	_cursor = SatinPanel.Backing.new(_under, StudioTokens.Look.FOCUS)
	_ink.draw.connect(_draw_lines)
	resized.connect(_place)
	set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and _cursor:
		gel = gel
		_ink.queue_redraw()
	elif what == NOTIFICATION_APPLICATION_PAUSED or (what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()):
		_way.let_go()
		set_process(false)


func _process(delta: float) -> void:
	if _way.held and _repeat.due(delta):
		_step(_way.direction)
		Sounds.play(SoundEffects.Cue.MOVE)


func _gui_input(event: InputEvent) -> void:
	if event.is_action(&"ui_up") or event.is_action(&"ui_down"):
		accept_event()
		if not event.is_echo() and _way.update(event):
			set_process(_way.held)
			if _way.held:
				_repeat.start()
				if _step(_way.direction):
					Sounds.play(SoundEffects.Cue.MOVE)
		return
	var press := event as InputEventMouseButton
	if press and press.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if press.pressed:
			_pressed_at = press.position
			_dragged = 0.0
			_dragging = false
		elif not _dragging and _line_at(_pressed_at) >= 0 and _line_at(_pressed_at) == _line_at(press.position):
			go_to(_line_at(press.position))
			tapped.emit()
	var drag := event as InputEventMouseMotion
	if drag and drag.button_mask & MOUSE_BUTTON_MASK_LEFT:
		accept_event()
		_dragging = _dragging or drag.position.distance_to(_pressed_at) > _DRAG_START_PX
		_dragged += drag.relative.y
		while _dragging and absf(_dragged) >= _LINE:
			var way := -1 if _dragged > 0.0 else 1
			_dragged += way * _LINE
			_scroll_to(_first + way)
			go_to(clampi(index, _first, _first + _in_view() - 1))


## Shows [param lines], the cursor on the line [param at].
func show_lines(lines: Array[Line], at := 0) -> void:
	_lines = lines
	index = clampi(at, 0, maxi(_lines.size() - 1, 0))
	_scroll_to(index - floori(_in_view() / 2.0))
	_place()
	moved.emit()


## The line with the cursor; none when there are none.
func current() -> Line:
	return _lines[index] if index < _lines.size() else null


## The cursor a page of lines further [param way] (-1 up, 1 down).
func turn_page(way: int) -> void:
	var from := index
	go_to(clampi(index + way * (_in_view() - 1), 0, maxi(_lines.size() - 1, 0)))
	if index != from:
		Sounds.play(SoundEffects.Cue.MOVE)


func go_to(line: int) -> void:
	index = line
	_scroll_to(clampi(_first, index - _in_view() + 1, index))
	_place()
	moved.emit()


## Draws the lines again, one of them changed.
func refresh() -> void:
	_ink.queue_redraw()


func _step(way: int) -> bool:
	var to := index + way
	if to < 0 or to >= _lines.size():
		return false
	go_to(to)
	return true


func _scroll_to(first: int) -> void:
	_first = clampi(first, 0, maxi(_lines.size() - _in_view(), 0))


func _in_view() -> int:
	return maxi(int((size.y - 2.0 * _PAD) / _LINE), 1)


func _line_at(point: Vector2) -> int:
	var line := floori((point.y - _PAD) / _LINE)
	return _first + line if line >= 0 and line < _in_view() and _first + line < _lines.size() \
		and point.x >= 0.0 and point.x <= size.x else -1


func _place() -> void:
	_card.place(Rect2(Vector2.ZERO, size), _CARD_RADIUS)
	if _lines.is_empty():
		_cursor.clear()
	else:
		_cursor.place(Rect2(8.0, _PAD + (index - _first) * _LINE + 2.0, size.x - 16.0, _LINE - 4.0), _RADIUS)
	_ink.queue_redraw()


func _draw_lines() -> void:
	var last := mini(_first + _in_view(), _lines.size()) - 1
	for i in range(_first, last + 1):
		_draw_line_of(_lines[i], _PAD + (i - _first) * _LINE, i == index)
		if i < last:
			var y := _PAD + (i - _first + 1) * _LINE
			_ink.draw_line(Vector2(_ICON_X, y), Vector2(size.x - _RIGHT, y), Backdrop.palette.line, 1.0)
	var middle := size.x / 2.0
	if _first > 0:
		FormPaint.chevron(_ink, Vector2(middle, 5.0), Vector2(0.0, 7.0), Vector2(11.0, 0.0), Backdrop.palette.mute, 3.5, false)
	if last < _lines.size() - 1:
		FormPaint.chevron(_ink, Vector2(middle, size.y - 5.0), Vector2(0.0, -7.0), Vector2(11.0, 0.0), Backdrop.palette.mute,
			3.5, false)


func _draw_line_of(line: Line, top: float, on: bool) -> void:
	var middle := top + _LINE / 2.0
	_draw_icon(line, Rect2(_ICON_X, middle - _ICON / 2.0, _ICON, _ICON))
	var room := size.x - _TEXT_X - _RIGHT - 60.0
	var title := StudioText.new(line.title, StudioTokens.Face.JAKARTA_800 if on else StudioTokens.Face.JAKARTA_700, _NAME_PX)
	title.fit(room)
	var ink := Backdrop.palette.mute if line.gone else Backdrop.palette.ink
	if line.note:
		var note := StudioText.new(line.note, StudioTokens.Face.JAKARTA_500, _NOTE_PX)
		note.fit(room)
		var both := title.height + note.height
		title.draw(_ink, Vector2(_TEXT_X, middle - both / 2.0), ink)
		note.draw(_ink, Vector2(_TEXT_X, middle - both / 2.0 + title.height), Backdrop.palette.mute)
	else:
		title.draw(_ink, Vector2(_TEXT_X, middle - title.height / 2.0), ink)
	var mark := Vector2(size.x - _RIGHT - _MARK, middle)
	if line.shortcut:
		FormPaint.chevron(_ink, mark + Vector2(6.0, 0.0), Vector2(-8.0, 0.0), Vector2(0.0, 8.0), Backdrop.palette.mute, 3.5, false)
	elif line.chosen:
		_ink.draw_circle(mark, _MARK, Backdrop.palette.gel(gel), true, -1.0, true)
		_ink.draw_polyline(PackedVector2Array([mark + Vector2(-7.5, 0.5), mark + Vector2(-2.0, 6.0), mark + Vector2(8.0, -5.5)]),
			Color.WHITE, 3.5, true)
	else:
		_ink.draw_circle(mark, _MARK - 1.5, Backdrop.palette.mute, false, 2.5, true)


## The icon of [param line], its corners rounded; asked for the first time it is in view.
func _draw_icon(line: Line, box: Rect2) -> void:
	var path := line.icon
	if path and path not in _textures and not _icons.is_reading(path):
		_icons.request(path, path, line.title, _ICON_PIXELS)
	var icon: Texture2D = _textures.get(path)
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	for corner in 4:
		var centre := box.position + Vector2(box.size.x - _ICON_RADIUS if corner in [0, 1] else _ICON_RADIUS,
			box.size.y - _ICON_RADIUS if corner in [1, 2] else _ICON_RADIUS)
		for step in 7:
			var point := centre + Vector2.from_angle(-PI / 2.0 + (corner + step / 6.0) * PI / 2.0) * _ICON_RADIUS
			points.append(point)
			uvs.append((point - box.position) / box.size)
	if icon:
		_ink.draw_colored_polygon(points, Color(1.0, 1.0, 1.0, 0.45 if line.gone else 1.0), uvs, icon)
	else:
		_ink.draw_colored_polygon(points, Backdrop.palette.line)


## One line: an app of the device, or a shortcut of the console.
class Line:
	extends RefCounted

	var title: String
	var note := ""
	## The file of its icon; empty for none.
	var icon := ""
	## The app it opens, as the plugin names it.
	var component: String
	## The shortcut it is; none for an app.
	var shortcut: AndroidServices.AppShortcut
	var chosen := false
	## Whether the app is not on the device any more.
	var gone := false
