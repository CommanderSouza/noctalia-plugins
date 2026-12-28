"""Tests for watch.py. Every config dir and /proc here is made up in a temporary folder.

The records have the shape Claude Code 2.1.358 writes, as recorded from sessions that talked to a
local stand-in for the API.
"""

import datetime as dt
import json
import os
import subprocess
import sys
import tempfile
import unittest
import unittest.mock
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import watch  # noqa: E402

T0 = 1_798_000_000_000
SID = "11111111-2222-3333-4444-555555555555"


def stamp(ms):
    return dt.datetime.fromtimestamp(ms / 1000, dt.timezone.utc).isoformat().replace("+00:00", "Z")


def notice(task, status):
    return f"<task-notification>\n<task-id>{task}</task-id>\n<status>{status}</status>\n<summary>x</summary>\n</task-notification>"


class WatchTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.base = self.root / "claude"
        self.runtime = self.root / "run"
        self.runtime.mkdir()
        self.log = self.session(100)
        self.watcher = watch.Watcher([str(self.base)], proc=str(self.root / "proc"), runtime=str(self.runtime), discover=False)

    # A made-up session ------------------------------------------------------------------------------

    def session(self, pid, sid=SID, cwd="/tmp/demo", status="busy", since=T0, base=None):
        base = base or self.base
        proc = self.root / f"proc/{pid}"
        proc.mkdir(parents=True, exist_ok=True)
        (proc / "stat").write_text(f"{pid} (claude (x)) S " + " ".join(["0"] * 18) + " 777 0\n")
        (base / "sessions").mkdir(parents=True, exist_ok=True)
        self.status(status, since, pid=pid, sid=sid, cwd=cwd, base=base)
        log = base / "projects" / cwd.replace("/", "-") / f"{sid}.jsonl"
        log.parent.mkdir(parents=True, exist_ok=True)
        log.touch()
        return log

    def status(self, status, since, pid=100, sid=SID, cwd="/tmp/demo", base=None):
        path = (base or self.base) / f"sessions/{pid}.json"
        path.write_text(json.dumps({"pid": pid, "sessionId": sid, "cwd": cwd, "startedAt": T0 - 60000, "procStart": "777",
                                    "status": status, "statusUpdatedAt": since}))
        self.tick = getattr(self, "tick", 0) + 1
        os.utime(path, ns=(self.tick, self.tick))

    def write(self, *records, log=None):
        with open(log or self.log, "a") as f:
            for r in records:
                f.write(json.dumps(r, separators=(",", ":")) + "\n")

    def prompt(self, at=T0, text="PRIVATE words", **more):
        self.write({"type": "user", "timestamp": stamp(at), "message": {"role": "user", "content": text}, **more})

    def claude(self, at, *blocks, **more):
        self.write({"type": "assistant", "timestamp": stamp(at), "message": {"role": "assistant", "content": list(blocks)}, **more})

    def tool(self, at, name, tid="t1", **given):
        self.claude(at, {"type": "tool_use", "id": tid, "name": name, "input": given})

    def result(self, at, tid="t1", data=None):
        self.write({"type": "user", "timestamp": stamp(at), "toolUseResult": data or {},
                    "message": {"role": "user", "content": [{"type": "tool_result", "tool_use_id": tid, "content": "PRIVATE"}]}})

    def look(self, after):
        return self.watcher.look(T0 + after)

    def act(self, after):
        return self.look(after)["act"]

    # What she does ----------------------------------------------------------------------------------

    def test_a_turn_from_prompt_to_done(self):
        self.prompt()
        self.assertEqual(self.act(100), "thinking")
        self.tool(T0 + 1000, "Bash", command="PRIVATE")
        self.assertEqual(self.act(20000), "command")  # for as long as it runs
        self.result(T0 + 30000)
        self.assertEqual(self.act(30100), "thinking")
        self.tool(T0 + 31000, "Edit", "t2")
        self.result(T0 + 31020, "t2")
        self.assertEqual(self.act(31500), "edit")  # over before we looked, and still shown
        self.claude(T0 + 33000, {"type": "text", "text": "PRIVATE"})
        self.assertEqual(self.act(33500), "reply")
        self.status("idle", T0 + 33600)
        self.assertEqual(self.act(34000), "done")
        self.assertEqual(self.act(40000), "idle")

    def test_tools_by_name(self):
        for name, act in {"Bash": "command", "Write": "edit", "Read": "read", "Grep": "read", "WebFetch": "web",
                          "WebSearch": "web", "mcp__x__get_thing": "read", "mcp__chrome__click": "web",
                          "mcp__x__playlist": "tool", "TodoWrite": None, "TaskUpdate": None, "Agent": "team",
                          "TaskStop": "command", "Skill": "read"}.items():
            self.assertEqual(watch.act_for(name), act, name)

    def test_waiting_comes_before_what_runs(self):
        self.prompt()
        self.tool(T0 + 10, "Bash")
        self.status("waiting", T0 + 20)
        self.assertEqual(self.act(5000), "waiting")

    def test_no_cheer_after_an_interruption_or_at_the_start(self):
        self.status("idle", T0)
        self.assertEqual(self.act(100), "idle")
        self.prompt(T0 + 200)
        self.claude(T0 + 900, {"type": "text", "text": "half"})
        self.prompt(T0 + 910, "[Request interrupted by user]")
        self.status("idle", T0 + 915)
        self.assertEqual(self.act(1000), "idle")

    def test_no_cheer_after_a_refusal(self):
        self.prompt()
        self.write({"type": "assistant", "timestamp": stamp(T0 + 500),
                    "message": {"content": [{"type": "text", "text": "no"}], "stop_reason": "refusal"}})
        self.status("idle", T0 + 510)
        self.assertEqual(self.act(600), "idle")

    def test_connection_lost_and_back(self):
        self.prompt()
        self.write({"type": "system", "subtype": "api_error", "timestamp": stamp(T0 + 100), "retryAttempt": 1})
        self.assertEqual(self.act(9000), "offline")
        self.claude(T0 + 9500, {"type": "text", "text": "back"})
        self.assertEqual(self.act(9600), "reply")

    def test_an_error_that_ends_the_turn(self):
        self.prompt()
        self.claude(T0 + 100, {"type": "text", "text": "API Error"}, isApiErrorMessage=True, error="server_error")
        self.status("idle", T0 + 110)
        self.assertEqual(self.act(500), "error")
        self.assertEqual(self.act(11000), "idle")

    def test_out_of_usage_until_the_reset(self):
        self.prompt()
        now = dt.datetime.fromtimestamp(T0 / 1000)
        later = now + dt.timedelta(hours=2)
        said = later.strftime("%I:%M%p").lstrip("0").lower()
        self.claude(T0, {"type": "text", "text": f"You've hit your session limit · resets {said}"},
                    isApiErrorMessage=True, error="rate_limit")
        self.status("idle", T0 + 10)
        state = self.look(1000)
        self.assertEqual((state["act"], state["resets"]), ("limit", said))
        self.assertEqual(self.act(110 * 60000), "limit")
        self.assertEqual(self.act(125 * 60000), "idle")

    def test_a_new_turn_forgets_the_limit_and_the_lost_connection(self):
        self.prompt()
        self.claude(T0 + 10, {"type": "text", "text": "API Error: 429"}, isApiErrorMessage=True, error="rate_limit")
        self.assertEqual(self.act(100), "limit")
        self.status("idle", T0 + 200)
        self.status("busy", T0 + 5000)
        self.assertEqual(self.act(5100), "thinking")  # a slash command leaves no prompt behind
        self.prompt(T0 + 5200)
        self.assertEqual(self.act(5300), "thinking")
        self.write({"type": "system", "subtype": "api_error", "timestamp": stamp(T0 + 6000)})
        self.assertEqual(self.act(6100), "offline")
        self.prompt(T0 + 9000)
        self.assertEqual(self.act(9100), "thinking")

    def test_out_of_usage_without_a_time(self):
        self.prompt()
        self.claude(T0, {"type": "text", "text": "API Error: 429"}, isApiErrorMessage=True, error="rate_limit")
        self.status("idle", T0 + 10)
        self.assertEqual(self.look(1000)["resets"], "")
        self.assertEqual(self.act(6 * 3600000), "idle")
        self.prompt(T0 + 6 * 3600000 + 5)
        self.claude(T0 + 6 * 3600000 + 10, {"type": "text", "text": "hi"})
        self.status("idle", T0 + 6 * 3600000 + 20)
        self.assertEqual(self.act(6 * 3600000 + 100), "done")

    def test_reset_times(self):
        at = dt.datetime(2026, 12, 27, 13, 0)  # a Sunday
        ms = int(at.timestamp() * 1000)
        for text, want in {
            "resets 3:45pm": dt.datetime(2026, 12, 27, 15, 45),
            "resets 9am": dt.datetime(2026, 12, 28, 9, 0),
            "resets 12:00am": dt.datetime(2026, 12, 28, 0, 0),
            "resets Mon 12:00am": dt.datetime(2026, 12, 28, 0, 0),
            "resets Sun 9:00am": dt.datetime(2027, 1, 3, 9, 0),
            "resets Jan 2, 5pm (America/Sao_Paulo)": dt.datetime(2027, 1, 2, 17, 0),
        }.items():
            said, when = watch.reset_time("You've hit your limit · " + text, ms)
            self.assertEqual(dt.datetime.fromtimestamp(when / 1000), want, text)
            self.assertTrue(text.startswith("resets " + said))
        self.assertEqual(watch.reset_time("nothing here", ms), ("", 0))

    def test_compaction_seen_afterwards_and_live_with_the_hook(self):
        self.prompt()
        self.assertEqual(self.act(100), "thinking")
        marker = self.runtime / f"{SID}.compact"
        hook = [str(HERE.parent / "hooks/compact.sh")]
        env = {**os.environ, "XDG_RUNTIME_DIR": str(self.root)}
        given = json.dumps({"session_id": SID, "trigger": "auto"})
        out = subprocess.run(["sh", *hook, "start"], input=given, text=True, env=env, capture_output=True)
        self.assertEqual((out.returncode, out.stdout), (0, ""))  # its stdout would end up in the summary's prompt
        self.assertTrue((self.root / f"noctalia-chouette/{SID}.compact").exists())
        subprocess.run(["sh", *hook, "end"], input=given, text=True, env=env, check=True)
        self.assertFalse((self.root / f"noctalia-chouette/{SID}.compact").exists())

        marker.touch()
        os.utime(marker, ((T0 + 200) / 1000,) * 2)
        self.assertEqual(self.act(5000), "compact")
        self.write({"type": "system", "subtype": "compact_boundary", "timestamp": stamp(T0 + 8000)})
        self.assertEqual(self.act(9000), "compact")
        self.assertEqual(self.act(12000), "thinking")  # though a marker was left behind

    # Her company ------------------------------------------------------------------------------------

    def helper(self, at, agent, tid, name=None):
        self.tool(at, "Agent", tid)
        self.result(at + 10, tid, {"status": "async_launched", "agentId": agent, "name": name})

    def test_helpers_come_and_go(self):
        self.prompt()
        self.helper(T0 + 100, "a1", "t1")
        self.helper(T0 + 200, "a2", "t2", name="scout")
        self.helper(T0 + 300, "a3", "t3")
        self.assertEqual([a["state"] for a in self.look(1000)["agents"]], ["running"] * 3)
        self.write({"type": "queue-operation", "operation": "enqueue", "timestamp": stamp(T0 + 2000), "content": notice("a1", "failed")})
        self.prompt(T0 + 2100, notice("a2", "completed"), origin={"kind": "task-notification"})
        self.write({"type": "queue-operation", "operation": "enqueue", "timestamp": stamp(T0 + 2200), "content": notice("a3", "killed")})
        self.assertEqual([a["state"] for a in self.look(3000)["agents"]], ["failed", "completed", "stopped"])
        self.assertEqual(self.look(9000)["agents"], [])
        self.tool(T0 + 10000, "SendMessage", "t4", to="scout", message="PRIVATE")
        state = self.look(10100)
        self.assertEqual((state["act"], [a["id"] for a in state["agents"]]), ("plane", ["a2"]))  # woken again
        self.tool(T0 + 11000, "SendMessage", "t5", to="someone else", message="PRIVATE")
        self.assertEqual(self.act(11100), "letter")

    def test_a_turn_that_only_waits_for_its_helpers(self):
        self.prompt()
        self.helper(T0 + 100, "a1", "t1")
        self.assertEqual(self.act(5000), "thinking")
        self.claude(T0 + 6000, {"type": "text", "text": "PRIVATE"})
        self.assertEqual(self.act(6100), "reply")
        self.assertEqual(self.act(60000), "team")  # still "busy", but not with a thought
        self.prompt(T0 + 70000, notice("a1", "completed"), origin={"kind": "task-notification"})
        self.assertEqual(self.act(71000), "thinking")

    def test_background_command(self):
        self.prompt()
        self.tool(T0 + 100, "Bash", run_in_background=True)
        self.result(T0 + 150, data={"backgroundTaskId": "b1"})
        self.status("idle", T0 + 300)
        self.assertEqual(self.look(60000)["commands"], ["running"])
        self.write({"type": "queue-operation", "operation": "enqueue", "timestamp": stamp(T0 + 61000), "content": notice("b1", "completed")})
        self.assertEqual(self.look(62000)["commands"], ["completed"])
        self.assertEqual(self.look(70000)["commands"], [])

    def test_a_resumed_session_forgets_what_an_earlier_process_ran(self):
        self.tool(T0 - 90000, "Agent", "t1")
        self.result(T0 - 90000, "t1", {"status": "async_launched", "agentId": "old"})
        self.status("idle", T0)
        self.assertEqual(self.look(100)["agents"], [])

    # Which session ----------------------------------------------------------------------------------

    def test_the_most_urgent_session_is_on_stage_and_two_busy_ones_do_not_flicker(self):
        self.prompt()
        other = "99999999-2222-3333-4444-555555555555"
        self.session(200, other, "/tmp/other", since=T0 + 500)
        self.assertEqual(self.look(1000)["project"], "other")
        self.status("busy", T0 + 2000)
        self.assertEqual(self.look(2100)["project"], "other")
        self.status("waiting", T0 + 3000)
        state = self.look(3100)
        self.assertEqual((state["project"], state["act"]), ("demo", "waiting"))
        self.assertEqual(state["counts"], {"busy": 1, "waiting": 1, "idle": 0})

    def test_an_idle_session_with_company_comes_before_a_plain_idle_one(self):
        self.prompt()
        self.helper(T0 + 100, "a1", "t1")
        self.status("idle", T0 + 300)
        self.session(200, "99999999-2222-3333-4444-555555555555", "/tmp/other", status="idle", since=T0 + 500)
        self.assertEqual(self.look(60000)["project"], "demo")

    def test_leftovers_are_not_sessions(self):
        self.assertEqual(self.act(100), "thinking")
        (self.root / "proc/100/stat").write_text("100 (claude) S " + " ".join(["0"] * 18) + " 888 0\n")
        self.assertEqual(self.act(200), "none")  # its pid belongs to another process now
        (self.root / "proc/100/stat").unlink()
        self.assertEqual(self.act(300), "none")

    def test_config_dirs_of_running_processes(self):
        work = self.root / "work"
        self.session(300, cwd="/tmp/work", base=work)
        (self.root / "proc/300/comm").write_text("claude\n")
        (self.root / "proc/300/environ").write_bytes(b"SECRET=1\0CLAUDE_CONFIG_DIR=" + str(work).encode() + b"\0")
        self.watcher.find_dirs()
        self.assertEqual(self.watcher.dirs, [str(self.base), str(work)])

    # The desktop ------------------------------------------------------------------------------------

    def supply(self, name, **files):
        path = self.root / "power" / name
        path.mkdir(parents=True, exist_ok=True)
        for key, value in files.items():
            (path / key).write_text(f"{value}\n")

    def test_battery(self):
        root = str(self.root / "power")
        self.assertIsNone(watch.battery(root))
        self.supply("AC", type="Mains", online=0)
        self.supply("hidpp_battery_0", type="Battery", scope="Device", capacity=5, status="Discharging")
        self.assertIsNone(watch.battery(root))  # a mouse is not the computer
        self.supply("BAT0", type="Battery", capacity=18, status="Discharging")
        self.assertEqual(watch.battery(root), {"percent": 18, "state": "discharging"})
        self.supply("BAT0", type="Battery", capacity=18, status="Charging")
        self.assertEqual(watch.battery(root)["state"], "charging")
        self.supply("BAT0", type="Battery", capacity=80, status="Not charging")
        self.assertEqual(watch.battery(root)["state"], "plugged")

    def test_only_new_notifications_count(self):
        def reply(number, serial, kind="u"):
            return json.dumps({"type": "method_return", "sender": ":1.9", "destination": ":1.5", "reply_cookie": serial,
                               "payload": {"type": kind, "data": [number]}}, separators=(",", ":")).encode()

        notices = watch.Notices()
        for line, count in (
            (reply(1, 10), 1),
            (reply(2, 11), 2),
            (reply(1, 12), 2),  # an update of the first
            (reply("name", 13, "s"), 2),
            (b'{"type":"method_call","sender":":1.5","cookie":14,"member":"Inhibit"}', 2),
            (reply(77, 14), 2),  # the answer to that, not a notification
            (reply(3, 15), 3),
            (b'half a line "type":"u"', 3),
            (b"", 3),
        ):
            notices.hear(line)
            self.assertEqual(notices.count, count, line)

    def test_without_busctl_she_does_without(self):
        notices = watch.Notices()
        with unittest.mock.patch.dict(os.environ, {"PATH": str(self.root)}):
            notices.wait(0.01)
            notices.wait(0.01)
        self.assertEqual((notices.child, notices.count), (None, 0))

    # Reading ----------------------------------------------------------------------------------------

    def test_half_written_replaced_and_broken_files(self):
        self.prompt()
        line = json.dumps({"type": "assistant", "timestamp": stamp(T0 + 100),
                           "message": {"content": [{"type": "tool_use", "id": "é", "name": "Read"}]}}, ensure_ascii=False).replace('": "', '":"').encode()
        cut = line.index("é".encode()) + 1  # in the middle of a character
        with open(self.log, "ab") as f:
            f.write(line[:cut])
        self.assertEqual(self.act(200), "thinking")
        with open(self.log, "ab") as f:
            f.write(line[cut:] + b"\nnot json \"type\":\"user\"\n[]\n")
        self.assertEqual(self.act(300), "read")
        self.log.write_text("")
        self.prompt(T0 + 400)
        self.assertEqual(self.act(5000), "thinking")
        (self.base / "sessions/100.json").write_text('{"pid": 1')
        self.assertEqual(self.act(5100), "thinking")  # caught while being written: the last good one counts

    def test_only_the_end_of_a_long_transcript_is_read(self):
        self.write(*[{"type": "progress", "data": "x" * 1000}] * 1500)
        self.tool(T0 + 100, "WebSearch")
        self.assertEqual(self.act(200), "web")

    def test_nothing_private_is_told(self):
        self.prompt()
        self.helper(T0 + 10, "a1", "t1", name="PRIVATE")
        self.tool(T0 + 100, "Bash", "t2", command="PRIVATE", description="PRIVATE")
        self.assertNotIn("PRIVATE", json.dumps(self.look(200)))

    def test_as_a_program(self):
        env = {"PATH": os.environ["PATH"], "HOME": str(self.root)}
        command = [sys.executable, str(HERE.parent / "watch.py"), "--only", str(self.base)]
        out = subprocess.run([*command, "--once"], env=env, capture_output=True, text=True, timeout=20)
        self.assertEqual((out.returncode, out.stderr), (0, ""))
        self.assertEqual(json.loads(out.stdout)["act"], "none")  # pid 100 is made up
        with subprocess.Popen(command, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE) as running:
            self.assertTrue(running.stdout.readline())
            running.terminate()  # what Noctalia does when the plugin is turned off
            self.assertEqual(running.wait(5), -15)


if __name__ == "__main__":
    unittest.main()
