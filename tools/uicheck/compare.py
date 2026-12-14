"""Compares the texts the DOM wrapper and Reel's Clay drawing put on screen.
Usage: python3 compare.py <dom.jsonl> <clay.jsonl>
Matches texts in order; lists each text whose place (x, centre y), width,
size, weight or colour differ by more than 1 dp (colours: any)."""
import json, sys

def load(path):
    out = []
    for line in open(path):
        line = line.strip()
        if line.startswith('{'):
            out.append(json.loads(line))
    return out

def match(dom, clay):
    used, pairs = set(), []
    for d in dom:
        for i, c in enumerate(clay):
            if i not in used and c['text'] == d['text']:
                used.add(i)
                pairs.append((d, c))
                break
        else:
            pairs.append((d, None))
    extra = [c for i, c in enumerate(clay) if i not in used]
    return pairs, extra

def diffs(d, c):
    out = []
    cy_d, cy_c = d['y'] + d['h'] / 2, c['y'] + c['h'] / 2
    if abs(d['x'] - c['x']) > 1: out.append(f"x {d['x']:.0f} vs {c['x']:.0f}")
    if abs(cy_d - cy_c) > 1: out.append(f"centre y {cy_d:.0f} vs {cy_c:.0f}")
    if d.get('w') and abs(d['w'] - c['w']) > 1: out.append(f"w {d['w']:.0f} vs {c['w']:.0f}")
    if abs(d['size'] - c['size']) > 0.5: out.append(f"size {d['size']:.0f} vs {c['size']:.0f}")
    if d['weight'] != c['weight'] and not d['icon']: out.append(f"weight {d['weight']} vs {c['weight']}")
    if d['color'] != c['color']: out.append(f"colour {d['color']} vs {c['color']}")
    return out

def main():
    dom, clay = load(sys.argv[1]), load(sys.argv[2])
    marks = [i for i, c in enumerate(clay) if c['text'] == '<scrim>']
    if marks:
        clay = clay[marks[-1] + 1:]
        dom = [d for d in dom if d.get('pop')]
    pairs, extra = match(dom, clay)
    bad = 0
    for d, c in pairs:
        if c is None:
            print(f"MISSING in Clay: {d['text']!r} at {d['x']:.0f},{d['y']:.0f}"); bad += 1; continue
        ds = diffs(d, c)
        if ds:
            print(f"{d['text']!r}: " + '; '.join(ds)); bad += 1
    for c in extra:
        print(f"EXTRA in Clay: {c['text']!r} at {c['x']:.0f},{c['y']:.0f}"); bad += 1
    print(f"{len(pairs)} DOM texts, {len(clay)} Clay texts, {bad} differ")

main()
