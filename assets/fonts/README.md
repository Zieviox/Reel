# Fonts

- `NotoSans.ttf`: Noto Sans, static instance (weight 400, width 100). SIL Open Font License 1.1, see `OFL-NotoSans.txt`.
- `NotoSans-Medium.ttf`, `NotoSans-SemiBold.ttf`: the same at weight 500 (M3 labels) and 600 (titles).
- `MaterialSymbolsOutlined.ttf`: Material Symbols Outlined, only the icons in `icons.txt` (FILL 0, weight 400, GRAD 0, optical size 24). Apache License 2.0, see `LICENSE-MaterialSymbols.txt`.

`icons.codepoints` lists those icons' names and codepoints (the app reads it).

Rebuild all with `tools/fonts_build.py` (add an icon name to `icons.txt` first).
