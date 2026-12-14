# Guide: the Reel text file

Reel keeps each project in one text file, `project.reel`, in the project folder. You can read it, write it by hand, change it with a script, and keep it in git. Reel reads the file when you open the project and writes it when it saves.

Not in the app yet (later steps): sound playback, the list of missing files, and the list of lines that Reel did not understand. The file already holds all of this.

## A full example

```
Reel 1 -- 1280x720 24fps folder @.

# Subtitles -- bar bg #00000099

# Media
sky @pictures/sky.png
mira-open @pictures/mira-open.png
mira-shut @pictures/mira-shut.png
rain @sounds/rain.ogg

# Layers
Sky -- depth 0.3
Mira -- x 400 y 120

# Music
rain 0s -- gain 0.8

# Pan 3s
## camera 0s x 0 -- ease-out
## camera 3s x 600
## Sky 0s @sky
## Mira 0s @mira-open
## Mira 1.6s @mira-shut
## Mira 1.9s @mira-open
## Mira says 0.5s 2.5s "Where did it go?"

# Push in 2s -- wait
## camera 0s zoom 1
## camera 2s zoom 1.4
```

## How a line is made

- `#` starts a group. `##` starts a line that belongs to the cut above it.
- `--` starts the settings of a line. A long dash (— or –) from a phone keyboard also works.
- `@` names a media item (`@sky`) or a file path (`@pictures/sky.png`).
- `//` starts a comment.
- Empty lines do nothing.

## The first line

`Reel 1 -- 1280x720 24fps folder @.`

| Part | Means |
|---|---|
| `Reel 1` | the format number of the file |
| `1280x720` | the picture size, in pixels |
| `24fps` | the frame rate |
| `folder @.` | the live folder. Reel adds the new pictures and sounds in this folder to the media list. `@.` is the project folder. Remove `folder` to stop this. |

## Subtitles

`# Subtitles -- box`

Write one theme: `box`, `movie` or `bar`. Then you can change some values of the theme:

| Setting | Value | Example |
|---|---|---|
| `size` | text size, % of the shorter side of the picture | `size 6` |
| `chars` | most characters on one line | `chars 38` |
| `margin` | space under the text, % of the picture height | `margin 8` |
| `fg` | text colour | `fg #ffff00` |
| `bg` | box or bar colour | `bg #00000080` |
| `edge` | `none`, `outline` or `shadow` | `edge shadow` |
| `edge-fg` | edge colour | `edge-fg #000000` |
| `edge-size` | edge size, % of the text size | `edge-size 10` |
| `name` | show the speaker's name: `yes` or `no` | `name no` |
| `name-fg` | name colour | `name-fg #f0a068` |

## Media

```
# Media
sky @pictures/sky.png
```

Each line gives a name, then `@` and the file. The path starts from the project folder, or it is a full path. A file can be in any folder.

Other lines use the name, never the file. To use a different file, change the path on this one line. All the places that use `sky` then show the new file.

When a file is not there, Reel keeps its line and marks it as missing. With the editor (a later step), Reel shows the missing files when you open the project. You pick one file, and Reel looks for the other missing files in the same folder by name. Until then, the layer shows a checker pattern with the file name.

## Layers

```
# Layers
Sky -- depth 0.3
Mira -- x 400 y 120
```

The first layer is at the back. Write only the settings that are not the start value:

| Setting | Start value | Means |
|---|---|---|
| `x`, `y` | 0 | position, in pixels |
| `scale` | 1 | size |
| `rot` | 0 | turn, in degrees |
| `depth` | 1 | how much the camera moves the layer: 1 moves with the world, 0 stays on the screen, 0.3 is far away |
| `opacity` | 1 | 0 is clear, 1 is solid |
| `hidden` | (off) | write `hidden` to hide the layer |

## Music

```
# Music
rain 0s -- gain 0.8 length 10s
```

A sound for the whole animatic. The time counts from the start of the animatic. `gain` is the volume (1 is the file's volume). `length` stops the sound early. Without `length`, the full file plays.

## Cuts

`# Pan 3s -- wait`

A cut is one shot. Write its name, then its length. Add `wait` to stop the playback at the end of the cut until the viewer clicks. The cuts play from the top of the file to the bottom.

All `##` times count from the start of their cut. When you move a cut, everything in it moves too.

### Camera and layer keys

```
## camera 0s x 0 zoom 1 -- ease-out
## Mira 2s opacity 0.5
```

A key sets a value at a time. Between two keys, Reel moves from one value to the next.

- The camera has `x`, `y`, `zoom` and `rot`. A layer has `opacity`.
- You can put more values on one line.
- The setting after `--` is the ease from this key to the next one. Without it, Reel uses `ease-in-out`.

| Ease | Moves |
|---|---|
| `ease-in-out` | slow, fast, slow |
| `ease-in` / `ease-out` | slow start / slow end |
| `linear` | the same speed |
| `hold` | no move: jumps at the next key |
| `standard`, `standard-accel`, `standard-decel` | Material Design curves |
| `emphasized-accel`, `emphasized-decel` | Material Design curves |

### Swaps

```
## Mira 1.6s @mira-shut
## Mira 2s empty
```

A swap changes the picture of a layer at a time. `empty` shows nothing.

### Subtitles

```
## Mira says 0.5s 2.5s "Where did it go?"
## says 3s 4s "No speaker."
```

The speaker (you can leave it out), `says`, the start, the end, then the text in quotes. For a quote mark in the text, write `\"`.

### Sounds

`## rain 0s -- gain 0.8 length 2s`

A sound of the cut. It has the same settings as a music line.

## Times

- `1.5s` is 1.5 seconds. `36f` is frame 36.
- Reel writes seconds when they are exact, and frames when they are not.

## Colours

`#rrggbb`, or `#rrggbbaa` with opacity: `00` is clear, `ff` is solid. For example, `#00000080` is black at 50%.

## Names

- A name can have spaces: `Old Man says 1s 2s "Hello."`
- A name cannot have a word that looks like a time (`2s`, `10f`).
- Each media name and each layer name is used one time only.

## Lines that Reel does not know

Reel keeps each line that it does not understand, together with comments. When it saves, it writes these lines again at the end of their group. Reel also notes the line numbers of these lines; with the editor, it shows them so you can correct them.

## Tips for scripts

- Write the groups in this order: Subtitles, Media, Layers, Music, cuts. Reel also reads them in a different order.
- To change many files at one time, change the paths in `# Media` only.
- A file from a newer Reel (a higher number on the first line) does not open. Reel does not change it.
