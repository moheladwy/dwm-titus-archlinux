#!/usr/bin/env python3
"""Unit tests for dwm-quickshell-agent-pulse against fixture Claude and Codex homes.

No network and no X: usage, status and version answers come from seeded
caches, and Codex's live session is a stand-in process named "codex".
"""
import base64
import contextlib
import importlib.machinery
import importlib.util
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest
import wave

sys.dont_write_bytecode = True
repo = Path(__file__).resolve().parents[1]
helper_path = repo / "scripts/dwm-quickshell-agent-pulse"


def load_helper():
    loader = importlib.machinery.SourceFileLoader("agent_pulse", str(helper_path))
    spec = importlib.util.spec_from_loader(loader.name, loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


def iso(ts):
    return time.strftime("%Y-%m-%dT%H:%M:%S.000Z", time.gmtime(ts))


def jwt(claims):
    body = base64.urlsafe_b64encode(json.dumps(claims).encode()).decode().rstrip("=")
    return "e30." + body + ".sig"


class AgentPulseTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(dir=os.environ.get("TMPDIR"))
        self.home = Path(self.tmp.name) / "home"
        self.cache = Path(self.tmp.name) / "cache"
        self.project = self.home / "work" / "atlas-api"
        self.project.mkdir(parents=True)
        self.env = {k: os.environ.get(k) for k in ("HOME", "XDG_CACHE_HOME", "CLAUDE_CONFIG_DIR", "CODEX_HOME")}
        os.environ["HOME"] = str(self.home)
        os.environ["XDG_CACHE_HOME"] = str(self.cache)
        os.environ.pop("CLAUDE_CONFIG_DIR", None)
        os.environ.pop("CODEX_HOME", None)
        self.m = load_helper()
        self.now = time.time()
        self.children = []

    def tearDown(self):
        for child in self.children:
            child.kill()
            child.wait()
        for k, v in self.env.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v
        self.tmp.cleanup()

    def capture(self, fn, *args):
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            fn(*args)
        return json.loads(buf.getvalue())

    # ------------------------------------------------------------ claude

    def claude_fixture(self, status="busy"):
        root = self.home / ".claude"
        slug = "".join(c if c.isalnum() else "-" for c in str(self.project))
        tdir = root / "projects" / slug
        tdir.mkdir(parents=True)
        sid = "11111111-2222-3333-4444-555555555555"
        ts = iso(self.now - 60)
        lines = [
            {"type": "user", "cwd": str(self.project), "sessionId": sid, "timestamp": ts, "gitBranch": "feat/orders",
             "permissionMode": "plan", "message": {"content": "Migrate the orders table"}},
            {"type": "ai-title", "aiTitle": "Migrate orders table to new schema", "timestamp": ts},
            {"type": "assistant", "timestamp": ts, "message": {"id": "msg1", "model": "claude-opus-5-5",
             "usage": {"input_tokens": 1000, "output_tokens": 500, "cache_read_input_tokens": 20000,
                       "cache_creation_input_tokens": 3000},
             "content": [{"type": "tool_use", "id": "tu1", "name": "Bash",
                          "input": {"command": "cd /x && pnpm prisma migrate deploy"}}]}},
            # The same message again (streamed twice): counted once.
            {"type": "assistant", "timestamp": ts, "message": {"id": "msg1", "model": "claude-opus-5-5",
             "usage": {"input_tokens": 1000, "output_tokens": 500}, "content": []}},
        ]
        (tdir / (sid + ".jsonl")).write_text("".join(json.dumps(x) + "\n" for x in lines))
        sessions = root / "sessions"
        sessions.mkdir(parents=True)
        (sessions / "s.json").write_text(json.dumps({
            "pid": os.getpid(), "sessionId": sid, "cwd": str(self.project), "status": status,
            "statusUpdatedAt": int((self.now - 30) * 1000), "startedAt": int((self.now - 600) * 1000), "version": "2.1.0"}))
        jobs = root / "jobs" / "job1"
        jobs.mkdir(parents=True)
        (jobs / "state.json").write_text(json.dumps({"name": "nightly", "state": "blocked", "needs": "approve deploy",
            "cwd": str(self.project), "tokens": 1200, "updatedAt": iso(self.now - 100), "sessionId": sid}))
        (root / ".credentials.json").write_text(json.dumps({"claudeAiOauth": {
            "accessToken": "secret-token", "expiresAt": int((self.now + 3600) * 1000),
            "refreshTokenExpiresAt": int((self.now + 10 * 86400) * 1000), "subscriptionType": "max"}}))
        (root / "mcp-needs-auth-cache.json").write_text(json.dumps({"plugin:figma:figma": {"timestamp": 1}}))
        (self.home / ".claude.json").write_text(json.dumps({"oauthAccount": {
            "displayName": "Dana", "emailAddress": "dana@example.invalid", "organizationName": "Example Org",
            "organizationRole": "admin", "planDisplayName": "Max"}}))
        (root / "skills" / "deploy").mkdir(parents=True)
        (root / "skills" / "deploy" / "SKILL.md").write_text("---\nname: deploy\ndescription: Ship it\n---\nbody\n")
        return sid

    def test_claude_sessions_busy(self):
        sid = self.claude_fixture("busy")
        doc = self.m.Claude().sessions_doc()
        self.assertTrue(doc["ok"])
        s = doc["sessions"][0]
        self.assertEqual(s["sessionId"], sid)
        self.assertEqual(s["key"], str(os.getpid()))
        self.assertEqual(s["status"], "busy")
        self.assertEqual(s["project"], "atlas-api")
        self.assertEqual(s["title"], "Migrate orders table to new schema")
        self.assertEqual(s["branch"], "feat/orders")
        self.assertEqual(s["modelName"], "Opus 5.5")
        self.assertEqual(s["mode"], "plan")
        self.assertEqual(s["tokens"], 1000 + 500 + 3000 + 20000)
        self.assertEqual(s["doing"]["tool"], "Bash")
        self.assertEqual(s["doing"]["detail"], "pnpm prisma migrate deploy")
        self.assertGreater(s["cost"], 0)
        self.assertIn(os.getpid(), s["chain"])

    def test_claude_sessions_waiting_is_an_approval(self):
        self.claude_fixture("waiting")
        s = self.m.Claude().sessions_doc()["sessions"][0]
        self.assertEqual(s["status"], "waiting")
        self.assertEqual(s["waitKind"], "approval")
        self.assertEqual(s["approval"]["tool"], "Bash")

    def test_a_malformed_registry_file_hides_nothing_else(self):
        self.claude_fixture("busy")
        (self.home / ".claude" / "sessions" / "broken.json").write_text(json.dumps({"pid": "not-a-pid"}))
        doc = self.m.Claude().sessions_doc()
        self.assertEqual(len(doc["sessions"]), 1)

    def test_watch_cache_matches_the_disk_cache(self):
        self.claude_fixture("busy")
        c = self.m.Claude()
        live = c.sessions_doc(self.m.LiveCache(c))["sessions"][0]
        disk = c.sessions_doc()["sessions"][0]
        for key in ("tokens", "title", "doing", "context", "mode"):
            self.assertEqual(live[key], disk[key], key)

    def test_claude_scan_jobs_health_inventory(self):
        sid = self.claude_fixture()
        c = self.m.Claude()
        scan = self.capture(c.cmd_scan)
        self.assertTrue(scan["ok"])
        self.assertTrue(scan["costs"])
        self.assertEqual(scan["today"]["tokens"], 24500)
        self.assertEqual(len(scan["chart"]), 7)
        self.assertEqual(scan["recent"][0]["sessionId"], sid)
        self.assertEqual(scan["projects"][0]["project"], "atlas-api")
        self.assertEqual(scan["folders"][0]["cwd"], str(self.project))
        jobs = self.capture(c.cmd_jobs)
        self.assertEqual(jobs["jobs"][0]["state"], "blocked")
        health = self.capture(c.cmd_health)
        self.assertTrue(health["signedIn"])
        self.assertEqual(health["plan"], "max")
        self.assertEqual(health["mcpNeedsAuth"][0]["name"], "figma")
        self.assertEqual(health["account"], {"name": "Dana", "email": "dana@example.invalid",
                                             "organization": "Example Org", "role": "admin", "plan": "Max"})
        self.assertNotIn("secret-token", json.dumps(health))
        inv = self.capture(c.cmd_inventory)
        self.assertEqual(inv["skills"][0]["name"], "deploy")

    def test_claude_usage_uses_the_cache_without_network(self):
        self.claude_fixture()
        c = self.m.Claude()
        Path(c.cache).mkdir(parents=True)
        result = {"windows": [{"id": "session", "label": "Session", "group": "session", "pct": 42.0,
                               "resetsAt": self.now + 3600, "windowSec": 18000}], "breakdown": [], "extra": None}
        (Path(c.cache) / "usage.json").write_text(json.dumps({"at": self.now - 10, "result": result, "retryAt": 0}))

        def no_network(*_a, **_k):
            raise AssertionError("the usage endpoint was called")
        self.m.http_json = no_network
        usage = self.capture(c.cmd_usage, False)
        self.assertEqual(usage["windows"][0]["pct"], 42.0)
        self.assertEqual(usage["plan"], "Max")
        self.assertEqual(usage["source"], "api")

    def test_claude_normalise_usage(self):
        raw = {"limits": [{"kind": "session", "percent": 42, "resets_at": "2030-01-01T00:00:00Z"},
                          {"kind": "weekly_all", "percent": 58},
                          {"kind": "weekly_model", "group": "weekly", "percent": 23, "scope": {"model": {"display_name": "Fable"}}}],
               "seven_day_breakdown": {"rows": [{"key": "code", "display_name": "Claude Code", "percent": 81}]}}
        u = self.m.Claude.normalise_usage(raw)
        self.assertEqual([w["id"] for w in u["windows"]], ["session", "weekly", "model:Fable"])
        self.assertEqual(u["windows"][2]["label"], "Weekly \u00b7 Fable")
        self.assertEqual(u["breakdown"][0]["pct"], 81)

    # ------------------------------------------------------------ codex

    def codex_fixture(self, busy=True):
        root = self.home / ".codex"
        day = root / "sessions" / "2026" / "12" / "17"
        day.mkdir(parents=True)
        sid = "01a2842d-87ec-7bf0-8627-dc1ba3a5efa0"
        t0 = time.time()
        rl = {"primary": {"used_percent": 49.0, "window_minutes": 300, "resets_at": int(self.now + 7200)},
              "secondary": {"used_percent": 8.0, "window_minutes": 10080, "resets_at": int(self.now + 5 * 86400)},
              "plan_type": "plus", "credits": {"has_credits": False}}
        usage1 = {"input_tokens": 34689, "cached_input_tokens": 7296, "output_tokens": 284, "total_tokens": 34973}
        usage2 = {"input_tokens": 1000, "cached_input_tokens": 500, "output_tokens": 100, "total_tokens": 1100}
        total2 = {k: usage1[k] + usage2[k] for k in usage1}
        lines = [
            {"timestamp": iso(t0), "type": "session_meta", "payload": {"id": sid, "cwd": str(self.project),
             "cli_version": "0.172.0", "source": "cli", "git": {"branch": "main"}}},
            {"timestamp": iso(t0), "type": "event_msg", "payload": {"type": "task_started", "model_context_window": 475000}},
            {"timestamp": iso(t0), "type": "turn_context", "payload": {"model": "gpt-5.2-codex", "cwd": str(self.project),
             "approval_policy": "on-request", "sandbox_policy": {"type": "workspace-write"}}},
            {"timestamp": iso(t0), "type": "event_msg", "payload": {"type": "item_completed", "item": {"type": "UserMessage",
             "content": [{"type": "text", "text": "[Image #1] fix the flaky test"}]}}},
            {"timestamp": iso(t0), "type": "response_item", "payload": {"type": "function_call", "name": "shell",
             "call_id": "c1", "arguments": json.dumps({"command": ["bash", "-lc", "npm test"]})}},
            {"timestamp": iso(t0), "type": "event_msg", "payload": {"type": "token_count", "rate_limits": rl,
             "info": {"total_token_usage": usage1, "last_token_usage": usage1, "model_context_window": 475000}}},
            # A repeated reading spends nothing new.
            {"timestamp": iso(t0), "type": "event_msg", "payload": {"type": "token_count", "rate_limits": rl,
             "info": {"total_token_usage": usage1, "last_token_usage": usage1}}},
            {"timestamp": iso(t0), "type": "event_msg", "payload": {"type": "token_count",
             "info": {"total_token_usage": total2, "last_token_usage": usage2}}},
        ]
        if not busy:
            lines.append({"timestamp": iso(t0), "type": "event_msg", "payload": {"type": "task_complete"}})
        path = day / f"rollout-2026-12-17T15-25-06-{sid}.jsonl"
        path.write_text("".join(json.dumps(x) + "\n" for x in lines))
        (root / "session_index.jsonl").write_text(json.dumps({"id": sid, "thread_name": "Fix flaky test"}) + "\n")
        (root / "auth.json").write_text(json.dumps({"auth_mode": "chatgpt", "last_refresh": iso(self.now - 3600),
            "tokens": {"access_token": jwt({"exp": int(self.now + 600)}),
                       "id_token": jwt({"email": "sam@example.invalid", "name": "Sam", "auth_provider": "google",
                                        "https://api.openai.com/auth": {"chatgpt_plan_type": "plus",
                                        "organizations": [{"title": "Personal", "role": "owner", "is_default": True}]}})}}))
        (root / "config.toml").write_text('[mcp_servers.github]\nurl = "https://example.invalid"\n'
                                          '[mcp_servers.local]\ncommand = "node"\nenabled = false\n'
                                          '[plugins."figma@official"]\nenabled = true\n')
        return sid, path

    def stand_in_codex(self):
        """A process named codex, in the project folder, started before the rollout."""
        child = subprocess.Popen(["codex", "60"], executable="/usr/bin/sleep", cwd=str(self.project))
        self.children.append(child)
        time.sleep(0.1)
        return child

    def test_codex_tokens_and_history(self):
        sid, _ = self.codex_fixture()
        c = self.m.Codex()
        scan = self.capture(c.cmd_scan)
        self.assertFalse(scan["costs"])
        self.assertEqual(scan["today"]["tokens"], 34973 + 1100)
        self.assertEqual(scan["today"]["cost"], 0)
        r = scan["recent"][0]
        self.assertEqual(r["sessionId"], sid)
        self.assertEqual(r["title"], "Fix flaky test")
        self.assertEqual(r["prompt"], "fix the flaky test")
        self.assertEqual(r["model"], "GPT-5.2 Codex")
        self.assertEqual(r["branch"], "main")
        self.assertEqual(scan["models"][0]["messages"], 2)

    def test_codex_live_session(self):
        # Codex starts, then writes its rollout.
        child = self.stand_in_codex()
        sid, _ = self.codex_fixture(busy=True)
        doc = self.m.Codex().sessions_doc()
        live = [s for s in doc["sessions"] if s["pid"] == child.pid]
        self.assertEqual(len(live), 1, doc)
        s = live[0]
        self.assertEqual(s["sessionId"], sid)
        self.assertEqual(s["key"], f"{child.pid}:{sid}")
        self.assertEqual(s["status"], "busy")
        self.assertEqual(s["doing"]["tool"], "shell")
        self.assertEqual(s["doing"]["detail"], "npm test")
        self.assertEqual(s["contextMax"], 475000)
        self.assertEqual(s["context"], 1100)
        self.assertEqual(s["title"], "Fix flaky test")

    def test_codex_resumed_session_matches_by_mtime(self):
        # A resumed session appends to an older rollout started before the process.
        _, path = self.codex_fixture(busy=True)
        aged = []
        for line in path.read_text().splitlines():
            o = json.loads(line)
            o["timestamp"] = iso(time.time() - 3 * 3600)
            aged.append(json.dumps(o))
        path.write_text("\n".join(aged) + "\n")
        os.utime(path, (time.time() - 3 * 3600, time.time() - 3 * 3600))
        child = self.stand_in_codex()
        with path.open("a") as f:
            f.write(json.dumps({"timestamp": iso(time.time()), "type": "event_msg",
                                "payload": {"type": "task_started"}}) + "\n")
        live = [s for s in self.m.Codex().sessions_doc()["sessions"] if s["pid"] == child.pid]
        self.assertEqual(len(live), 1)
        self.assertEqual(live[0]["status"], "busy")

    def test_codex_idle_session_waits(self):
        child = self.stand_in_codex()
        self.codex_fixture(busy=False)
        live = [s for s in self.m.Codex().sessions_doc()["sessions"] if s["pid"] == child.pid]
        self.assertEqual(live[0]["status"], "waiting")
        self.assertEqual(live[0]["waitKind"], "idle")
        self.assertIsNone(live[0]["doing"])

    LIVE = {"plan_type": "plus", "rate_limit": {"allowed": False, "limit_reached": True,
            "primary_window": {"used_percent": 100, "limit_window_seconds": 18000, "reset_after_seconds": 3139},
            "secondary_window": {"used_percent": 31, "limit_window_seconds": 604800, "reset_at": 1798115438}},
            "credits": {"has_credits": False}}

    def test_codex_usage_comes_from_the_account(self):
        self.codex_fixture()
        calls = []

        def fake_http(url, headers=None, timeout=10):
            calls.append((url, headers))
            return self.LIVE
        self.m.http_json = fake_http
        usage = self.capture(self.m.Codex().cmd_usage, False)
        self.assertEqual(calls[0][0], "https://chatgpt.com/backend-api/wham/usage")
        self.assertTrue(calls[0][1]["Authorization"].startswith("Bearer "))
        self.assertEqual(usage["source"], "account")
        self.assertFalse(usage["stale"])
        self.assertEqual(usage["plan"], "Plus")
        ids = {w["id"]: w for w in usage["windows"]}
        self.assertEqual(ids["session"]["pct"], 100.0)
        self.assertEqual(ids["session"]["windowSec"], 18000)
        self.assertAlmostEqual(ids["session"]["resetsAt"], time.time() + 3139, delta=5)
        self.assertEqual(ids["weekly"]["pct"], 31.0)
        self.assertEqual(ids["weekly"]["resetsAt"], 1798115438)
        self.assertNotIn("Bearer", json.dumps(usage))
        # A second read within the cache age asks nothing.
        self.capture(self.m.Codex().cmd_usage, False)
        self.assertEqual(len(calls), 1)

    def test_codex_usage_falls_back_to_the_local_record(self):
        import urllib.error
        self.codex_fixture()

        def offline(*_a, **_k):
            raise urllib.error.URLError("down")
        self.m.http_json = offline
        usage = self.capture(self.m.Codex().cmd_usage, False)
        self.assertEqual(usage["source"], "local")
        self.assertTrue(usage["stale"])
        self.assertEqual(usage["error"], "offline")
        ids = {w["id"]: w for w in usage["windows"]}
        self.assertEqual(ids["session"]["pct"], 49.0)
        self.assertEqual(ids["weekly"]["pct"], 8.0)

    def test_codex_expired_token_is_not_used(self):
        self.codex_fixture()
        auth = self.home / ".codex" / "auth.json"
        data = json.loads(auth.read_text())
        data["tokens"]["access_token"] = jwt({"exp": int(time.time() - 60)})
        auth.write_text(json.dumps(data))

        def no_network(*_a, **_k):
            raise AssertionError("an expired token was sent")
        self.m.http_json = no_network
        usage = self.capture(self.m.Codex().cmd_usage, False)
        self.assertIn("expired", usage["error"])
        self.assertEqual(usage["source"], "local")

    def test_codex_window_that_reset_reads_zero(self):
        import urllib.error
        _, path = self.codex_fixture()
        text = path.read_text().replace(str(int(self.now + 7200)), str(int(self.now - 60)))
        path.write_text(text)

        def offline(*_a, **_k):
            raise urllib.error.URLError("down")
        self.m.http_json = offline
        usage = self.capture(self.m.Codex().cmd_usage, False)
        session = [w for w in usage["windows"] if w["id"] == "session"][0]
        self.assertEqual(session["pct"], 0.0)

    def test_codex_health_and_inventory(self):
        self.codex_fixture()
        c = self.m.Codex()
        health = self.capture(c.cmd_health)
        self.assertTrue(health["signedIn"])
        self.assertEqual(health["plan"], "plus")
        self.assertEqual(health["authMode"], "chatgpt")
        self.assertEqual(health["account"]["email"], "sam@example.invalid")
        self.assertEqual(health["account"]["name"], "Sam")
        self.assertEqual(health["account"]["organization"], "Personal")
        self.assertEqual(health["account"]["plan"], "Plus")
        self.assertEqual(health["account"]["provider"], "google")
        self.assertNotIn("access_token", json.dumps(health))
        inv = self.capture(c.cmd_inventory)
        self.assertEqual({m["name"]: m["enabled"] for m in inv["mcp"]}, {"github": True, "local": False})
        self.assertEqual(inv["plugins"][0]["name"], "figma")

    def test_codex_tool_details(self):
        call = self.m.Codex.tool_call({"type": "custom_tool_call", "name": "apply_patch", "call_id": "x",
                                       "input": "*** Begin Patch\n*** Update File: src/app/ProductGrid.tsx\n"})
        self.assertEqual(call["detail"], "ProductGrid.tsx")
        call = self.m.Codex.tool_call({"type": "function_call", "name": "exec_command", "call_id": "y",
                                       "arguments": json.dumps({"cmd": "cd /repo && make check"})})
        self.assertEqual(call["detail"], "make check")
        self.assertEqual(self.m.Codex.mode_of({"approval_policy": "never", "sandbox_policy": {"type": "danger-full-access"}}),
                         "bypassPermissions")

    # ------------------------------------------------------------ shared

    def test_watch_streams_a_sessions_line(self):
        self.claude_fixture()
        env = dict(os.environ, DISPLAY="")
        proc = subprocess.Popen([sys.executable, str(helper_path), "claude", "watch", "750"],
                                stdout=subprocess.PIPE, text=True, env=env)
        self.children.append(proc)
        line = json.loads(proc.stdout.readline())
        self.assertEqual(line["kind"], "sessions")
        self.assertTrue(line["ok"])
        self.assertEqual(len(line["sessions"]), 1)
        self.assertIn("focusedPid", line)

    def test_demo_mode_answers_from_the_file(self):
        demo_dir = self.cache / "agent-pulse" / "codex"
        demo_dir.mkdir(parents=True)
        (demo_dir / "demo.json").write_text(json.dumps({"usage": {"ok": True, "windows": [], "demo": True}}))
        res = subprocess.run([sys.executable, str(helper_path), "codex", "usage"], capture_output=True, text=True, timeout=10)
        self.assertTrue(json.loads(res.stdout)["demo"])

    def test_sounds_render_once(self):
        path = self.m.sound_file("pulse-marimba", "needs")
        self.assertTrue(path.endswith("marimba-needs.wav"))
        with wave.open(path) as wf:
            self.assertEqual(wf.getframerate(), 44100)
            self.assertGreater(wf.getnframes(), 1000)
        self.assertEqual(self.m.sound_file("none", "needs"), "")
        self.assertEqual(self.m.sound_file("bell", "needs"), "/usr/share/sounds/freedesktop/stereo/bell.oga")
        self.assertEqual(self.m.sound_file("../etc/passwd", "needs"), "")

    def test_prepare_sounds_renders_every_tone(self):
        doc = self.capture(self.m.cmd_prepare_sounds)
        self.assertEqual(len(doc["rendered"]), 9)
        self.assertEqual(self.capture(self.m.cmd_prepare_sounds)["rendered"], [])

    def test_unknown_commands_are_errors_not_crashes(self):
        res = subprocess.run([sys.executable, str(helper_path), "gemini", "sessions"], capture_output=True, text=True, timeout=10)
        self.assertEqual(res.returncode, 0)
        self.assertFalse(json.loads(res.stdout)["ok"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
