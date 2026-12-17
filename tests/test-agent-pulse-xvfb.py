#!/usr/bin/env python3
"""Run Agent Pulse in a private Quickshell on a nested X11 display.

Both agents answer from screenshot-mode demo data, so the test needs no
Claude Code, no Codex and no network. It checks the widget switch, the
panel, the agent tabs, keyboard tab switching, alert cards and the log.
"""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time

sys.dont_write_bytecode = True
repo = Path(__file__).resolve().parents[1]


def wait(predicate, message, timeout=15):
    end = time.monotonic() + timeout
    while time.monotonic() < end:
        value = predicate()
        if value:
            return value
        time.sleep(.05)
    raise AssertionError(message)


def run(*args, check=True):
    return subprocess.run(args, text=True, capture_output=True, check=check, timeout=15)


now = time.time()


def session(pid, project, status, model, **extra):
    row = {"key": str(pid), "pid": pid, "sessionId": f"{pid:08d}-0000-4000-8000-000000000000", "cwd": "/tmp/" + project,
           "project": project, "status": status, "since": now - 120, "chain": [pid], "title": project + " work",
           "prompt": "do the thing", "model": model, "modelName": model, "branch": "main", "context": 300000,
           "contextMax": 0, "tokens": 1200000, "cost": 2.5, "turns": 7, "agentCalls": 0, "models": [model],
           "sub": {"running": 0, "done": 0, "tokens": 0, "cost": 0, "active": []}, "spark": [0, 5, 9, 3] * 7 + [1, 2],
           "rate": 40, "doing": {"tool": "Bash", "detail": "npm run build"} if status == "busy" else None,
           "approval": None, "waitKind": "" if status == "busy" else "idle", "mode": "", "outdated": False}
    row.update(extra)
    return row


def demo(provider, sessions, pct):
    windows = [{"id": "session", "label": "Session", "group": "session", "pct": pct, "resetsAt": now + 3 * 3600,
                "windowSec": 18000}, {"id": "weekly", "label": "Weekly", "group": "weekly", "pct": 31,
                "resetsAt": now + 3 * 86400, "windowSec": 604800}]
    chart = [{"day": f"d{i}", "label": "Mon", "tokens": 1000 * i, "cost": float(i)} for i in range(7)]
    stats = {"ok": True, "now": now, "costs": provider == "claude", "today": {"tokens": 61000000, "cost": 25.6},
             "week": {"tokens": 236000000, "cost": 97.8}, "month": {"tokens": 1020000000, "cost": 412, "days": 30},
             "chart": chart, "projects": [{"cwd": "/tmp/atlas-api", "project": "atlas-api", "tokens": 5000, "cost": 4.2,
             "sessions": 2, "models": ["Opus 5.5"], "subTokens": 0}], "models": [{"model": "Opus 5.5", "tokens": 5000,
             "cost": 4.2, "messages": 9}], "recent": [{"sessionId": "abcdef12-0000-4000-8000-000000000000",
             "cwd": "/tmp/infra", "project": "infra", "title": "Terraform cleanup", "prompt": "remove buckets",
             "model": "Haiku 5.5", "branch": "chore", "last": now - 3600, "first": now - 7200, "tokens": 900, "cost": 0.4}],
             "folders": [{"cwd": "/tmp/infra", "project": "infra", "last": now - 3600}]}
    return {
        "sessions": {"ok": True, "now": now, "sessions": sessions, "focusedPid": 0},
        "jobs": {"ok": True, "now": now, "jobs": []},
        "usage": {"ok": True, "windows": windows, "breakdown": [], "extra": None, "plan": "Max", "updatedAt": now,
                  "stale": False, "error": "", "retryAt": 0, "source": "local", "now": now, "history": {}},
        "scan": stats,
        "status": {"ok": True, "indicator": "none", "description": "All Systems Operational", "incidents": [], "degraded": []},
        "inventory": {"ok": True, "plugins": [], "skills": [], "mcp": []},
        "version": {"ok": True, "local": "1.0.0", "latest": "1.0.0", "update": False, "install": "user"},
        "health": {"ok": True, "now": now, "signedIn": True, "tokenExpiresAt": now + 3600, "refreshExpiresAt": now + 9 * 86400,
                   "plan": "max", "mcpNeedsAuth": [],
                   "account": {"name": provider.title(), "email": provider + "@example.invalid", "organization": "", "role": "", "plan": ""}},
    }


with tempfile.TemporaryDirectory(dir=os.environ["TMPDIR"]) as directory:
    work = Path(directory)
    with tempfile.TemporaryDirectory(prefix="qs-pulse-", dir="/tmp") as runtime:
        os.environ.update(HOME=str(work / "home"), XDG_CONFIG_HOME=str(work / "config"),
            XDG_DATA_HOME=str(work / "data"), XDG_STATE_HOME=str(work / "state"),
            XDG_CACHE_HOME=str(work / "cache"), XDG_RUNTIME_DIR=runtime,
            QT_QUICK_BACKEND="software", QSG_RHI_BACKEND="software")
        config = work / "config/dwm-titus"
        config.mkdir(parents=True)
        for name in ("hotkeys.toml", "themes.toml", "window-rules.toml"):
            shutil.copy(repo / "config" / name, config / name)
        # Sounds off: no audio device here.
        (config / "agent-pulse.json").write_text(json.dumps({"sounds": False}))
        helpers = work / "data/dwm-titus/scripts"
        helpers.mkdir(parents=True)
        for helper in ("dwm-panel-settings", "dwm-window-overview", "dwm-layout-settings", "dwm-quickshell-agent-pulse"):
            (helpers / helper).symlink_to(repo / "scripts" / helper)
        os.environ["PATH"] = str(helpers) + os.pathsep + os.environ["PATH"]
        for provider, sessions, pct in (
                ("claude", [session(4001, "atlas-api", "waiting", "Fable 5.2", waitKind="approval",
                                    approval={"id": "a@1", "tool": "Bash", "detail": "pnpm prisma migrate deploy"}),
                            session(4002, "portfolio-site", "busy", "Sonnet 5.5")], 42),
                ("codex", [session(5001, "acme-storefront", "busy", "GPT-5.2 Codex", key="5001:x", contextMax=475000)], 49)):
            cache = work / "cache/agent-pulse" / provider
            cache.mkdir(parents=True)
            (cache / "demo.json").write_text(json.dumps(demo(provider, sessions, pct)))
        qml = work / "config/quickshell"
        shutil.copytree(repo / "config/quickshell", qml)
        shell_source = (qml / "shell.qml").read_text()
        integration = """
    IpcHandler {
        target: "pulseTest"
        function state(): string {
            const p = agentPulseModel.current;
            return JSON.stringify({ enabled: agentPulseModel.widgetEnabled, active: agentPulseModel.active,
                visible: agentPulseModel.visible, provider: p.provider, tab: agentPulseModel.tab,
                providers: agentPulseModel.providers.map(function(x) { return x.provider; }),
                claudeSessions: agentPulseModel.claude.sessions.length, codexSessions: agentPulseModel.codex.sessions.length,
                claudeWaiting: agentPulseModel.claude.waiting, claudeApprovals: agentPulseModel.claude.approvals,
                codexUsage: agentPulseModel.codex.mainWin ? agentPulseModel.codex.mainWin.pct : -1,
                claudeAccount: agentPulseModel.claude.accountLine, codexAccount: agentPulseModel.codex.accountLine,
                claudeStats: agentPulseModel.claude.stats !== null, codexCosts: agentPulseModel.codex.showCost,
                cards: agentPulseModel.cards.length, alerts: agentPulseModel.alertLog.length,
                unread: agentPulseModel.unreadAlerts, launcher: agentPulseModel.launcherOpen,
                widgets: panelSettingsModel.values, settingsProvider: panelSettingsModel.providerState });
        }
        function widget(id: string, enabled: bool): void { panelSettingsModel.setWidget(id, enabled); }
        function click(provider: string): void { root.requestPanelPopup(root.defaultPanelWindow, "agentpulse:" + provider); }
    }
"""
        (qml / "shell.qml").write_text(shell_source.rsplit("}", 1)[0] + integration + "}\n")
        processes = []
        try:
            log = open(work / "dwm.log", "w")
            wm = subprocess.Popen([str(repo / "dwm")], stdout=log, stderr=log)
            processes.append(wm)
            time.sleep(.3)
            with open(work / "qml.log", "w") as qlog:
                shell = subprocess.Popen(["quickshell", "--no-duplicate", "--path", str(qml / "shell.qml")], stdout=qlog, stderr=qlog)
            processes.append(shell)

            def ipc(target, method, *args):
                return run("quickshell", "ipc", "--path", str(qml / "shell.qml"), "call", target, method, *args, check=False)

            def state():
                result = ipc("pulseTest", "state")
                return json.loads(result.stdout) if result.returncode == 0 and result.stdout.strip() else {}

            wait(lambda: state().get("settingsProvider") in ("defaults", "available"), "Panel settings failed to load")
            first = state()
            assert first["widgets"]["agent-pulse"] is False, first
            assert not first["active"], "Agent Pulse ran its helpers while switched off"
            assert first["claudeSessions"] == 0 and first["codexSessions"] == 0

            ipc("pulseTest", "widget", "agent-pulse", "true")
            wait(lambda: state().get("enabled"), "The Agent Pulse switch did not turn on")
            wait(lambda: state()["claudeSessions"] == 2 and state()["codexSessions"] == 1, "Sessions did not stream in")
            s = state()
            assert s["providers"] == ["claude", "codex"], s
            assert s["claudeWaiting"] == 1 and s["claudeApprovals"] == 1, s
            wait(lambda: state()["codexUsage"] == 49, "Codex usage did not load")
            assert s["codexCosts"] is False, "Codex must not show cost estimates"
            wait(lambda: state()["claudeAccount"] == "Claude  \u00b7  claude@example.invalid"
                 and state()["codexAccount"] == "Codex  \u00b7  codex@example.invalid", "Accounts did not load")
            assert ipc("agentpulse", "waitingCount").stdout.strip() == "1"
            status = ipc("agentpulse", "status").stdout
            assert "claude\twaiting\tatlas-api" in status and "codex\tbusy\tacme-storefront" in status, status

            # The bar pill opens the panel on its own agent.
            ipc("pulseTest", "click", "codex")
            wait(lambda: state()["visible"] and state()["provider"] == "codex", "The Codex pill did not open its tab")
            ipc("pulseTest", "click", "codex")
            wait(lambda: not state()["visible"], "A second click did not close the panel")
            ipc("agentpulse", "openTab", "claude:usage")
            wait(lambda: state()["visible"] and state()["provider"] == "claude" and state()["tab"] == 1, "openTab failed")
            wait(lambda: state()["claudeStats"], "Stats did not load when the panel opened")

            evidence = os.environ.get("DWM_FEATURE_EVIDENCE_DIR")
            if evidence:
                from PIL import ImageGrab
                Path(evidence).mkdir(parents=True, exist_ok=True)
                ImageGrab.grab(xdisplay=os.environ["DISPLAY"]).save(Path(evidence) / "agent-pulse-usage.png")

            # Keyboard: tab numbers and the agent switch reach the popup.
            run("xdotool", "key", "3")
            wait(lambda: state()["tab"] == 2, "Key 3 did not open Stats")
            run("xdotool", "key", "bracketright")
            wait(lambda: state()["provider"] == "codex", "] did not switch to Codex")
            run("xdotool", "key", "n")
            wait(lambda: state()["launcher"], "n did not open the launcher")
            run("xdotool", "key", "Escape")
            wait(lambda: not state()["launcher"], "Escape did not close the launcher")
            if evidence:
                ImageGrab.grab(xdisplay=os.environ["DISPLAY"]).save(Path(evidence) / "agent-pulse-codex.png")
            run("xdotool", "key", "Escape")
            wait(lambda: not state()["visible"], "Escape did not close the panel")

            # Alerts: a card on screen and an entry in the persisted log.
            ipc("agentpulse", "testAlert", "approval")
            wait(lambda: state()["cards"] == 1 and state()["alerts"] == 1, "testAlert did not raise a card")
            if evidence:
                ImageGrab.grab(xdisplay=os.environ["DISPLAY"]).save(Path(evidence) / "agent-pulse-card.png")
            alerts_file = work / "state/agent-pulse/alerts.json"
            wait(lambda: alerts_file.exists() and len(json.loads(alerts_file.read_text() or "[]")) == 1, "The alert log was not saved")
            ipc("agentpulse", "dismissCards")
            wait(lambda: state()["cards"] == 0, "dismissCards failed")
            ipc("agentpulse", "alerts")
            wait(lambda: state()["visible"] and state()["unread"] == 0, "Opening the log did not mark alerts read")
            ipc("agentpulse", "close")

            # Settings go to the JSON file.
            assert ipc("agentpulse", "setting", "barWindow", "weekly").stdout.strip() == "true"
            settings = work / "config/dwm-titus/agent-pulse.json"
            wait(lambda: json.loads(settings.read_text()).get("barWindow") == "weekly", "setting was not written")
            assert ipc("agentpulse", "setting", "nonsense", "1").stdout.strip() == "false"

            # Turning the widget off stops the helpers and hides the panel.
            ipc("pulseTest", "widget", "agent-pulse", "false")
            wait(lambda: not state()["active"] and state()["claudeSessions"] == 0, "Switching off did not stop Agent Pulse")
            assert shell.poll() is None, "Quickshell exited"
            text = (work / "qml.log").read_text()
            bad = [line for line in text.splitlines() if "agentpulse" in line.lower()
                   and any(word in line for word in ("ReferenceError", "TypeError", "Unable to assign", "is not defined",
                                                       "Cannot read property", "Binding loop"))]
            assert not bad, "\n".join(bad)
        finally:
            for process in reversed(processes):
                process.terminate()
                try:
                    process.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    process.kill()
            if os.environ.get("DWM_KEEP_QML_LOG"):
                shutil.copy(work / "qml.log", os.environ["DWM_KEEP_QML_LOG"])

print("Agent Pulse X11 runtime: PASS")
