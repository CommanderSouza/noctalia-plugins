#!/usr/bin/env python3
"""Run Chouette's tests: python3 tests/run.py

watch_test.py makes its own Claude config dirs in a temporary folder and never looks at yours.
The Luau tests need the `luau` command (or $LUAU); without it they are skipped, and say so.
They run on a copy in which each file gets the stand-ins from host.luau, since `luau` has no
noctalia.*, and in which "x.luau" is required as "x", the way that command wants it.
"""

import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
PLUGIN = HERE.parent
ENTRIES = ("bar", "desktop", "service")
GIVEN = "local host = require('{up}tests/host') local ui, noctalia, barWidget, desktopWidget = host.ui, host.noctalia, host.barWidget, host.desktopWidget "


def luau(command: str) -> bool:
    with tempfile.TemporaryDirectory() as tmp:
        for source in PLUGIN.rglob("*.luau"):
            path = source.relative_to(PLUGIN)
            text = re.sub(r'(require\("[^"]+)\.luau"\)', r'\1")', source.read_text())
            if path.parts[0] != "tests":
                text = GIVEN.format(up="../" * (len(path.parts) - 1) or "./") + text
            if len(path.parts) == 1 and path.stem in ENTRIES:  # loaded afresh by each test, with its own settings
                text = f"return function() {text}\nreturn {{ update = update, onClick = onClick, onRightClick = onRightClick, onIpc = onIpc, wave = wave }} end"
            (Path(tmp) / path).parent.mkdir(parents=True, exist_ok=True)
            (Path(tmp) / path).write_text(text)
        words = (PLUGIN / "translations/en.json").read_text()
        table = re.sub(r'^(\s*)("[^"]+"): ', r"\1[\2] = ", words, flags=re.M)
        (Path(tmp) / "tests/words.luau").write_text("return " + table)
        tests = sorted((Path(tmp) / "tests").glob("*_test.luau"))
        return all([subprocess.run([command, str(t)], cwd=tmp).returncode == 0 for t in tests])


def main() -> int:
    ok = subprocess.run([sys.executable, "-m", "unittest", "-q", "watch_test", "manifest_test"], cwd=HERE).returncode == 0
    command = os.environ.get("LUAU") or shutil.which("luau")
    if command:
        ok = luau(command) and ok
    else:
        print("luau is not installed: the drawing and widget tests were SKIPPED")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
