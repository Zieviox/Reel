# wrappers/odin/clay

Draws the impl/odin view tree with [Clay](https://github.com/nicbarker/clay)
(layout only). It makes no choices: what shows and what a tap does come from
the tree. Out comes a plain draw list (rects, borders, texts, custom boxes,
clips) for the host to draw with any 2D API, and the actions that pointer
and keys send back. Clay's types never leave this package.

```odin
import iske "iske/impl/odin"
import ui "iske/wrappers/odin/clay"

app := iske.app_create(layout, style)
store := iske.store_create(app, data)
u := ui.ui_create(app, {measure = text_size, data = host, dp = 2.625, customs = {"stage"}})
// Each frame (the tree, draws and actions live in the scratch allocator
// until the next frame_build):
//   a := ui.pointer_press(u, x, y, ms) / pointer_move / pointer_release /
//        pointer_tick(u, ms) / text_add(u, s) / text_key(u, .Back)
//   if a != nil { iske.act(app, &store, a) }
//   free_all(context.temp_allocator)
//   v := iske.view(app, &store, {dark = dark})
//   draws := ui.frame_build(u, v.root, w, h, dt)
//   for d in draws { switch d.kind { ... } }
// Start the host's text input while ui.focus_get(u) != "".
```

| File | What |
| --- | --- |
| `ui.odin` | Ui, Host, Draw; `frame_build`. |
| `layout.odin` | The root: top bar, banners, screen, pop-ups, toast; node dispatch. |
| `rows.odin`, `parts.odin`, `pick.odin`, `fields.odin`, `layers.odin` | Tree nodes to Clay elements (M3 numbers from the Compose token files, the same as `wrappers/js/dom/iske.css`). |
| `draws.odin` | Clay render commands to the draw list; colours from the style sheet's roles. |
| `input.odin` | Press, move, release, hold (`app.gestures.hold` ms), 8 dp slop, sliders, wheel. |
| `typing.odin` | The focused field's text; each edit sends the field's change action. |
| `clay/` | Clay's Odin binding and libraries (zlib, `LICENSE.md`), from nicbarker/clay e6cc369. `linux-arm64/clay.a` is built here (`build-clay.sh`); it is freestanding, so it also links on Android. |

Not in yet: motion (enter and exit), tooltips, the guide, drag to move,
right click, hover.
