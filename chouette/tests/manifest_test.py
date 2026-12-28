"""plugin.toml, the translations and the scripts agree with each other."""

import json
import re
import tomllib
import unittest
from pathlib import Path

PLUGIN = Path(__file__).resolve().parent.parent


def scripts(entry):
    """The source of an entry script and of every module it requires."""
    seen, todo = {}, [PLUGIN / entry]
    while todo:
        path = todo.pop()
        if path not in seen:
            seen[path] = path.read_text()
            todo += [(path.parent / m).resolve() for m in re.findall(r'require\("([^"]+)"\)', seen[path])]
    return "\n".join(seen.values())


class ManifestTest(unittest.TestCase):
    def setUp(self):
        self.manifest = tomllib.loads((PLUGIN / "plugin.toml").read_text())
        self.words = json.loads((PLUGIN / "translations/en.json").read_text())

    def test_settings_are_declared_and_read(self):
        shared = {s["key"] for s in self.manifest["setting"]}
        read = set()
        for kind in ("service", "widget", "desktop_widget"):
            for entry in self.manifest[kind]:
                own = {s["key"] for s in entry.get("setting", [])}
                used = set(re.findall(r'getConfig\("(\w+)"\)', scripts(entry["entry"])))
                self.assertLessEqual(used, shared | own, entry["id"])
                self.assertLessEqual(own, used, entry["id"])
                read |= used
        self.assertLessEqual(shared, read)

    def test_every_text_exists_and_is_used(self):
        used = set(re.findall(r'"((?:settings|act|tooltip|error)\.[\w.]+)"', (PLUGIN / "plugin.toml").read_text()))
        source = "\n".join(p.read_text() for p in PLUGIN.rglob("*.luau"))
        used |= set(re.findall(r'"((?:act|tooltip|error)\.\w+)"', source))
        used |= {"act." + a for a in re.findall(r"(\w+) = true", (PLUGIN / "lib/words.luau").read_text())}
        self.assertEqual(used, set(self.words))


if __name__ == "__main__":
    unittest.main()
