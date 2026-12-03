"""Settings view over the files of this fork's config layout: each section is read from, and written to, its own file.

ROUTES names the file (relative to the main config's directory) that holds each top-level TOML table; tables that
are not listed, such as `include`, live in the main config.toml. A change set is split by file, each part is applied
with the usual single-file rules (ConfigSession.apply), the whole config is validated as one (a copy of its directory
with the new texts in place), and only the files that changed are backed up and written.
"""

import json
import os
import shutil
import tempfile

from . import keybinds
from .backups import create_backup_snapshot
from .fields import ENTRY_EDITORS, MAP_EDITORS
from .paths import labels_file, remove_stale_temp_files, write_text_file
from .session import PAGE_FIELDS, ConfigSession
from .tomlops import MISSING, getp

MAIN = "config.toml"

ROUTES = {
    "general": "conf.d/general.toml",
    "environment": "conf.d/environment.toml",
    "events": "conf.d/events.toml",
    "input": "conf.d/input.toml",
    "appearance": "conf.d/appearance.toml",
    "layout": "conf.d/layout.toml",
    "animation": "conf.d/animation.toml",
    "scratchpad": "conf.d/scratchpads.toml",
    "keybinds": "conf.d/keybinds.toml",
    "window_rule": "conf.d/window-rules.toml",
    "layer_rule": "conf.d/layer-rules.toml",
    "colors": "noctalia.toml",
    "output": "outputs.toml",
}

MANAGED = {"cursor.toml": "Cursor", "noctalia-shaders.toml": "Umbriel Shaders"}
PROTECTED_FILES = {"outputs.toml", "noctalia.toml", *MANAGED}
FILES = sorted({MAIN, *ROUTES.values(), *MANAGED})

# umbriel-displays generates outputs.toml, so its entries are shown but not written from here.
BLOCKED_EDITORS = {
    "output": "Outputs are written by umbriel-displays in outputs.toml; change monitors there.",
}


def route_of(table):
    """The file that holds the top-level TOML table `table` (a name such as "input" or a dotted path)."""
    return ROUTES.get(table.split(".")[0], MAIN)


class RoutedSession:
    """The config as one settings view over the files that hold its sections."""

    def __init__(self, config_path, data_dir, schema_options=None):
        self.path = os.path.abspath(os.path.expanduser(config_path))
        self.root = os.path.dirname(self.path)
        self.data_dir = data_dir
        self._schema_options = schema_options
        self._options = None
        self._sessions = {}

    @property
    def config_dir(self):
        return self.session(MAIN).config_dir

    @property
    def options(self):
        if self._options is None:
            schema = self._schema_options
            self._options = (schema() if callable(schema) else schema) or {}
        return self._options

    def session(self, rel):
        if rel not in self._sessions:
            self._sessions[rel] = ConfigSession(os.path.join(self.root, rel), self.data_dir,
                                                lambda: self.options, gui_path=self.path)
        return self._sessions[rel]

    def active_includes(self):
        include = self.session(MAIN).load()[1].get("include", {})
        return [*include.get("files", []), *include.get("optional", {}).get("files", [])]

    def files(self):
        active = set(self.active_includes())
        return [rel for rel in FILES if rel == MAIN or (rel in active and os.path.isfile(os.path.join(self.root, rel)))]

    def revision(self):
        return {"files": {rel: self.session(rel).revision() for rel in self.files()}}

    def managed_documents(self):
        return {rel: self.session(rel).load()[1] for rel in self.active_includes()
                if rel in MANAGED and os.path.isfile(os.path.join(self.root, rel))}

    @staticmethod
    def managed_source(path, documents):
        return next((rel for rel in reversed(documents) if getp(documents[rel], path) is not MISSING), None)

    def read(self):
        reads = {rel: self.session(rel).read() for rel in self.files()}
        route = lambda table: route_of(table) if route_of(table) in reads else MAIN
        documents = self.managed_documents()
        sources = {fid: self.managed_source(field.path, documents)
                   for fid, (_, _, field) in PAGE_FIELDS.items()}
        return {
            "path": self.path,
            "revision": {"files": {rel: state["revision"] for rel, state in reads.items()}},
            "rebuild_default": False,
            "managed_fields": {fid: MANAGED[rel] for fid, rel in sources.items() if rel},
            "fields": {fid: reads[sources[fid] or route(field.path[0])]["fields"][fid]
                       for fid, (_, _, field) in PAGE_FIELDS.items()},
            "editors": {eid: reads[route(spec[2])]["editors"][eid] for eid, spec in ENTRY_EDITORS.items()},
            "maps": {eid: reads[route(spec[2])]["maps"][eid] for eid, spec in MAP_EDITORS.items()},
            "included": reads[MAIN]["included"],
            "keybinds": reads[route("keybinds")]["keybinds"],
        }

    def _plan(self, changes):
        """Split `changes` by file and apply each part; return ({file: (session, old, new, labels, locks)}, summary)."""
        if not isinstance(changes, dict):
            raise ValueError("Changes must be an object.")
        revision = changes.get("revision")
        if not isinstance(revision, dict) or not isinstance(revision.get("files"), dict):
            raise ValueError("The config or its GUI data changed since it was loaded. Reload before saving.")
        parts = {}
        active = set(self.files())
        route = lambda table: route_of(table) if route_of(table) in active else MAIN
        documents = self.managed_documents()

        def require_editable(path):
            source = self.managed_source(path, documents)
            if source:
                raise ValueError(f"{'.'.join(path)} is managed by the {MANAGED[source]} plugin in {source}.")

        def part(rel):
            return parts.setdefault(rel, {"fields": {}, "entries": [], "maps": [], "keybinds": None})

        for fid, change in (changes.get("fields") or {}).items():
            if fid not in PAGE_FIELDS:
                raise ValueError(f"Unknown setting: {fid}")
            path = PAGE_FIELDS[fid][2].path
            require_editable(path)
            rel = route(path[0])
            if rel == "noctalia.toml":
                raise ValueError("Colors are generated by Noctalia in noctalia.toml; change them in Noctalia instead.")
            part(rel)["fields"][fid] = change
        for op in changes.get("entries") or []:
            if not isinstance(op, dict) or op.get("editor") not in ENTRY_EDITORS:
                raise ValueError("Invalid entry operation.")
            if op["editor"] in BLOCKED_EDITORS:
                raise ValueError(BLOCKED_EDITORS[op["editor"]])
            part(route(ENTRY_EDITORS[op["editor"]][2]))["entries"].append(op)
        for op in changes.get("maps") or []:
            if not isinstance(op, dict) or op.get("editor") not in MAP_EDITORS:
                raise ValueError("Invalid map operation.")
            table = MAP_EDITORS[op["editor"]][2]
            for name in (op.get("name"), op.get("from")):
                if isinstance(name, str):
                    require_editable((*table.split("."), name.strip()))
            part(route(table))["maps"].append(op)
        if changes.get("keybinds") is not None:
            part(route("keybinds"))["keybinds"] = changes["keybinds"]

        plans, summary = {}, []
        for rel, sub in parts.items():
            session = self.session(rel)
            old, new, labels, locks, lines = session.apply({
                "revision": revision["files"].get(rel), "fields": sub["fields"], "entries": sub["entries"],
                "maps": sub["maps"], "keybinds": sub["keybinds"],
            })
            plans[rel] = (session, old, new, labels, locks)
            summary += lines
        return plans, summary

    def _report(self, plans, summary, validation):
        sections = []
        for session, old, new, _, _ in plans.values():
            if old != new:
                sections += session._report(old, new, [], False)["sections"]
        return {
            "changed": any(old != new for _, old, new, _, _ in plans.values()),
            "summary": summary,
            "sections": sections,
            "validation": validation,
        }

    def _validate(self, texts):
        """Validate the whole config with `texts` ({file: new text}) in place, on a copy of its directory."""
        with tempfile.TemporaryDirectory(prefix="umbriel-settings-") as tmp:
            root = os.path.join(tmp, "config")
            shutil.copytree(self.root, root, ignore=shutil.ignore_patterns(".*"))
            for rel, text in texts.items():
                target = os.path.join(root, rel)
                os.makedirs(os.path.dirname(target), exist_ok=True)
                with open(target, "w", encoding="utf-8") as handle:
                    handle.write(text)
            main_text = texts[MAIN] if MAIN in texts else self.session(MAIN).load()[0]
            return ConfigSession(os.path.join(root, MAIN), self.data_dir).validate(main_text)

    def validate(self, text):
        return self._validate({MAIN: text})

    def preview(self, changes, validate=True, check=False):
        plans, summary = self._plan(changes)
        texts = {rel: new for rel, (_, old, new, _, _) in plans.items() if old != new}
        validation = self._validate(texts) if validate and (texts or check) else {"ran": False}
        return self._report(plans, summary, validation)

    def save(self, changes, validate=True, backup=None, before_write=None):
        """Validate the whole config, then back up and write each changed file; return the report."""
        if before_write is not None:
            raise ValueError("Try is not available for this config layout.")
        plans, summary = self._plan(changes)
        changed = {rel: plan for rel, plan in plans.items() if plan[1] != plan[2]}
        report = self._report(plans, summary, {"ran": False})
        if validate and changed:
            report["validation"] = self._validate({rel: plan[2] for rel, plan in changed.items()})
            if report["validation"].get("ran") and not report["validation"].get("valid"):
                report["saved"] = False
                return report
        expected = changes["revision"]["files"]
        for rel, (session, _, _, _, _) in changed.items():
            remove_stale_temp_files(os.path.dirname(session.path), os.path.basename(session.path))
            if session.revision() != expected.get(rel):
                raise ValueError("The config changed while saving. Reload before retrying.")
        snapshots, warnings = {}, []
        for rel, (session, _, new, _, _) in changed.items():
            snapshots[rel] = (backup or create_backup_snapshot)(session.path, session.config_dir)
            write_text_file(session.path, new)
        labels_all = next((plan[3] for plan in changed.values() if plan[3] is not None), None)
        locks = next((plan[4] for plan in changed.values() if plan[4] is not None), None)
        try:
            if labels_all is not None:
                kept = {key: value for key, value in labels_all.items() if any(value)}
                write_text_file(labels_file(self.config_dir), json.dumps(kept, indent=2), 0o600)
        except OSError as error:
            warnings.append(f"Rule names could not be saved: {error}.")
        try:
            if locks is not None and sorted(keybinds.load_locked(self.config_dir)) != locks:
                keybinds.save_locked(locks, self.config_dir)
        except OSError as error:
            warnings.append(f"Keybind locks could not be saved: {error}.")
        if snapshots:
            report["backup"] = snapshots.get(MAIN, next(iter(snapshots.values())))
        if warnings:
            report["warnings"] = warnings
        report["saved"] = True
        return report
