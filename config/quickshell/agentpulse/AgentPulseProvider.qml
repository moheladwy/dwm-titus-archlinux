import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import "PulseModel.js" as Model

// One coding agent (Claude Code or Codex): its live sessions, plan limits,
// stats, history, health and setup, read through dwm-quickshell-agent-pulse.
// The helper processes run only while Agent Pulse is active.
Scope {
    id: root

    required property var pulse
    required property string provider      // "claude" or "codex"

    readonly property string label: provider === "codex" ? "Codex" : "Claude"
    readonly property string cli: provider === "codex" ? "codex" : "claude"
    readonly property bool enabled: pulse.flag(provider + "Tab", true)
    readonly property bool active: pulse.active && enabled
    readonly property bool hasCosts: provider === "claude"
    readonly property bool showCost: hasCosts && pulse.showCost
    readonly property string usageUrl: provider === "codex"
        ? "https://chatgpt.com/codex/settings/usage" : "https://claude.ai/settings/usage"
    readonly property string statusUrl: status.url || (provider === "codex"
        ? "https://status.openai.com" : "https://status.claude.com")
    // Limits come from the account. Codex's fall back to its last local
    // record when the account cannot be asked (then they can be stale).
    readonly property bool localUsage: usage.source === "local"

    // ---------------------------------------------------------------- data

    property var sessions: []
    property var usage: ({ windows: [], breakdown: [], extra: null, plan: "", updatedAt: 0, stale: false, error: "" })
    property var stats: null
    property var status: ({ indicator: "none", description: "", incidents: [], degraded: [] })
    property var inventory: null
    property var jobs: []
    property var jobState: null
    property var version: ({ local: "", latest: "", update: false, install: "user" })
    property var health: ({ signedIn: true, tokenExpiresAt: 0, refreshExpiresAt: 0, mcpNeedsAuth: [], account: {} })
    // Who the CLI is signed in as: name, email, organization, role, plan.
    readonly property var account: health.account || ({})
    readonly property string accountEmail: account.email || ""
    // An organization named after the person or the email ("x@y.com's
    // Organization") says nothing new, so it is left out.
    readonly property string accountOrganization: {
        const org = String(account.organization || "");
        const email = String(account.email || "");
        const name = String(account.name || "");
        if (org === "" || org === name || (email !== "" && org.indexOf(email) >= 0) || (name !== "" && org.indexOf(name) === 0))
            return "";
        return org;
    }
    readonly property string accountLine: [account.name || "", account.email || "", accountOrganization]
        .filter(function(x) { return x !== ""; }).join("  \u00b7  ")
    property real loginWarnedAt: 0
    property var sessionTrack: ({})
    property var limitState: ({})
    property bool usagePrimed: false
    property int focusedPid: 0
    property bool streamAlive: false
    // Set for a few seconds after the stream ends, so a failing helper is
    // retried slowly. The running binding below is never assigned from JS.
    property bool watchBackoff: false

    readonly property int approvals: sessions.filter(function(s) { return s.status === "waiting" && !!s.approval }).length
    readonly property int waiting: Model.waitingCount(sessions)
    readonly property int busy: Model.busyCount(sessions)
    readonly property real loginDaysLeft: health.refreshExpiresAt ? (health.refreshExpiresAt - pulse.now) / 86400 : 99
    readonly property bool healthIssue: version.update || (health.mcpNeedsAuth || []).length > 0 || loginDaysLeft < 3
    readonly property var folders: Model.orderFolders(stats ? stats.folders : [], pulse.pins)
    readonly property var bw: Model.barWindow(usage.windows, pulse.barWhich)
    readonly property var mainWin: bw.main
    readonly property var sessionWin: Model.barWindow(usage.windows, "session").main
    readonly property var weeklyWin: {
        const w = usage.windows || [];
        for (let i = 0; i < w.length; i++) if (w[i].id === "weekly") return w[i];
        return null;
    }
    readonly property bool otherCritical: bw.worst !== null && bw.worst.pct >= 90
    readonly property bool incident: status.indicator !== "none" && status.indicator !== "unknown" && status.indicator !== ""
    readonly property var liveIds: {
        const m = {};
        for (let i = 0; i < sessions.length; i++) m[sessions[i].sessionId] = true;
        return m;
    }
    readonly property var historyRows: stats ? Model.filterRecent(stats.recent, pulse.query, liveIds).slice(0, 80) : []

    // ---------------------------------------------------------------- look

    // "claude" scheme: each agent's own palette (Claude coral, Codex green);
    // "theme": the dwm-titus theme's colours.
    readonly property var themePal: ({
        green: Theme.success, yellow: Theme.warning, red: Theme.danger,
        orange: Model.mix(String(Theme.warning), String(Theme.danger), 0.5),
        cyan: Theme.accentSecondary, blue: Theme.accent, magenta: Model.mix(String(Theme.accent), String(Theme.danger), 0.5),
        accent: Theme.accent, urgent: Theme.danger, onAccent: Theme.accentText, clay: Theme.textMuted,
        mode: Theme.dark ? "dark" : "light"
    })
    readonly property var pal: pulse.ownColours ? Model.providerPalette(provider, Theme.dark ? "dark" : "light") : themePal
    readonly property color fg: Theme.textStrong
    readonly property color dim: Theme.dark ? Qt.darker(fg, 1.55) : Qt.lighter(fg, 2.4)
    readonly property color faint: Qt.alpha(fg, 0.38)
    readonly property color accent: pal.accent
    readonly property color urgentColor: pal.urgent
    readonly property color panelBg: Theme.popupBackground
    readonly property color onAccent: pal.onAccent
    readonly property color subtle: Qt.alpha(fg, 0.06)
    readonly property color line: Qt.alpha(fg, 0.10)
    readonly property string fontFamily: Theme.fontFamily
    readonly property int radius: Math.max(2, Theme.scaledSize(4))
    readonly property int fCaption: Theme.scaledFontSize(11, 9)
    readonly property int fBodySmall: Theme.scaledFontSize(12, 10)
    readonly property int fBody: Theme.scaledFontSize(13, 10)
    readonly property int fTitle: Theme.scaledFontSize(16, 12)
    readonly property int fDisplay: Theme.scaledFontSize(28, 20)
    function sp(n) { return Theme.scaledSize(n); }
    function gauge(p) { return Model.gaugeColor(p, pal); }
    function projectColor(name) { return Model.projectColor(name, pal); }
    function modelColor(name) { return Model.modelColor(name, pal); }
    function markColor() {
        if (!pulse.colorBar) return Theme.textStrong;
        if (pulse.ownColours) {
            const p = mainWin ? mainWin.pct : 0;
            return p >= 90 ? pal.red : p >= 75 ? Model.mix(String(pal.accent), String(pal.yellow), 0.55) : pal.accent;
        }
        return mainWin ? gauge(mainWin.pct) : Theme.textStrong;
    }
    function toneColor(tone) {
        return tone === "sage" ? pal.green : tone === "red" ? urgentColor : tone === "amber" ? pal.yellow
             : tone === "coral" ? accent : dim;
    }

    // ---------------------------------------------------------------- helper

    function helper(args) {
        return Commands.helperCommand("dwm-quickshell-agent-pulse", provider, args, true);
    }
    function parse(text) {
        try { return JSON.parse(text); } catch (e) { return null; }
    }

    // Sessions and jobs: one long-running helper that prints a line only
    // when something changed, instead of a process launch per poll.
    Process {
        id: watchProc
        command: root.helper(["watch", String(root.pulse.pollMs)])
        running: root.active && !root.watchBackoff
        stdout: SplitParser {
            onRead: data => {
                const d = root.parse(data);
                if (!d || !d.ok) return;
                root.streamAlive = true;
                if (d.kind === "jobs") root.takeJobs(d);
                else root.takeSessions(d);
            }
        }
        onExited: {
            root.streamAlive = false;
            if (root.active) {
                root.watchBackoff = true;
                restartTimer.restart();
            }
        }
    }
    Timer { id: restartTimer; interval: 5000; onTriggered: root.watchBackoff = false }

    Process {
        id: usageProc
        property bool force: false
        command: root.helper(force ? ["usage", "--force"] : ["usage"])
        stdout: StdioCollector { onStreamFinished: root.takeUsage(text) }
    }
    Process {
        id: scanProc
        command: root.helper(["scan"])
        stdout: StdioCollector { onStreamFinished: { const d = root.parse(text); if (d && d.ok) root.stats = d; } }
    }
    Process {
        id: statusProc
        command: root.helper(["status"])
        stdout: StdioCollector { onStreamFinished: { const d = root.parse(text); if (d) root.status = d; } }
    }
    Process {
        id: inventoryProc
        command: root.helper(["inventory"])
        stdout: StdioCollector { onStreamFinished: { const d = root.parse(text); if (d && d.ok) root.inventory = d; } }
    }
    Process {
        id: versionProc
        command: root.helper(["version"])
        stdout: StdioCollector { onStreamFinished: { const d = root.parse(text); if (d && d.local) root.version = d; } }
    }
    Process {
        id: healthProc
        command: root.helper(["health"])
        stdout: StdioCollector { onStreamFinished: root.takeHealth(text) }
    }

    readonly property bool usageBusy: usageProc.running
    readonly property bool scanBusy: scanProc.running

    function runUsage(force) {
        if (!active || usageProc.running) return;
        usageProc.force = !!force;
        usageProc.running = true;
    }
    function runScan() { if (active && !scanProc.running) scanProc.running = true; }
    function runInventory() { if (active && !inventoryProc.running) inventoryProc.running = true; }
    function refreshAll() {
        runUsage(true);
        runScan();
        if (pulse.statusCheck && !statusProc.running) statusProc.running = true;
        if (pulse.visible && pulse.tab === 4) runInventory();
        if (!healthProc.running) healthProc.running = true;
        if (watchBackoff) { restartTimer.stop(); watchBackoff = false; }
    }

    // Claude's endpoint allows a few requests an hour (usageIntervalSec,
    // 300 at least); Codex's /status endpoint is asked every 2 minutes.
    Timer {
        interval: root.provider === "codex" ? 120000 : root.pulse.usageSec * 1000
        running: root.active; repeat: true; triggeredOnStart: true
        onTriggered: root.runUsage(false)
    }
    Timer { interval: 300000; running: root.active; repeat: true; triggeredOnStart: true; onTriggered: root.runScan() }
    Timer {
        interval: 300000; running: root.active && root.pulse.statusCheck; repeat: true; triggeredOnStart: true
        onTriggered: if (!statusProc.running) statusProc.running = true
    }
    Timer {
        interval: 6 * 3600 * 1000; running: root.active; repeat: true; triggeredOnStart: true
        onTriggered: if (!versionProc.running) versionProc.running = true
    }
    Timer {
        interval: 600000; running: root.active; repeat: true; triggeredOnStart: true
        onTriggered: if (!healthProc.running) healthProc.running = true
    }

    // ---------------------------------------------------------------- intake

    function takeSessions(d) {
        const list = Model.sortSessions(d.sessions || []);
        sessions = list;
        focusedPid = Number(d.focusedPid) || 0;
        const r = Model.sessionAlerts(sessionTrack, list, d.now || Date.now() / 1000,
            { delay: pulse.waitingDelay, longBusy: pulse.longBusy, focusedPid: focusedPid, contextPct: pulse.contextWarnPct });
        sessionTrack = r.track;
        for (let i = 0; i < r.alerts.length; i++) {
            const a = r.alerts[i];
            const s = a.session;
            if (a.kind === "context") {
                if (!pulse.alertContext) continue;
                pulse.playSound("warning");
                pulse.raiseAlert(root, { kind: "context", pct: a.pct, session: s });
                continue;
            }
            if (pulse.pulseOn && !pulse.visible) pulse.pulseRequested(provider);
            pulse.playSound(a.kind === "finished" ? "finished" : "needs");
            if (!pulse.alertWaiting) continue;
            pulse.raiseAlert(root, { kind: a.kind, session: s, ranFor: a.ranFor, quiet: a.quiet });
        }
        // A sticky card goes once its session is no longer waiting on you.
        const waitingKeys = {};
        for (let w = 0; w < list.length; w++)
            if (list[w].status === "waiting" && list[w].approval) waitingKeys[Model.sessionKey(list[w])] = true;
        pulse.dropStickyCards(provider, waitingKeys);
    }

    function takeJobs(d) {
        jobs = d.jobs || [];
        const r = Model.jobAlerts(jobState, jobs);
        jobState = r.state;
        if (!pulse.alertJobs) return;
        for (let i = 0; i < r.alerts.length; i++) {
            const a = r.alerts[i];
            const good = /^(done|completed|finished)$/.test(a.kind);
            pulse.playSound(good ? "finished" : "warning");
            pulse.raiseAlert(root, { kind: good ? "jobdone" : "jobblocked", job: a.job });
        }
    }

    function takeHealth(text) {
        const d = parse(text);
        if (!d || !d.ok) return;
        const before = {};
        (health.mcpNeedsAuth || []).forEach(function(m) { before[m.key] = true; });
        const primed = health.tokenExpiresAt > 0 || health.lastRefresh > 0;
        health = d;
        // New MCP sign-in problems (not ones that were there when we started).
        if (primed) (d.mcpNeedsAuth || []).forEach(function(m) {
            if (!before[m.key]) {
                pulse.playSound("warning");
                pulse.raiseAlert(root, { kind: "mcp", project: m.name, body: m.name + ": open " + root.cli + " and run /mcp to sign in again." });
            }
        });
        // The real sign-in (refresh token) ends soon: once a day.
        const days = d.refreshExpiresAt ? (d.refreshExpiresAt - Date.now() / 1000) / 86400 : 99;
        if (days < 3 && Date.now() / 1000 - loginWarnedAt > 86400) {
            loginWarnedAt = Date.now() / 1000;
            pulse.raiseAlert(root, { kind: "login", expired: days <= 0,
                body: (days <= 0 ? "Your sign-in has expired." : "Your sign-in ends in " + Model.duration(days * 86400) + ".")
                    + " Run " + root.cli + " and sign in so usage and sessions keep working." });
        }
    }

    function takeUsage(text) {
        const d = parse(text);
        if (!d) return;
        if ((d.windows || []).length === 0 && (usage.windows || []).length > 0) {
            usage = Object.assign({}, usage, { stale: true, error: d.error || "no data" });
            return;
        }
        usage = d;
        const r = Model.limitAlerts(usagePrimed ? limitState : null, d.windows || []);
        limitState = r.state;
        usagePrimed = true;
        if (!pulse.alertLimits) return;
        for (let i = 0; i < r.alerts.length; i++) {
            const a = r.alerts[i];
            const w = a.window;
            if (a.kind === "reset") {
                pulse.raiseAlert(root, { kind: "reset", window: w, body: w.label + " is back to " + pulse.limitText(w.pct) + "." });
            } else {
                if (a.threshold >= 90) pulse.playSound("warning");
                pulse.raiseAlert(root, { kind: "limit", window: w, threshold: a.threshold, remaining: pulse.showRemaining,
                    body: "Resets in " + Model.duration(w.resetsAt - Date.now() / 1000) + "." });
            }
        }
    }

    // ---------------------------------------------------------------- commands

    function launchArgs(prompt) {
        const args = [cli];
        const q = String(prompt || "").trim().replace(/^-+\s*/, "");
        if (q !== "") args.push(q);
        return args;
    }
    function resumeArgs(sessionId) {
        return provider === "codex" ? ["codex", "resume", sessionId] : ["claude", "--resume", sessionId];
    }
    function updateArgs() {
        return provider === "codex" ? ["npm", "install", "-g", "@openai/codex@latest"] : ["claude", "update"];
    }

    function status_line() {
        const lines = [];
        if (mainWin) lines.push(label + " " + mainWin.label + " " + pulse.limitText(mainWin.pct));
        for (let i = 0; i < sessions.length; i++) {
            const s = sessions[i];
            lines.push(provider + "\t" + s.status + "\t" + s.project + "\t" + (s.modelName || "") + "\t"
                + Model.tokens(s.tokens) + "\t" + (showCost ? Model.cost(s.cost) : "-") + "\t" + (s.title || ""));
        }
        return lines.join("\n");
    }

    onActiveChanged: if (!active) { sessions = []; sessionTrack = ({}); streamAlive = false; }
}
