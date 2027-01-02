#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Run Conky Normandy's tests: python3 conky-normandy/tests/run.py

Needs the `luau` command (or $LUAU). The entry scripts run as they are, on a copy where host.luau stands
in for Noctalia, since `luau` has no noctalia.*, and where "x.luau" is required as "x", the way that
command wants it. sample.json is an answer of normandy's demo; no test talks to a network.
"""

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import tomllib
from pathlib import Path

HERE = Path(__file__).resolve().parent
PLUGIN = HERE.parent
ENTRIES = ("bar", "desktop", "service")
GIVEN = (
    "local host = require('{up}tests/host') local ui, noctalia, barWidget, desktopWidget = "
    "host.ui, host.noctalia, host.barWidget, host.desktopWidget "
)
GLOBALS = ("update", "onClick", "onRightClick", "onIpc", "onResume", "onConfigChanged", "open")


def to_luau(value):
    if value is None:
        return "nil"
    if isinstance(value, dict):
        return "{" + ",".join(f"[{json.dumps(k)}]={to_luau(v)}" for k, v in value.items()) + "}"
    if isinstance(value, list):
        return "{" + ",".join(map(to_luau, value)) + "}"
    return json.dumps(value, ensure_ascii=False)


def check_manifest():
    """Every setting a script reads is declared, every declared one is read, and every text exists once."""
    manifest = tomllib.loads((PLUGIN / "plugin.toml").read_text())
    words = set(json.loads((PLUGIN / "translations/en.json").read_text()))
    declared = {s["key"] for s in manifest["setting"]}
    for kind in ("service", "widget", "desktop_widget"):
        declared |= {s["key"] for entry in manifest[kind] for s in entry.get("setting", [])}
    source = "\n".join(p.read_text() for p in PLUGIN.glob("*.luau"))
    read = set(re.findall(r'getConfig\("(\w+)"\)', source))
    used = set(re.findall(r'(?:label|description)_key = "(\w+)"', (PLUGIN / "plugin.toml").read_text()))
    assert read == declared, f"settings: {read ^ declared}"
    assert used == words, f"translations: {used ^ words}"
    return declared


def main():
    declared = check_manifest()
    command = os.environ.get("LUAU") or shutil.which("luau")
    if not command:
        print("luau is not installed: the tests of the scripts were SKIPPED")
        return 1
    with tempfile.TemporaryDirectory() as tmp:
        for source in PLUGIN.rglob("*.luau"):
            path = source.relative_to(PLUGIN)
            text = re.sub(r'(require\("[^"]+)\.luau"\)', r'\1")', source.read_text())
            if path.parts[0] != "tests":
                text = GIVEN.format(up="./") + text
            if path.stem in ENTRIES:  # loaded afresh by each test, with its own settings
                text = f"return function() {text}\nreturn {{ {', '.join(f'{g} = {g}' for g in GLOBALS)} }} end"
            elif path.parts[0] != "tests" and path.stem == "tree":  # reads its settings at load
                text = text.replace('noctalia.getConfig("bar_link")', "0")
            (Path(tmp) / path).parent.mkdir(exist_ok=True)
            (Path(tmp) / path).write_text(text)
        sample = to_luau(json.loads((HERE / "sample.json").read_text()))
        keys = to_luau({key: True for key in declared})
        (Path(tmp) / "tests/given.luau").write_text(f"return {{ sample = function() return {sample} end, declared = {keys} }}")
        return subprocess.run([command, str(Path(tmp) / "tests/widgets_test.luau")], cwd=tmp).returncode


if __name__ == "__main__":
    sys.exit(main())
