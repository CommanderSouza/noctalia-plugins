#!/usr/bin/env python3
"""Tell the Chouette plugin what Claude Code and the desktop are doing, one JSON line per change.

service.luau runs this once, as a long-lived child, and reads its stdout. It only reads files that
Claude Code writes anyway:

  <config dir>/sessions/<pid>.json          one per live process: status busy | idle | waiting
  <config dir>/projects/<cwd>/<id>.jsonl    the transcript, read only from where the last read stopped

Out of these it keeps the kind of thing that is happening (a tool's name, an id, a status, a time).
Prompts, replies, commands and file names are never kept or printed. The one exception is the
project folder's name, for the tooltip.

With --battery it adds the charge of the computer's own battery, from /sys. With --notices it adds
how many notifications came since it started. For that it listens to the *replies* of the
notification service: a reply holds the new notification's number and nothing else, so neither the
text nor the app that sent it ever gets here.

Standard library only. No network, and nothing is written.
"""

from __future__ import annotations

import argparse
import ctypes
import datetime as dt
import glob
import json
import os
import re
import select
import signal
import subprocess
import sys
import time
from pathlib import Path

HEARTBEAT_S = 20.0  # also how a dead reader is noticed: the write fails and we exit
FAST_S, SLOW_S = 0.5, 1.5  # poll gap while something is going on, and while nothing is
DISCOVER_S = 60.0
BATTERY_S = 10.0
LISTEN_AGAIN_S = 60.0
FIRST_READ = 1 << 20  # how much of a transcript that is already there is read back

LINGER_MS = 1500  # a tool that is over between two looks is still shown this long
REPLY_MS = 4000  # a finished piece of text shows as "writing" this long
COMPACTED_MS = 3000
DONE_MS = 6000
ERROR_MS = 10000
LEAVE_MS = 4000  # a helper or background command that ended stays this long to show how
LIMIT_MS = 5 * 3600 * 1000  # out of usage without a known reset time: forget it after this
HOOK_MS = 10 * 60 * 1000  # a compaction marker older than this was left behind

# What to act out for a tool, by name alone. The grouping follows busy-clawd's acts.ts (MIT).
QUIET = re.compile(
    r"^(AskUserQuestion|Todo\w*|Task(Create|Update|List|Get|Output)|EnterPlanMode|ExitPlanMode|"
    r"ScheduleWakeup|ReadNotifications|WaitForMcpServers|EndConversation|StructuredOutput)$"
)
ACTS = (
    (re.compile(r"^(Agent|Task|Workflow)$"), "team"),
    (re.compile(r"^SendMessage$"), "message"),
    (re.compile(r"^(Bash|PowerShell|Monitor|REPL|TaskStop|KillShell)$"), "command"),
    (re.compile(r"^(Edit|MultiEdit|Write|NotebookEdit)$|(write|edit|create)_file"), "edit"),
    (re.compile(r"^Web|browser|chrome|web_?(search|fetch)", re.I), "web"),
    (re.compile(r"^(Read|Grep|Glob|LSP|ToolSearch|Skill)$"), "read"),
    (re.compile(r"(?<![a-z])(read|search|list|get|find|query|fetch|view|status)(?![a-z])"), "read"),
)

NOTICE = re.compile(r"<task-id>([\w-]+)</task-id>.*?<status>(\w+)</status>", re.S)
RESETS = re.compile(
    r"resets\s+(?:at\s+)?((?:(Mon|Tue|Wed|Thu|Fri|Sat|Sun)\w*,?\s+)?"
    r"(?:(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)\w*\s+(\d{1,2}),?\s+)?(?:at\s+)?"
    r"(\d{1,2})(?::(\d\d))?\s*([ap]m))",
    re.I,
)
DAYS = ("mon", "tue", "wed", "thu", "fri", "sat", "sun")
MONTHS = ("jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec")
WANTED = ('"type":"assistant"', '"type":"user"', '"type":"system"', '"type":"queue-operation"')


def act_for(tool: str) -> str | None:
    """The act for a tool, "tool" for one we have no scene for, None for housekeeping."""
    if QUIET.search(tool):
        return None
    for pattern, act in ACTS:
        if pattern.search(tool):
            return act
    return "tool"


def to_ms(stamp: object) -> int:
    try:
        return int(dt.datetime.fromisoformat(str(stamp).replace("Z", "+00:00")).timestamp() * 1000)
    except ValueError:
        return 0


def reset_time(text: str, at_ms: int) -> tuple[str, int]:
    """("Mon 12:00am", epoch ms) out of "... · resets Mon 12:00am", as local time; ("", 0) if absent."""
    m = RESETS.search(text)
    if not m:
        return "", 0
    said, weekday, month, day, hour, minute, half = m.groups()
    base = dt.datetime.fromtimestamp(at_ms / 1000)
    try:
        when = base.replace(
            hour=int(hour) % 12 + (12 if half.lower() == "pm" else 0),
            minute=int(minute or 0), second=0, microsecond=0,
        )
        if month:
            when = when.replace(month=MONTHS.index(month[:3].lower()) + 1, day=int(day))
            if when < base - dt.timedelta(days=1):
                when = when.replace(year=when.year + 1)
        elif weekday:
            when += dt.timedelta(days=(DAYS.index(weekday[:3].lower()) - when.weekday()) % 7)
            if when <= base:
                when += dt.timedelta(days=7)
        elif when <= base:
            when += dt.timedelta(days=1)
    except ValueError:
        return " ".join(said.split()), 0
    return " ".join(said.split()), int(when.timestamp() * 1000)


class Session:
    """What one transcript says, folded record by record."""

    def __init__(self, started_ms: int = 0) -> None:
        self.started = started_ms
        self.offset: int | None = None
        self.inode = 0
        self.rest = b""
        self.pending: dict[str, tuple[str, int]] = {}  # tool_use id -> (act, when)
        self.last_tool = ("", 0)
        self.last_text = 0
        self.prompt = 0  # last time something set Claude to work
        self.answered = 0  # last time a message of Claude's was complete
        self.stopped = 0  # interrupted or refused
        self.retrying = False
        self.limited: tuple[int, str, int] | None = None  # (when, "3:45pm", epoch ms)
        self.failed = 0
        self.compacted = 0
        self.agents: dict[str, dict] = {}
        self.commands: dict[str, dict] = {}

    # Reading -------------------------------------------------------------------------------------

    def read(self, path: str) -> bool:
        """Fold what was added to the file since the last call. True if there was anything."""
        try:
            stat = os.stat(path)
        except OSError:
            return False
        first = self.offset is None
        if not first and (stat.st_ino != self.inode or stat.st_size < self.offset):
            self.__init__(self.started)
            first = True
        if first:
            self.inode, self.offset = stat.st_ino, max(0, stat.st_size - FIRST_READ)
        if stat.st_size == self.offset:
            return False
        skip = first and self.offset > 0  # we land inside a line
        with open(path, "rb") as f:
            f.seek(self.offset)
            data = self.rest + f.read(stat.st_size - self.offset)
        self.offset = stat.st_size
        lines = data.split(b"\n")
        self.rest = lines.pop()  # half-written, or empty
        for raw in lines[1:] if skip else lines:
            line = raw.decode("utf-8", "replace")
            if any(w in line for w in WANTED):
                try:
                    record = json.loads(line)
                except ValueError:
                    continue
                if isinstance(record, dict):
                    self.fold(record)
        return True

    def fold(self, r: dict) -> None:
        if r.get("isSidechain"):
            return
        kind, at = r.get("type"), to_ms(r.get("timestamp"))
        if kind == "queue-operation":
            self.notice(r.get("content"), at)
        elif kind == "system":
            if r.get("subtype") == "api_error":
                self.retrying = True
            elif r.get("subtype") == "compact_boundary":
                self.compacted, self.pending = at, {}
        elif kind in ("assistant", "user"):
            message = r.get("message")
            content = message.get("content") if isinstance(message, dict) else None
            blocks = [b for b in content if isinstance(b, dict)] if isinstance(content, list) else []
            if kind == "assistant":
                self.assistant(r, message or {}, blocks, at)
            else:
                self.user(r, content, blocks, at)

    def assistant(self, r: dict, message: dict, blocks: list[dict], at: int) -> None:
        self.retrying = False
        text = " ".join(str(b.get("text", "")) for b in blocks if b.get("type") == "text")
        if r.get("isApiErrorMessage"):
            if r.get("error") == "rate_limit":
                self.limited = (at, *reset_time(text, at))
            else:
                self.failed = at
            return
        self.limited, self.failed, self.answered = None, 0, at
        if message.get("stop_reason") == "refusal":
            self.stopped = at
        for b in blocks:
            if b.get("type") == "text" and str(b.get("text", "")).strip():
                self.last_text = at
            elif b.get("type") == "tool_use":
                act = act_for(str(b.get("name", "")))
                if act == "message":
                    act = self.message(b.get("input"), at)
                if act:
                    self.pending[str(b.get("id"))] = self.last_tool = (act, at)

    def message(self, given: object, at: int) -> str:
        """A paper plane to a helper of this session, a letter to any other session."""
        to = given.get("to") if isinstance(given, dict) else None
        for key, agent in self.agents.items():
            if to and to in (key, agent["name"]):
                agent.update(state="running", at=at)  # a finished helper is woken by it
                return "plane"
        return "letter"

    def user(self, r: dict, content: object, blocks: list[dict], at: int) -> None:
        results = [b for b in blocks if b.get("type") == "tool_result"]
        for b in results:
            self.pending.pop(str(b.get("tool_use_id")), None)
        done = r.get("toolUseResult")
        if results and isinstance(done, dict):
            if done.get("status") == "async_launched" and done.get("agentId"):
                self.start(self.agents, str(done["agentId"]), at, done.get("name"))
            elif done.get("backgroundTaskId"):
                self.start(self.commands, str(done["backgroundTaskId"]), at)
        if results:
            return
        text = content if isinstance(content, str) else " ".join(str(b.get("text", "")) for b in blocks)
        if text.startswith("[Request interrupted by user"):
            self.stopped, self.pending, self.retrying = at, {}, False
        elif text.startswith("<task-notification>"):
            self.notice(text, at)
            self.prompt = at
        elif not r.get("isMeta") and not r.get("isCompactSummary") and not text.startswith("<"):
            self.prompt, self.pending, self.retrying = at, {}, False

    def start(self, group: dict[str, dict], key: str, at: int, name: object = None) -> None:
        # A resumed session's transcript still lists what an earlier process left running.
        if at >= self.started:
            group[key] = {"state": "running", "at": at, "name": name if isinstance(name, str) else ""}

    def notice(self, text: object, at: int) -> None:
        if not isinstance(text, str) or not text.startswith("<task-notification>"):
            return
        m = NOTICE.search(text)
        for group in (self.agents, self.commands) if m else ():
            item = group.get(m[1])
            if item and item["state"] == "running":
                item.update(state=m[2] if m[2] in ("completed", "failed") else "stopped", at=at)

    # Telling -------------------------------------------------------------------------------------

    @staticmethod
    def present(group: dict[str, dict], now: int) -> list[tuple[str, dict]]:
        """What still runs, and what ended a moment ago."""
        return [(k, v) for k, v in group.items() if v["state"] == "running" or now - v["at"] < LEAVE_MS]

    def act(self, status: str, since: int, compacting: int, now: int) -> tuple[str, int]:
        """(act, since when) for this session."""
        if status == "waiting":
            return "waiting", since
        if self.compacted and now - self.compacted < COMPACTED_MS:
            return "compact", self.compacted
        if status == "busy":
            if compacting > self.compacted and compacting >= since - 2000:
                return "compact", compacting
            if self.limited and self.limited[0] >= max(self.prompt, since):  # not one from before this turn
                return "limit", self.limited[0]
            if self.retrying:
                return "offline", since
            tools = [t for t in self.pending.values() if t[0] != "team"]
            if tools:
                return max(tools, key=lambda t: t[1])
            if now - self.last_tool[1] < LINGER_MS and self.last_tool[1] >= self.last_text:
                return self.last_tool
            if now - self.last_text < REPLY_MS and self.last_text >= self.prompt:
                return "reply", self.last_text
            if self.pending:
                return max(self.pending.values(), key=lambda t: t[1])
            helped = any(a["state"] == "running" for a in self.agents.values())
            if helped and self.last_text > max(self.prompt, self.last_tool[1]):
                return "team", self.last_text  # its own turn is over: "busy" now means the helpers
            return "thinking", max(self.prompt, self.last_tool[1], since)
        if self.limited:
            at, _, resets = self.limited
            if now < (resets or at + LIMIT_MS):
                return "limit", at
            return "idle", resets or at + LIMIT_MS
        if self.failed and now - self.failed < ERROR_MS:
            return "error", self.failed
        finished = self.prompt >= self.started and self.answered >= self.prompt > 0
        if finished and self.stopped < self.answered and now - since < DONE_MS and since - self.answered < 5000:
            return "done", since
        return "idle", since


RANK = {"waiting": 0, "limit": 3, "idle": 4}


class Watcher:
    def __init__(self, dirs: list[str], proc: str = "/proc", runtime: str = "", discover: bool = True) -> None:
        self.asked = [os.path.abspath(os.path.expanduser(d)) for d in dirs]
        self.dirs = list(self.asked)
        self.proc, self.runtime, self.discover = proc, runtime, discover
        self.next_discovery = 0.0
        self.files: dict[str, tuple[int, dict]] = {}
        self.sessions: dict[tuple, Session] = {}
        self.paths: dict[str, str] = {}
        self.focus: tuple | None = None

    def find_dirs(self) -> None:
        """Config dirs of running Claude Code processes. Only CLAUDE_CONFIG_DIR is taken from their environment."""
        found = list(self.asked)
        for comm in glob.glob(f"{self.proc}/[0-9]*/comm"):
            try:
                if Path(comm).read_text().strip() != "claude":
                    continue
                for item in Path(comm).with_name("environ").read_bytes().split(b"\0"):
                    if item.startswith(b"CLAUDE_CONFIG_DIR="):
                        found.append(os.path.abspath(os.fsdecode(item[18:])))
            except OSError:
                continue
        self.dirs = [d for d in dict.fromkeys(found) if os.path.isdir(d)]

    def alive(self, pid: int, start: object) -> bool:
        """The process is there, and its pid was not handed to another one since."""
        try:
            stat = Path(f"{self.proc}/{pid}/stat").read_text()
        except OSError:
            return False
        fields = stat.rpartition(")")[2].split()
        return not start or len(fields) < 20 or fields[19] == str(start)

    def live(self) -> list[tuple[str, dict]]:
        """(config dir, state file) of each running session."""
        out, seen = [], {}
        for base in self.dirs:
            for path in glob.glob(glob.escape(base) + "/sessions/*.json"):
                try:
                    stamp = os.stat(path).st_mtime_ns
                    known = self.files.get(path)
                    if known and known[0] == stamp:
                        state = known[1]
                    else:
                        state = json.loads(Path(path).read_bytes())
                except (OSError, ValueError):  # gone, or being written: keep what we had
                    if path not in self.files:
                        continue
                    stamp, state = self.files[path]
                if not isinstance(state, dict) or not isinstance(state.get("pid"), int):
                    continue
                seen[path] = (stamp, state)
                if self.alive(state["pid"], state.get("procStart")):
                    out.append((base, state))
        self.files = seen
        return out

    def transcript(self, base: str, state: dict) -> str:
        sid = str(state.get("sessionId", ""))
        if not re.fullmatch(r"[\w-]+", sid):
            return ""
        if sid not in self.paths or not os.path.exists(self.paths[sid]):
            slug = re.sub(r"[^A-Za-z0-9]", "-", str(state.get("cwd", "")))
            path = f"{base}/projects/{slug}/{sid}.jsonl"
            if not os.path.exists(path):  # a very long folder name is shortened, and a session can move
                path = next(iter(glob.glob(f"{glob.escape(base)}/projects/*/{sid}.jsonl")), "")
            if not path:
                return ""
            self.paths[sid] = path
        return self.paths[sid]

    def compacting(self, sid: str, now: int) -> int:
        """When the optional PreCompact hook said a compaction began; 0 if none runs."""
        if not self.runtime:
            return 0
        try:
            at = int(os.stat(f"{self.runtime}/{sid}.compact").st_mtime * 1000)
        except OSError:
            return 0
        return at if now - at < HOOK_MS else 0

    def look(self, now: int) -> dict:
        """One look at everything: what the character should act out now."""
        if self.discover and time.monotonic() >= self.next_discovery:
            self.next_discovery = time.monotonic() + DISCOVER_S
            self.find_dirs()
        rows, keep = [], {}
        counts = {"busy": 0, "waiting": 0, "idle": 0}
        for base, state in self.live():
            key = (state["pid"], state.get("sessionId"))
            session = self.sessions.get(key) or Session(int(state.get("startedAt") or 0))
            keep[key] = session
            path = self.transcript(base, state)
            if path:
                session.read(path)
            status = state.get("status") if state.get("status") in counts else "idle"
            counts[status] += 1
            since = int(state.get("statusUpdatedAt") or state.get("updatedAt") or 0)
            act, at = session.act(status, since, self.compacting(str(key[1]), now), now)
            rank = RANK.get(act, 1 if status == "busy" else 2)
            if act == "idle" and (session.present(session.agents, now) or session.present(session.commands, now)):
                rank = 2  # idle, but with something of its own still running
            rows.append((rank, -since, key, act, at, state, session))
        self.sessions = keep
        if not rows:
            self.focus = None
            return {"act": "none", "since": 0, "project": "", "agents": [], "commands": [], "resets": "",
                    "counts": counts}
        rows.sort(key=lambda row: row[:2])
        # Stay with the session on stage while it is as urgent as the best one, so two busy ones don't flicker.
        chosen = next((r for r in rows if r[2] == self.focus and r[0] == rows[0][0]), rows[0])
        self.focus = chosen[2]
        _, _, _, act, at, state, session = chosen
        return {
            "act": act,
            "since": at,
            "project": os.path.basename(str(state.get("cwd", "")).rstrip("/")),
            "agents": [{"id": k, "state": v["state"], "at": v["at"]} for k, v in session.present(session.agents, now)],
            "commands": [v["state"] for _, v in session.present(session.commands, now)],
            "resets": session.limited[1] if act == "limit" and session.limited else "",
            "counts": counts,
        }


def battery(root: str = "/sys/class/power_supply") -> dict | None:
    """{"percent", "state"} of the computer's own battery, or None. A mouse or a headset has scope Device."""
    levels, states = [], []
    for supply in sorted(glob.glob(f"{root}/*")):
        def read(name: str) -> str:
            try:
                return Path(supply, name).read_text().strip()
            except OSError:
                return ""
        if read("type") == "Battery" and read("scope") != "Device" and read("capacity").isdigit():
            levels.append(int(read("capacity")))
            states.append(read("status"))
    if not levels:
        return None
    state = "discharging" if "Discharging" in states else "charging" if "Charging" in states else "plugged"
    return {"percent": round(sum(levels) / len(levels)), "state": state}


class Notices:
    """Counts new notifications without seeing them."""

    # Noctalia answers for the screen saver too, and that reply is a lone number as well. So the
    # requests behind those are listened for, to leave their replies out.
    MATCHES = (
        "type='method_return',sender='org.freedesktop.Notifications'",
        "type='method_call',interface='org.freedesktop.ScreenSaver',member='Inhibit'",
    )

    def __init__(self) -> None:
        self.count = 0
        self.known: list[int] = []  # numbers seen: an update of a notification answers with the old one
        self.others: list[tuple] = []
        self.rest = b""
        self.child: subprocess.Popen | None = None
        self.next_start = 0.0

    def start(self) -> None:
        if self.child or time.monotonic() < self.next_start:
            return
        self.next_start = time.monotonic() + LISTEN_AGAIN_S
        command = ["busctl", "--user", "monitor", "--json=short", *(f"--match={m}" for m in self.MATCHES)]
        libc = ctypes.CDLL(None)
        try:
            self.child = subprocess.Popen(
                command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                preexec_fn=lambda: libc.prctl(1, signal.SIGTERM),  # PR_SET_PDEATHSIG: never outlive us
            )
        except OSError:
            self.next_start = float("inf")  # no busctl here: she does without
            return
        os.set_blocking(self.child.stdout.fileno(), False)
        self.known, self.others, self.rest = [], [], b""  # a new bus counts from the start

    def wait(self, seconds: float) -> None:
        """Sleep, but not past a new notification."""
        self.start()
        end, before = time.monotonic() + seconds, self.count
        while self.count == before and (left := end - time.monotonic()) > 0:
            if not self.child:
                time.sleep(left)
                return
            if not select.select([self.child.stdout], [], [], left)[0]:
                return
            data = os.read(self.child.stdout.fileno(), 1 << 16)
            if not data:  # the bus went away
                self.child.wait()
                self.child = None
                continue
            *lines, self.rest = (self.rest + data).split(b"\n")
            for line in lines:
                self.hear(line)

    def hear(self, line: bytes) -> None:
        if b'"type":"u"' not in line and b'"member":"Inhibit"' not in line:
            return
        try:
            message = json.loads(line)
            if message["type"] == "method_call":
                self.others = [*self.others, (message["sender"], message["cookie"])][-20:]
                return
            number = message["payload"]["data"][0]
            if (message["destination"], message["reply_cookie"]) in self.others or number in self.known:
                return
        except (ValueError, KeyError, IndexError, TypeError):
            return
        self.known = [*self.known, number][-200:]
        self.count += 1


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("dirs", nargs="*", help="extra Claude Code config dirs")
    p.add_argument("--only", action="store_true", help="only the dirs given: not the default one, nor those of running sessions")
    p.add_argument("--battery", action="store_true", help="add the battery's charge")
    p.add_argument("--notices", action="store_true", help="add how many notifications came")
    p.add_argument("--once", action="store_true", help="print one line and exit")
    a = p.parse_args()
    runtime = os.environ.get("XDG_RUNTIME_DIR")
    home = os.environ.get("CLAUDE_CONFIG_DIR") or "~/.claude"
    watcher = Watcher(
        a.dirs if a.only else [home, *a.dirs],
        runtime=f"{runtime}/noctalia-chouette" if runtime else "",
        discover=not a.only,
    )
    notices = Notices() if a.notices else None
    charge, next_charge = None, 0.0
    last, said = None, 0.0
    while True:
        state = watcher.look(int(time.time() * 1000))
        if a.battery:
            if time.monotonic() >= next_charge:
                charge, next_charge = battery(), time.monotonic() + BATTERY_S
            if charge:
                state["battery"] = charge
        if notices:
            state["notices"] = notices.count
        line = json.dumps(state, separators=(",", ":"), ensure_ascii=False)
        if a.once or line != last or time.monotonic() - said >= HEARTBEAT_S:
            try:
                print(line, flush=True)
            except BrokenPipeError:
                os.dup2(os.open(os.devnull, os.O_WRONLY), sys.stdout.fileno())
                return 0
            last, said = line, time.monotonic()
        if a.once:
            return 0
        gap = SLOW_S if state["act"] in ("none", "idle") else FAST_S
        notices.wait(gap) if notices else time.sleep(gap)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(130)
