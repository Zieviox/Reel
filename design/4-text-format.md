# Reel text file (format 1)

Decided (2026-12-14, Gtex): "We can go text only with JSON export". The project file `project.reel` is text; JSON is an export only. Old JSON project files still open (they start with `{`).

Shape follows Iske: `#` groups, `##` children, `--` modifiers, `@` names a library item or a path, `//` comments.

```
Reel 1 -- 1280x720 24fps folder @.

# Subtitles -- bar bg #00000099

# Media
sky @pictures/sky.png
rain @sounds/rain.ogg

# Layers
Sky -- depth 0.3
Mira -- x 400 y 120

# Music
rain 0s -- gain 0.8

# Pan 3s -- wait
## camera 0s x 0 zoom 1 -- ease-out
## camera 3s x 600
## Sky 0s @sky
## Mira 1.6s empty
## Mira says 0.5s 2.5s "Where did it go?"
## rain 0s -- gain 0.8 length 2s
```

| Line | Means |
|---|---|
| `Reel 1 -- WxH Nfps folder @path` | format, picture size, frame rate, live folder (new files join the library) |
| `# Subtitles -- <look> <field> <value>...` | theme `box`, `movie` or `bar`, then changes: `size chars margin fg bg edge edge-fg edge-size name name-fg` |
| `# Media` / `name @path` | library item; path from the project folder, or absolute. Kind from the extension |
| `# Layers` / `Name -- x y scale rot depth opacity hidden` | draw order, back first; only values that differ from the start values |
| `# Music` / `media time -- gain length` | sound for the whole animatic; time from its start |
| `# Name length -- wait` | a cut; `wait` = playback stops at its end until a click |
| `## camera\|Layer time prop value... -- ease` | keys; props `x y zoom rot` (camera), `opacity` (layer) |
| `## Layer time @media` / `empty` | swap |
| `## [Speaker] says in out "text"` | subtitle (`\"` for a quote in the text) |
| `## media time -- gain length` | sound of the cut |

- Times: `1.5s` or `36f`. Child times count from the start of their cut, so a cut moves with everything in it. Reel writes seconds when they are exact, frames when not.
- Colours: `#rrggbb` or `#rrggbbaa` (the last pair is opacity, CSS Color 4).
- Names may have spaces but no word that reads as a time. Media and layer names are unique.
- A line Reel does not understand is kept as it is (at the end of its group) and listed as a warning with its line number. Comments are kept the same way.
- Eases: `ease-in-out` (default), `linear`, `hold`, `ease-in`, `ease-out`, `standard`, `standard-accel`, `standard-decel`, `emphasized-accel`, `emphasized-decel`.
