#!/usr/bin/env python3
"""List Odin procs longer than the limit (signature to closing brace).

Usage: python3 tools/fnlen.py [limit] [dir ...]   (default 30, every package dir)
Exit code 1 when a proc is over the limit.
"""
import pathlib
import re
import sys

PROC = re.compile(r'^(\w+)\s*::\s*proc\b.*\{\s*$')


def procs(path):
    lines = path.read_text().splitlines()
    for i, line in enumerate(lines):
        m = PROC.match(line)
        if not m:
            continue
        for j in range(i + 1, len(lines)):
            if lines[j] == '}':
                yield m.group(1), i + 1, j - i + 1
                break


def main():
    args = sys.argv[1:]
    limit = int(args.pop(0)) if args and args[0].isdigit() else 30
    dirs = args or ['core', 'store', 'platform', 'text', 'img', 'app', 'tests', 'tools']
    over, count, longest = [], 0, 0
    for d in dirs:
        for f in sorted(pathlib.Path(d).rglob('*.odin')):
            for name, line, n in procs(f):
                count += 1
                longest = max(longest, n)
                if n > limit:
                    over.append(f'{f}:{line} {name} {n} lines')
    print(f'{count} procs, longest {longest} lines, limit {limit}')
    print('\n'.join(over) or 'none over the limit')
    return 1 if over else 0


if __name__ == '__main__':
    sys.exit(main())
