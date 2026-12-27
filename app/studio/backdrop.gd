# SPDX-License-Identifier: GPL-3.0-or-later
class_name Backdrop
extends RefCounted
## The backdrop behind every screen, as the settings chose it: its theme, the wall drawn in it, and whether it moves. One
## place holds it: [member palette], the theme's values every drawing reads. Showing another theme or wall, or turning
## the motion on or off, changes the project theme's items it names, then the theme tells every control at once
## ([constant Control.NOTIFICATION_THEME_CHANGED]): a control drawn from the palette is drawn again, and one keeping
## something made from it ([SatinPanel.Backing], a material, a texture) makes it again then.

## Each theme the settings offer, by the name the plugin stores it under, and its name on screen. `device` is
## Light or Dark as the system's theme is, followed while the app runs; every other one draws the palette of its name
## ([method palette_of]). The core's `Backdrop` enum lists the same, and [enum StudioTokens.Scheme] then
## [TintedSchemes] all but `device`, in this order (`backdrop_test.gd`).
const NAMES: Dictionary[StringName, String] = {&"light": "Light", &"dark": "Dark", &"light_grey": "Light grey",
	&"anthracite": "Anthracite", &"midnight": "Midnight", &"pine": "Pine", &"plum": "Plum", &"blossom": "Blossom",
	&"mint": "Mint", &"device": "Like the device"}

## The backdrop chosen, a key of [constant NAMES].
static var choice := &"light"
## The wall drawn in it: the theme's own, or a shader's.
static var wall := ShaderWall.new()
## The player's own shader drawn over the theme in that wall's place; none: the wall.
static var own: OwnShader
## What draws [member own].
static var canvas: GlslCanvas
## What the chip's compiler said against the last shader it refused, for the traces.
static var refusal := ""
## Whether it moves behind the screens: the pixel veil over the theme's own wall, or the shader's wall. A fresh
## install's backdrop is shown until the stored one is read, before the first frame.
static var veil := true
## The values of the backdrop shown.
static var palette := Palette.of(StudioTokens.Scheme.LIGHT)
## Whether the system's theme is dark, as `device` reads it; a test stands in for the system with its own.
static var system_dark := func() -> bool: return DisplayServer.is_dark_mode()
## The theme's items as the project's theme file has them, for the light backdrop: read before the first change.
static var _theme_as_made: Dictionary[String, Color] = {}


## Shows [param chosen] (a key of [constant NAMES]), [param moving] or still, with the wall [param drawn] (none: the
## one shown), on every screen at once; nothing is drawn again when all are as shown. Returns what shows, for the traces.
static func show(chosen: StringName, moving: bool, drawn: ShaderWall = null) -> String:
	choice = chosen
	var shown := palette_of(chosen)
	var wall_shown := drawn if drawn else wall
	var said := "%s, %s, %s" % [chosen, wall_shown.wall_gradient, "moving" if moving else "still"]
	if shown == palette and moving == veil and wall_shown.same_as(wall):
		return said
	wall = wall_shown
	palette = shown
	veil = moving
	RenderingServer.set_default_clear_color(palette.clear)
	var theme := ThemeDB.get_project_theme()
	theme.set_block_signals(true)
	if _theme_as_made.is_empty():
		for scheme: Dictionary in StudioTokens.SCHEMES:
			for item: String in scheme[&"theme"]:
				_theme_as_made[item] = theme.get_indexed(_path(item))
	for item: String in _theme_as_made:
		theme.set_indexed(_path(item), palette.theme.get(item, _theme_as_made[item]))
	theme.set_block_signals(false)
	theme.emit_changed()
	return said


## The palette [param chosen] draws, the one of its name: `device` follows the system's light or dark theme.
static func palette_of(chosen: StringName) -> Palette:
	if chosen == &"device":
		return Palette.of(StudioTokens.Scheme.DARK if system_dark.call() else StudioTokens.Scheme.LIGHT)
	return Palette.named(chosen)


## Shows the player's shader [param shader] on every screen at once, or the wall again (none). Returns why it cannot be
## shown, what was shown staying, or nothing: a shader the chip refuses never replaces one that works.
static func show_own(shader: OwnShader) -> String:
	var drawn: GlslCanvas
	if shader:
		var read := shader.glsl()
		if read.problem:
			return read.problem
		drawn = GlslCanvas.new()
		if not drawn.compile(read, DisplayServer.window_get_size()):
			refusal = drawn.said
			return "This shader does not work on this device"
	var before := canvas
	own = shader
	canvas = drawn
	Cyclorama.show_own()
	if before:
		before.release()
	return ""


## Whether the baked studio is the wall shown, with its lights: the rail lays its pool on it alone.
static func shows_studio() -> bool:
	return palette.wall == &"studio" and not wall.is_drawn() and not own


## Shows the device's theme again when it changed and the backdrop follows it.
static func follow_system() -> String:
	return show(choice, veil)


## [param item] as a property path of the theme: a colour's own, or a flat box's and then its property.
static func _path(item: String) -> NodePath:
	return NodePath(item if item.count("/") == 2 else "%s:%s" % [item.get_base_dir(), item.get_file()])
