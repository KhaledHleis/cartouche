# Adding a theme or a background

The settings card (Y) has two choices: **Theme**, the colours of every screen, and **Background**, what moves behind
them: the theme's own wall, or a gradient and a pattern drawn by a shader.

## A gradient, a pattern or a palette of the background

`app/studio/shader_wall.gd` lists them (`ShaderWall`), `app/studio/shader_wall.gdshader` draws them, `Cyclorama` shows
them. The shader says how much of one colour lies over the other at each point, never a colour: `ShaderWall.paint` picks
the colours for the theme shown, light or dark, so the text stays readable.

1. **Draw it.** A gradient or a pattern is one function of the shader, from 0 to 1, and its case in the shader's
   fragment function, by its place in its list. A palette is two hues in `ShaderWall._HUES`.
2. **Name it.** One entry at the end of `GRADIENTS`, `PATTERNS` or `COLOURS`, its name in every `.po` file, and one entry
   in the same place of the core's enum (`WallGradient`, `WallPattern` or `WallColour` in `Settings.kt`). Run the core's
   tests and copy `desktop.json` as for a theme, below.
3. **Check.** `GODOT=$GODOT scripts/test_godot.sh res://test/studio res://test/screens`, then run the app with
   `--wall-gradient=<key>` or `--wall-pattern=<key>`, on a light and a dark theme, and look for SHADER ERROR.

## A theme

A theme is one scheme of the design's values, or a scheme tinted: `TintedSchemes` (`app/studio/tinted_schemes.gd`) keeps
every lightness of a scheme and gives it a hue, a wall and veil colours, in one entry. A tinted theme needs no value in
`studio_tokens.gd`: skip step 1. How a drawing follows the background: [architecture.md](architecture.md#studio).

A theme has one key, in snake case, the same in three lists, in the same order (`backdrop_test.gd` ties them).
`device` is the one key without a scheme: it draws Light or Dark as the system's theme is, and stays last, so a new
key goes just before it.

| List | Gives | Where |
|---|---|---|
| the `Backdrop` enum of the core | the name stored and sent (its `@SerialName`) | `kotlin/core/src/main/kotlin/app/cartouche/core/settings/Settings.kt` |
| `StudioTokens.Scheme` and `StudioTokens.SCHEMES`, then `TintedSchemes` | its values | `app/studio/studio_tokens.gd` (generated), `app/studio/tinted_schemes.gd` |
| `Backdrop.NAMES` | its name on screen | `app/studio/backdrop.gd` |

### Steps

1. **Its values.** `studio_tokens.gd` is generated and never edited by hand. Start from the closest scheme of
   `SCHEMES`, change what differs, and propose the values in an issue or a pull request: the file is generated
   again with them. Another wall than `studio`, `mapped` or `black` needs shader work, to discuss first.

   | Values, as `Palette` reads them | Draw |
   |---|---|
   | `ink`, `mute`, `line`, `neutral` and the other colours | text, lines, the gel of no console, switches, arrows, shadows |
   | `looks` | the materials (satin, frost, key, plus, focus, plinth) |
   | `theme` | the project theme's items it changes |
   | `clear`, `room_light` | the viewport's clear colour, the consoles' room light |
   | `dark_logos` | whether a console's logo takes its `<console>.dark.png`, made for a dark ground |
   | `wall`, `wall_low`, `wall_high` | the wall: `studio` (the baked studio), `mapped` (its lightness mapped between two colours) or `black` |
   | `veil_base`, `veil_colours`, `veil_spread` | the pixel veil: the wall's mean colour, one to three colours, `pixels` or `waves` |
   | `operating_*` | the properties' operating light |

2. **The core.** One entry in the `Backdrop` enum, its `@SerialName` the key, in the same place as its scheme. Run
   `cd kotlin && ./gradlew :core:test :android:testDebugUnitTest`, then copy the `desktop.json` that
   `DesktopDemoTest` writes (`kotlin/android/build/desktop.json`) to `app/dev/demo/desktop.json`.
3. **Its name.** One entry in `Backdrop.NAMES`, and the name in every `.po` file
   ([translating.md](translating.md#add-a-text-to-the-app)). A card for it in
   `app/screens/backdrop_screen.tscn`, which draws it.
4. **Check.** `GODOT=$GODOT scripts/test_godot.sh res://test/studio res://test/screens`, then run the app with
   `--backdrop=<key>` and look at the consoles, a shelf, the settings and a game's properties, the pixel veil
   moving and still (`--pixel-veil=off`).

## The player's own shaders

**Your shaders**, the first line of the Background page, takes fragment shaders written elsewhere, in the GLSL of a web
page. Nothing is to be added for one more: a change here is for a shader that should be read and is not.

| Piece | Does |
|---|---|
| `GlslSource` | reads a shader and rewrites it as Vulkan's GLSL; its uniforms the app does not feed become sliders (`Knob`), or `problem` says why it cannot be a background |
| `GlslCanvas` | compiles it as the app runs and draws it in a small texture, through `RenderingDevice` |
| `OwnShader`, `ShaderShelf` | one shader and where its sliders stand; all of them, in the one text the plugin keeps |
| `own_shader.gdshader` | lays the picture over the theme's wall, toned so that the text over it reads |
| `ShaderListScreen`, `ShaderTuneScreen` | the lists, and the sliders over the shader itself |
| `ShaderStore`, `ShaderGallery` (plugin) | the file kept, and shader.gallery's list and shaders |

- **What is read.** shader.gallery's names (`u_time`, `u_resolution`, `u_palette`), GLSL Sandbox's (`time`,
  `resolution`) and Shadertoy's (`mainImage`, `iTime`): `GlslSource._FED` lists what feeds each. A shader reading a
  picture is refused.
- **Its sliders.** shader.gallery describes them in a file beside each shader. Without a description, the range and the start are
  guessed from the comment on the uniform's line, such as "default 0.4 (0.1 to 2.0)".
- **What is left out.** Of the effects shader.gallery lays over a shader, only exposure, contrast and saturation are
  drawn.
- **When it is kept.** The shelf is saved a while after the last slider moved, never as a shader first shows: one that
  hangs the graphics chip is not shown again at the next start.

Check a change with `scripts/test_godot.sh res://test/studio res://test/screens`, then in the app
with `--shader-file=<path>`: no test compiles a shader.
