import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import "PulseModel.js" as Model

// Agent Pulse: Claude Code and Codex at a glance in the panel.
//
// Bar:   each agent's mark coloured on a usage gauge, its session (or
//        weekly) percentage and a count of sessions waiting for you.
// Panel: one tab per agent; under each, a summary strip and five tabs:
//        Live, Usage, Stats, History and Setup.
// Cards: alerts when a session finishes or needs you, with a tone.
//
// Data comes from dwm-quickshell-agent-pulse, which reads the agents'
// local files. Settings live in ~/.config/dwm-titus/agent-pulse.json.
//
// Based on Claude Pulse by iammhador (MIT); see NOTICE.
Scope {
    id: root

    // The panel widget switch (Bar Widgets > Agent Pulse).
    property bool widgetEnabled: false
    // Helpers run while the widget is on, or while the panel is open from IPC.
    readonly property bool active: widgetEnabled || visible

    signal pulseRequested(string provider)
    signal updateCenterRequested()

    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string configDir: (Quickshell.env("XDG_CONFIG_HOME") || (home + "/.config")) + "/dwm-titus"
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (home + "/.local/state")) + "/agent-pulse"
    property real now: Date.now() / 1000

    // ---------------------------------------------------------------- settings

    readonly property var defaults: ({
        colorScheme: "agent", barStyle: "single", barWindow: "session", showRemaining: true, showPercent: true, showWaitingCount: true,
        pulse: true, colorBar: true, contextual: false, pollMs: 1500, usageIntervalSec: 300,
        alertWaiting: true, waitingDelaySec: 10, finishedAfterSec: 120, alertLimits: true,
        statusCheck: true, costEstimates: true, sounds: true, soundFinished: "pulse",
        soundNeedsYou: "pulse", soundWarning: "pulse", soundVolume: 70, alertContext: true,
        contextWarnPct: 80, alertJobs: true, editor: "auto", claudeTab: true, codexTab: true
    })
    property var settings: ({})
    property bool settingsReady: false
    property string settingsSaved: ""

    function setting(name, fallback) {
        const v = settings[name];
        return v === undefined || v === null ? (fallback !== undefined ? fallback : defaults[name]) : v;
    }
    function flag(name, fallback) { return Model.truthy(setting(name, fallback), fallback); }
    function bounded(name, fallback, lo, hi) {
        const n = Math.floor(Number(setting(name, fallback)));
        return isFinite(n) ? Math.max(lo, Math.min(hi, n)) : fallback;
    }
    function setSetting(key, value) {
        if (!Object.prototype.hasOwnProperty.call(defaults, key)) return false;
        const next = Object.assign({}, settings);
        const d = defaults[key];
        if (typeof d === "boolean") next[key] = Model.truthy(value, d);
        else if (typeof d === "number") {
            const n = Number(value);
            if (!isFinite(n)) return false;
            next[key] = n;
        } else next[key] = String(value);
        settings = next;
        saveSettings();
        return true;
    }
    function saveSettings() {
        if (!settingsReady) return;
        const text = JSON.stringify(settings, null, 2) + "\n";
        if (text === settingsSaved) return;
        settingsSaved = text;
        settingsFile.setText(text);
    }

    readonly property string barWhich: String(setting("barWindow")).toLowerCase() === "weekly" ? "weekly" : "session"
    readonly property bool showPercent: flag("showPercent", true)
    // Limits show what is left (default) or, with showRemaining false, what is used.
    readonly property bool showRemaining: flag("showRemaining", true)
    function shownPct(pct) { return Model.shownPct(pct, showRemaining); }
    function pctText(pct) { return Math.round(shownPct(pct)) + "%"; }
    function limitText(pct) { return Model.limitText(pct, showRemaining); }
    readonly property bool showWaiting: flag("showWaitingCount", true)
    readonly property bool pulseOn: flag("pulse", true)
    readonly property bool colorBar: flag("colorBar", true)
    readonly property bool contextual: flag("contextual", false)
    readonly property int pollMs: bounded("pollMs", 1500, 750, 10000)
    readonly property int usageSec: bounded("usageIntervalSec", 300, 300, 3600)
    readonly property bool alertWaiting: flag("alertWaiting", true)
    readonly property int waitingDelay: bounded("waitingDelaySec", 10, 0, 600)
    readonly property int longBusy: bounded("finishedAfterSec", 120, 10, 3600)
    readonly property bool alertLimits: flag("alertLimits", true)
    readonly property bool statusCheck: flag("statusCheck", true)
    readonly property bool showCost: flag("costEstimates", true)
    // "agent" (default): each agent's own palette. "theme": the desktop theme.
    readonly property bool ownColours: String(setting("colorScheme")).toLowerCase() !== "theme"
    readonly property bool soundsOn: flag("sounds", true)
    readonly property string soundFinished: String(setting("soundFinished"))
    readonly property string soundNeedsYou: String(setting("soundNeedsYou"))
    readonly property string soundWarning: String(setting("soundWarning"))
    readonly property int soundVolume: bounded("soundVolume", 70, 0, 100)
    readonly property bool alertContext: flag("alertContext", true)
    readonly property int contextWarnPct: bounded("contextWarnPct", 80, 50, 99)
    readonly property bool alertJobs: flag("alertJobs", true)
    readonly property string editor: String(setting("editor")).toLowerCase()

    // ---------------------------------------------------------------- agents

    AgentPulseProvider { id: claudeProvider; pulse: root; provider: "claude" }
    AgentPulseProvider { id: codexProvider; pulse: root; provider: "codex" }

    readonly property var claude: claudeProvider
    readonly property var codex: codexProvider
    readonly property var providers: [claudeProvider, codexProvider].filter(function(p) { return p.enabled; })
    function providerById(id) { return id === "codex" ? codexProvider : claudeProvider; }
    readonly property var current: {
        const p = providerById(currentId);
        return p.enabled || providers.length === 0 ? p : providers[0];
    }
    readonly property int waitingTotal: claudeProvider.waiting + codexProvider.waiting
    readonly property int sessionTotal: claudeProvider.sessions.length + codexProvider.sessions.length

    // ---------------------------------------------------------------- panel state

    property bool visible: false
    property string currentId: "claude"
    property int tab: 0                       // 0 live, 1 usage, 2 stats, 3 history, 4 setup
    readonly property var tabNames: ["live", "usage", "stats", "history", "setup"]
    property int selected: -1
    property string query: ""
    property bool launcherOpen: false
    property string launchCwd: ""
    property bool alertsView: false
    property string soundPicker: ""
    property string copiedId: ""

    function open(provider) {
        if ((provider === "claude" || provider === "codex") && provider !== currentId) selectProvider(provider);
        visible = true;
    }
    function close() { visible = false; launcherOpen = false; }
    function toggle(provider) {
        if (visible && (!provider || provider === current.provider)) close();
        else open(provider);
    }
    // "usage", "codex", "codex:usage" or "claude/history".
    function openTab(name) {
        const parts = String(name || "").toLowerCase().split(/[:\/ ]/);
        for (let i = 0; i < parts.length; i++) {
            if (parts[i] === "claude" || parts[i] === "codex") currentId = parts[i];
            const t = tabNames.indexOf(parts[i]);
            if (t >= 0) tab = t;
        }
        alertsView = false;
        open("");
    }
    function selectProvider(id) {
        if (id === currentId) return;
        currentId = id;
        selected = -1;
        launcherOpen = false;
        if (visible) refreshOnOpen();
    }
    function refreshOnOpen() {
        now = Date.now() / 1000;
        selected = -1;
        const p = current;
        if (!p.stats || now - (p.stats.now || 0) > 60) p.runScan();
        p.runUsage(false);
        if (tab === 4 && !p.inventory) p.runInventory();
    }
    onVisibleChanged: if (visible) refreshOnOpen()
    onTabChanged: {
        selected = -1;
        if (tab === 4 && !current.inventory) current.runInventory();
    }
    onQueryChanged: selected = -1

    function refreshAll() { claudeProvider.refreshAll(); codexProvider.refreshAll(); }

    Timer { interval: root.visible ? 1000 : 30000; running: root.active; repeat: true; onTriggered: root.now = Date.now() / 1000 }

    // ---------------------------------------------------------------- files

    // ~/.config/dwm-titus/agent-pulse.json: settings (missing keys keep defaults).
    // ~/.local/state/agent-pulse/{pins,alerts}.json: pins and the alert log.
    property bool stateReady: false
    // Nothing here runs, and no file is created or watched, until Agent
    // Pulse is switched on (or its panel is opened from IPC).
    Process {
        running: root.active && !root.stateReady
        command: ["sh", "-c", "umask 077; mkdir -p -- \"$1\" \"$2\" && { [ -e \"$1/pins.json\" ] || printf '[]' > \"$1/pins.json\"; [ -e \"$1/alerts.json\" ] || printf '[]' > \"$1/alerts.json\"; [ -e \"$2/agent-pulse.json\" ] || printf '{}\\n' > \"$2/agent-pulse.json\"; }",
            "agent-pulse-state", root.stateDir, root.configDir]
        onExited: function(code) { root.stateReady = code === 0; }
    }

    FileView {
        id: settingsFile
        path: root.stateReady ? root.configDir + "/agent-pulse.json" : ""
        atomicWrites: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const raw = String(text() || "{}");
            root.settingsReady = true;
            if (raw === root.settingsSaved) return;
            try {
                const d = JSON.parse(raw);
                root.settings = d && typeof d === "object" && !Array.isArray(d) ? d : ({});
            } catch (e) { root.settings = ({}); }
            root.settingsSaved = raw;
        }
        onLoadFailed: root.settingsReady = true
    }

    property var pins: []
    property string pinsSaved: ""
    function isPinned(cwd) { return pins.indexOf(cwd) >= 0; }
    function togglePin(cwd) {
        if (String(cwd || "").charAt(0) !== "/") return;
        const next = pins.slice();
        const at = next.indexOf(cwd);
        if (at >= 0) next.splice(at, 1); else next.push(cwd);
        pins = next;
        if (!stateReady) return;
        const text = JSON.stringify(pins);
        if (text === pinsSaved) return;
        pinsSaved = text;
        pinsFile.setText(text);
    }
    FileView {
        id: pinsFile
        path: root.stateReady ? root.stateDir + "/pins.json" : ""
        atomicWrites: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const raw = String(text() || "[]");
            if (raw === root.pinsSaved) return;
            try {
                const list = JSON.parse(raw);
                root.pins = Array.isArray(list) ? list.filter(function(x) { return typeof x === "string" && x.charAt(0) === "/"; }).slice(0, 30) : [];
            } catch (e) { root.pins = []; }
            root.pinsSaved = raw;
        }
    }

    // ---------------------------------------------------------------- alerts
    //
    // Every alert becomes an entry in Agent Pulse's own log and, unless you
    // are looking at that terminal, a card under the panel (top right).
    property var cards: []
    property var alertLog: []
    property int alertSeq: 0
    property bool alertsReady: false
    property string alertsSaved: ""
    readonly property int unreadAlerts: alertLog.filter(function(e) { return !e.read; }).length

    function raiseAlert(p, a) {
        const spec = Model.cardSpec(a);
        const s = a.session || null;
        const j = a.job || null;
        const call = s && s.approval ? s.approval : null;
        let body = a.body;
        if (!body && s) {
            body = call && call.detail ? (call.tool ? call.tool.replace(/^mcp__/, "") + ": " : "") + call.detail
                : (s.title || s.prompt || "");
            if (a.kind === "context") body = "Time to /compact or start fresh. " + body;
        }
        if (!body && j) body = j.name + (j.needs || j.detail ? ": " + (j.needs || j.detail) : "");
        alertSeq += 1;
        const entry = {
            id: Date.now() + "-" + alertSeq, provider: p.provider, kind: String(a.kind || "info"),
            headline: spec.headline, title: a.title || "", body: String(body || ""),
            project: s ? s.project : j ? j.project : (a.project || ""), cwd: s ? s.cwd : j ? j.cwd : "",
            sessionId: s ? s.sessionId : j ? j.sessionId : "", pid: s ? s.pid : 0, key: s ? Model.sessionKey(s) : "",
            ts: Date.now() / 1000, read: false, tone: spec.tone, button: spec.button, sticky: spec.sticky, glyph: spec.glyph,
            model: s ? (s.modelName || "") : "", tokens: s ? (s.tokens || 0) + ((s.sub || {}).tokens || 0) : (j ? j.tokens || 0 : 0),
            cost: s && p.showCost ? (s.cost || 0) + ((s.sub || {}).cost || 0) : 0,
            job: j ? { sessionId: j.sessionId, cwd: j.cwd } : null
        };
        alertLog = Model.trimLog([entry].concat(alertLog), 50);
        saveAlerts();
        if (a.quiet) return;
        // One card per session: a newer event replaces the older card.
        const rest = cards.filter(function(c) { return !(entry.key && c.provider === entry.provider && c.key === entry.key); });
        cards = [entry].concat(rest).slice(0, 4);
    }
    function dismissCard(id) { cards = cards.filter(function(c) { return c.id !== id; }); }
    function dropStickyCards(provider, waitingKeys) {
        const keep = cards.filter(function(c) { return c.provider !== provider || !c.sticky || !c.key || waitingKeys[c.key]; });
        if (keep.length !== cards.length) cards = keep;
    }
    function cardById(id) {
        for (let i = 0; i < cards.length; i++) if (cards[i].id === id) return cards[i];
        return null;
    }

    // The card's (or log row's) main button.
    function actOn(e) {
        if (!e) return;
        const p = providerById(e.provider);
        if (e.key) {
            for (let i = 0; i < p.sessions.length; i++)
                if (Model.sessionKey(p.sessions[i]) === e.key) { focusSession(p.sessions[i]); dismissCard(e.id); return; }
        }
        if (e.job && e.job.sessionId) { resume(p, { sessionId: e.job.sessionId, cwd: e.job.cwd }); dismissCard(e.id); return; }
        if (e.sessionId && e.cwd) { resume(p, { sessionId: e.sessionId, cwd: e.cwd }); dismissCard(e.id); return; }
        openFor(e);
    }
    function openFor(e) {
        alertsView = false;
        if (e.provider) currentId = e.provider;
        tab = e.kind === "limit" || e.kind === "reset" ? 1 : e.kind === "mcp" || e.kind === "login" ? 4 : 0;
        open("");
        dismissCard(e.id);
    }
    function markAlertsRead() {
        if (!unreadAlerts) return;
        alertLog = alertLog.map(function(e) { return Object.assign({}, e, { read: true }); });
        saveAlerts();
    }
    function clearAlerts() { alertLog = []; saveAlerts(); }
    function saveAlerts() {
        if (!alertsReady) return;
        const text = JSON.stringify(alertLog);
        if (text === alertsSaved) return;
        alertsSaved = text;
        alertsFile.setText(text);
    }
    FileView {
        id: alertsFile
        path: root.stateReady ? root.stateDir + "/alerts.json" : ""
        atomicWrites: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const raw = String(text() || "[]");
            root.alertsReady = true;
            if (raw === root.alertsSaved) return;
            try {
                const list = JSON.parse(raw);
                root.alertLog = Array.isArray(list) ? Model.trimLog(list.filter(function(e) { return e && e.id && e.ts; }), 50) : [];
            } catch (e) { root.alertLog = []; }
            root.alertsSaved = raw;
        }
        onLoadFailed: root.alertsReady = true
    }

    // ---------------------------------------------------------------- sounds

    readonly property var ownSounds: [["pulse", "Pulse bell"], ["pulse-marimba", "Pulse marimba"], ["pulse-glass", "Pulse glass"]]
    readonly property var systemSounds: ["complete", "bell", "message", "message-new-instant", "dialog-information", "dialog-warning",
        "window-attention", "window-question", "service-login", "device-added", "power-plug", "trash-empty", "camera-shutter",
        "network-connectivity-established", "alarm-clock-elapsed"]
    function soundLabel(v) {
        for (let i = 0; i < ownSounds.length; i++) if (ownSounds[i][0] === v) return ownSounds[i][1];
        if (v === "claude") return "Pulse bell";
        if (v === "none" || v === "") return "None";
        return String(v).replace(/^.*\//, "").replace(/\.(oga|ogg|wav)$/, "").replace(/-/g, " ");
    }
    // Render the tones once in the background, so the first alert is on time.
    Process {
        running: root.active && root.soundsOn && !root.soundsPrepared
        command: Commands.helperCommand("dwm-quickshell-agent-pulse", "agent-pulse", ["prepare-sounds"], true)
        onExited: root.soundsPrepared = true
    }
    property bool soundsPrepared: false

    function soundFor(kind) {
        return kind === "finished" ? soundFinished : kind === "warning" ? soundWarning : soundNeedsYou;
    }
    function playSound(kind) {
        if (!soundsOn) return;
        const k = kind === "finished" ? "finished" : kind === "warning" ? "warning" : "needs";
        Quickshell.execDetached(Commands.helperCommand("dwm-quickshell-agent-pulse", "agent-pulse",
            ["play", k, soundFor(k), String(soundVolume / 100)], true));
    }
    // Preview always plays, even with sounds off.
    function previewSound(value, kind) {
        Quickshell.execDetached(Commands.helperCommand("dwm-quickshell-agent-pulse", "agent-pulse",
            ["play", kind, String(value), String(Math.max(soundVolume, 30) / 100)], true));
    }

    // ---------------------------------------------------------------- actions

    // Arguments go straight to the program, never through a shell string.
    function inTerminal(cwd, argv) {
        const dir = String(cwd || "").charAt(0) === "/" ? cwd : home;
        Quickshell.execDetached(["sh", "-c", "cd -- \"$1\" 2>/dev/null || cd; shift; exec \"$@\"", "agent-pulse-terminal", dir]
            .concat(Commands.helperCommand("dwm-terminal", "-e", argv, true)));
    }

    function focusSession(s) {
        if (!s) return false;
        Quickshell.execDetached(Commands.helperCommand("dwm-quickshell-agent-pulse", "agent-pulse",
            ["focus"].concat((s.chain || [s.pid]).map(function(x) { return String(x); })), true));
        close();
        return true;
    }
    function focusWaiting() {
        const list = [current].concat(providers.filter(function(p) { return p !== current; }));
        for (let i = 0; i < list.length; i++)
            for (let j = 0; j < list[i].sessions.length; j++)
                if (list[i].sessions[j].status === "waiting") return focusSession(list[i].sessions[j]);
        return false;
    }
    property string lastCycledKey: ""
    function cycleWaiting() {
        const all = claudeProvider.sessions.concat(codexProvider.sessions);
        const s = Model.nextWaiting(all, lastCycledKey);
        if (!s) return false;
        lastCycledKey = Model.sessionKey(s);
        return focusSession(s);
    }

    function openEditor(cwd) {
        if (String(cwd || "").charAt(0) !== "/") return;
        if (editor === "code" || editor === "zed") Quickshell.execDetached(["sh", "-c", "cd -- \"$1\" && exec \"$2\" .", "agent-pulse-editor", cwd, editor]);
        else if (editor === "nvim") inTerminal(cwd, ["nvim", "."]);
        else inTerminal(cwd, ["sh", "-c", "exec ${VISUAL:-${EDITOR:-nvim}} .", "agent-pulse-editor"]);
        close();
    }
    function openLauncher(cwd) {
        const p = current;
        launchCwd = cwd || (tab === 0 && selected >= 0 && p.sessions[selected] ? p.sessions[selected].cwd : "")
            || (pins.length ? pins[0] : "") || home;
        alertsView = false;
        launcherOpen = true;
        open("");
    }
    function closeLauncher() { launcherOpen = false; }
    function cycleLaunchFolder(dir) {
        const list = [home].concat(current.folders.map(function(f) { return f.cwd; }).filter(function(c) { return c !== home; }));
        const at = Math.max(0, list.indexOf(launchCwd));
        launchCwd = list[(at + dir + list.length) % list.length];
    }
    function launch(prompt) {
        inTerminal(launchCwd || home, current.launchArgs(prompt));
        launcherOpen = false;
        close();
    }
    function resume(p, row) {
        if (!row || !/^[0-9a-f-]{8,64}$/i.test(String(row.sessionId))) return;
        inTerminal(row.cwd || home, p.resumeArgs(row.sessionId));
        close();
    }
    function newSession(p, cwd) { inTerminal(cwd || home, [p.cli]); close(); }
    function updateCli(p) {
        if (p.version.install === "system") updateCenterRequested();
        else inTerminal(home, p.updateArgs());
        close();
    }
    function openUrl(url) {
        if (!/^https:\/\//.test(String(url))) return;
        Quickshell.execDetached(["xdg-open", url]);
        close();
    }
    function openFolder(path) {
        if (String(path || "").charAt(0) !== "/") return;
        Quickshell.execDetached(["xdg-open", path]);
        close();
    }
    function copyText(text) {
        Quickshell.clipboardText = String(text);
        copiedId = String(text);
        copiedTimer.restart();
    }
    Timer { id: copiedTimer; interval: 1500; onTriggered: root.copiedId = "" }

    // ---------------------------------------------------------------- ipc

    IpcHandler {
        target: "agentpulse"
        function toggle(): void { root.toggle(""); }
        function open(): void { root.open(""); }
        function close(): void { root.close(); }
        // live, usage, stats, history, setup; claude or codex; or both: codex:usage
        function openTab(name: string): void { root.openTab(name); }
        function refresh(): void { root.refreshAll(); }
        function focusWaiting(): bool { return root.focusWaiting(); }
        function cycleWaiting(): bool { return root.cycleWaiting(); }
        function isOpen(): bool { return root.visible; }
        function waitingCount(): int { return root.waitingTotal; }
        function launch(provider: string): void { if (provider) root.currentId = provider === "codex" ? "codex" : "claude"; root.openLauncher(""); }
        function dismissCards(): void { root.cards = []; }
        function sounds(kind: string): void {
            root.alertsView = false;
            root.tab = 4;
            root.soundPicker = kind === "needs" || kind === "warning" ? kind : "finished";
            root.open("");
        }
        function clearAlerts(): void { root.clearAlerts(); }
        function alerts(): void { root.alertsView = true; root.open(""); root.markAlertsRead(); }
        function testAlert(kind: string): void {
            const p = root.current;
            const s = p.sessions.length ? p.sessions[0]
                : { pid: 0, key: "", project: "demo", title: "Demo session", modelName: p.provider === "codex" ? "GPT-5" : "Opus 5.5", tokens: 1200000, cost: 2.4 };
            const k = String(kind || "finished");
            root.playSound(k === "finished" || k === "jobdone" ? "finished" : k === "context" || k === "limit" ? "warning" : "needs");
            root.raiseAlert(p, { kind: k, session: Object.assign({}, s, { pid: 0, key: "", approval: k === "approval" ? { tool: "Bash", detail: "rm -rf dist" } : null }),
                ranFor: 252, pct: 83, threshold: 90, window: { label: "Weekly", pct: 91 },
                job: k.indexOf("job") === 0 ? { name: "demo-job", state: k === "jobdone" ? "done" : "blocked", project: s.project, sessionId: "" } : null });
        }
        function testSound(kind: string): void { root.playSound(kind === "needs" || kind === "warning" ? kind : "finished"); }
        function setting(key: string, value: string): bool { return root.setSetting(key, value); }
        function status(): string {
            return [claudeProvider.status_line(), codexProvider.status_line()].filter(function(x) { return x !== ""; }).join("\n");
        }
    }
}
