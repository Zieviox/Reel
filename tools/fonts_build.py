#!/usr/bin/env python3
"""Make Reel's small static fonts from the Google sources (needs fonttools).

Usage: python3 tools/fonts_build.py <NotoSans[wdth,wght].ttf> <MaterialSymbolsOutlined[...].ttf> <codepoints file>
Writes assets/fonts/NotoSans.ttf (wght 400, wdth 100) and
assets/fonts/MaterialSymbolsOutlined.ttf (only the icons in assets/fonts/icons.txt,
FILL 0, wght 400, GRAD 0, opsz 24). Licences: OFL 1.1 (Noto Sans), Apache 2.0 (Material Symbols).
"""
import sys
from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer


def static_save(src, axes, out, unicodes=None):
    font = instancer.instantiateVariableFont(TTFont(src), axes)
    if unicodes is not None:
        opts = subset.Options()
        opts.layout_features = []
        sub = subset.Subsetter(opts)
        sub.populate(unicodes=unicodes)
        sub.subset(font)
    font.save(out)


def icon_codes(codepoints_path, names_path):
    table = dict(line.split() for line in open(codepoints_path) if line.strip())
    names = [n.strip() for n in open(names_path) if n.strip()]
    missing = [n for n in names if n not in table]
    if missing:
        sys.exit(f'unknown icon names: {missing}')
    return [int(table[n], 16) for n in names]


def main():
    noto, symbols, codepoints = sys.argv[1:4]
    static_save(noto, {'wght': 400, 'wdth': 100}, 'assets/fonts/NotoSans.ttf')
    codes = icon_codes(codepoints, 'assets/fonts/icons.txt')
    axes = {'FILL': 0, 'wght': 400, 'GRAD': 0, 'opsz': 24}
    static_save(symbols, axes, 'assets/fonts/MaterialSymbolsOutlined.ttf', codes)


if __name__ == '__main__':
    main()
