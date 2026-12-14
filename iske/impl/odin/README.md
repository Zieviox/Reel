# impl/odin

The Odin implementation of Iske. It has the same rules as `impl/js`: the core
builds a plain tree, and a wrapper only draws the tree and sends back the
actions in it. It uses no library (only Odin's `core`).

**Status:** work in progress on a branch. Reel uses it first, as a stress test.
After that, it goes forward for `main`. It gives the same JSON as `impl/js`,
text for text, for 17 of the 18 shared cases (`test/cases`). The guide case is
not done.

Not in it yet: guides (`-- gd`), colours built from seed colours (the default
roles are used), motion values (`playSpec`), `moveAcross`, indents to `#` and
back.

```odin
app := iske.app_create(layout, style)
data, _ := iske.json_parse(text)          // the data is a Value, keys in order
store := iske.store_create(app, data)     // state and data, in the current allocator
v := iske.view(app, &store, {})           // v.root: the tree (temp allocator)
fx := iske.act(app, &store, action, {})   // action: a Value that the tree carries
```

`view` and `act` build in a scratch allocator (the temp allocator by default).
The store keeps its state and data in the allocator that was current at
`store_create`, and copies into it what it keeps.

| File | What |
| --- | --- |
| `value.odin`, `json.odin` | Plain JSON values with keys in order, as in JavaScript. |
| `grammar.odin`, `parse.odin` | Letters, modifiers, icons; layout text to lines. |
| `style.odin`, `app.odin` | Style sheet; the app (groups, pieces, checks). |
| `data.odin`, `ctx.odin` | Data refs, conditions, badges; what each line needs to draw. |
| `view.odin`, `rows.odin`, `controls.odin` | Lines to nodes: rows, buttons, toggles, fields. |
| `lists.odin`, `pick.odin`, `pieces.odin` | Lists, tabs, dropdowns, chips, pieces, splits. |
| `screen.odin` | The root: bar, screen, pop-ups, notes, tooltip. |
| `state*.odin`, `act.odin` | The state and what each action does. |

Check: `odin test impl/odin/tests -vet -strict-style`.
