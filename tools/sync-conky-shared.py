#!/usr/bin/env python3
"""Keep exported Noctalia plugins self-contained with a single source for shared helpers."""

import argparse
from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent
SHARED = {
    "conky-desk/tree.luau": ("conky-calendar", "conky-forecast", "conky-music", "conky-normandy"),
    "conky-forecast/http.luau": ("conky-music",),
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Report stale generated copies")
    args = parser.parse_args()
    stale = []
    for source, plugin_dirs in SHARED.items():
        original = ROOT / source
        content = f"-- Generated from {source}; run tools/sync-conky-shared.py.\n" + original.read_text()
        for directory in plugin_dirs:
            target = ROOT / directory / original.name
            if args.check:
                if not target.is_file() or target.read_text() != content:
                    stale.append(str(target.relative_to(ROOT)))
            else:
                target.write_text(content)
    if stale:
        parser.exit(1, "Stale Conky helpers: " + ", ".join(stale) + "\n")


if __name__ == "__main__":
    main()
