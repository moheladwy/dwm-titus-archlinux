import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.core
import "PulseModel.js" as Model

pragma ComponentBehavior: Bound

// The Agent Pulse panel, dropped down from its bar widget. One tab per
// agent (Claude, Codex); under each, the same panel: a header, a summary
// strip, and Live / Usage / Stats / History / Setup.
ClickAwayPopup {
    id: root

    required property var pulse
    required property var panelWindow

    readonly property var p: pulse.current
    readonly property int cardWidth: Theme.scaledSize(520)
    readonly property int edgeMargin: Theme.rowSpacing
    readonly property int screenHeight: panelWindow && panelWindow.screen ? panelWindow.screen.height : 0

    visible: panelWindow !== null && panelWindow.screen !== null && pulse.visible
    targetWindow: panelWindow
    popupWidth: cardWidth
    popupHeight: Math.max(Theme.scaledSize(320),
        Math.min(Theme.scaledSize(760), root.screenHeight - Theme.panelHeight - edgeMargin * 2))
    popupX: panelWindow ? Math.max(edgeMargin, panelWindow.width - cardWidth - edgeMargin) : edgeMargin
    popupY: Theme.panelHeight
    onDismissed: root.pulse.close()

    onVisibleChanged: {
        if (visible) Qt.callLater(root.focusKeys);
        else root.pulse.close();
    }

    function focusKeys() {
        if (root.pulse.launcherOpen) launchInput.focusInput();
        else if (root.pulse.tab === 3 && !root.pulse.alertsView) search.focusInput();
        else card.forceActiveFocus();
    }
    Connections {
        target: root.pulse
        function onTabChanged() { Qt.callLater(root.focusKeys); }
        function onLauncherOpenChanged() {
            if (root.pulse.launcherOpen) launchInput.clear();
            Qt.callLater(root.focusKeys);
        }
        function onCurrentIdChanged() { search.clear(); root.pulse.query = ""; }
    }

    // ---------------------------------------------------------------- keyboard

    function listLength() { return pulse.tab === 0 ? p.sessions.length : pulse.tab === 3 ? p.historyRows.length : 0; }
    function select(i) {
        const n = listLength();
        pulse.selected = n === 0 ? -1 : Math.max(-1, Math.min(n - 1, i));
    }
    function activate() {
        const i = pulse.selected >= 0 ? pulse.selected : 0;
        if (pulse.tab === 0 && p.sessions.length) pulse.focusSession(p.sessions[i]);
        else if (pulse.tab === 3 && p.historyRows.length) pulse.resume(p, p.historyRows[i]);
    }
    function switchProvider(dir) {
        const list = pulse.providers;
        if (list.length < 2) return;
        const at = Math.max(0, list.indexOf(p));
        pulse.selectProvider(list[(at + dir + list.length) % list.length].provider);
    }
    function handleKey(event, inField) {
        const k = event.key;
        if (k === Qt.Key_Escape) {
            if (inField && pulse.query !== "") { pulse.query = ""; search.clear(); }
            else if (pulse.selected >= 0) pulse.selected = -1;
            else if (pulse.alertsView) pulse.alertsView = false;
            else pulse.close();
            return true;
        }
        if (k === Qt.Key_Down) { select(pulse.selected + 1); return true; }
        if (k === Qt.Key_Up) { select(pulse.selected - 1); return true; }
        if (k === Qt.Key_Return || k === Qt.Key_Enter) { activate(); return true; }
        if (k === Qt.Key_Tab) { pulse.alertsView = false; pulse.tab = (pulse.tab + 1) % 5; return true; }
        if (k === Qt.Key_Backtab) { pulse.alertsView = false; pulse.tab = (pulse.tab + 4) % 5; return true; }
        if (inField) return false;
        if (k >= Qt.Key_1 && k <= Qt.Key_5) { pulse.alertsView = false; pulse.tab = k - Qt.Key_1; return true; }
        if (k === Qt.Key_BracketLeft) { switchProvider(-1); return true; }
        if (k === Qt.Key_BracketRight) { switchProvider(1); return true; }
        if (k === Qt.Key_R) { p.refreshAll(); return true; }
        if (k === Qt.Key_N) { pulse.openLauncher(""); return true; }
        if (k === Qt.Key_Slash) { pulse.alertsView = false; pulse.tab = 3; return true; }
        return false;
    }

    ShellSurface {
        id: card

        anchors.fill: parent
        focus: true
        Keys.onPressed: event => { if (root.handleKey(event, false)) event.accepted = true; }

        ColumnLayout {
            anchors.fill: parent
            spacing: root.p.sp(12)

            // ---- agents -------------------------------------------------------
            Row {
                Layout.fillWidth: true
                visible: root.pulse.providers.length > 1
                spacing: root.p.sp(6)

                Repeater {
                    model: root.pulse.providers

                    Rectangle {
                        id: agentTab
                        required property var modelData
                        readonly property bool chosen: root.p === modelData
                        objectName: "agentPulseTab-" + modelData.provider
                        implicitWidth: agentRow.implicitWidth + root.p.sp(20)
                        implicitHeight: agentRow.implicitHeight + root.p.sp(10)
                        radius: root.p.radius
                        color: chosen ? Qt.alpha(modelData.accent, 0.14) : agentHover.hovered ? root.p.subtle : "transparent"
                        border.width: 1
                        border.color: chosen ? Qt.alpha(modelData.accent, 0.7) : root.p.line

                        HoverHandler { id: agentHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: root.pulse.selectProvider(agentTab.modelData.provider) }

                        Row {
                            id: agentRow
                            anchors.centerIn: parent
                            spacing: root.p.sp(7)
                            PulseMark {
                                anchors.verticalCenter: parent.verticalCenter
                                kind: agentTab.modelData.provider
                                size: root.p.fBody
                                brand: agentTab.chosen && agentTab.modelData.provider === "codex"
                                tint: agentTab.chosen ? agentTab.modelData.accent : root.p.dim
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                text: agentTab.modelData.label
                                color: agentTab.chosen || agentHover.hovered ? root.p.fg : root.p.dim
                                font.family: root.p.fontFamily
                                font.pixelSize: root.p.fBodySmall
                                font.bold: agentTab.chosen
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: agentTab.modelData.mainWin !== null
                                textFormat: Text.PlainText
                                text: agentTab.modelData.mainWin ? root.pulse.pctText(agentTab.modelData.mainWin.pct) : ""
                                color: agentTab.modelData.mainWin ? agentTab.modelData.gauge(agentTab.modelData.mainWin.pct) : root.p.dim
                                font.family: root.p.fontFamily
                                font.pixelSize: root.p.fCaption
                            }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: agentTab.modelData.waiting > 0
                                height: Math.round(root.p.fCaption * 1.3)
                                width: Math.max(height, agentBadge.implicitWidth + root.p.sp(8))
                                radius: root.p.radius
                                color: agentTab.modelData.approvals > 0 ? agentTab.modelData.urgentColor : agentTab.modelData.accent
                                Text {
                                    id: agentBadge
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: String(agentTab.modelData.waiting)
                                    color: agentTab.modelData.onAccent
                                    font.family: root.p.fontFamily
                                    font.pixelSize: Math.round(root.p.fCaption * 0.9)
                                    font.bold: true
                                }
                            }
                        }
                    }
                }
            }

            // ---- header -------------------------------------------------------
            RowLayout {
                Layout.fillWidth: true
                spacing: root.p.sp(8)
                z: 3

                PulseMark { kind: root.p.provider; size: Math.round(root.p.fTitle * 1.1); brand: root.p.provider === "codex"; tint: root.p.accent }
                Text {
                    textFormat: Text.PlainText
                    text: root.p.label
                    color: root.p.fg
                    font.family: root.p.fontFamily
                    font.pixelSize: root.p.fTitle
                    font.bold: true
                }
                PulseTag { ui: root.p; visible: root.p.usage.plan !== ""; label: root.p.usage.plan || ""; tint: root.p.accent }
                // Status: a dot, with the detail on hover.
                Item {
                    visible: root.pulse.statusCheck
                    implicitWidth: root.p.sp(18)
                    implicitHeight: root.p.sp(18)
                    Rectangle {
                        anchors.centerIn: parent
                        width: root.p.sp(7)
                        height: width
                        radius: width / 2
                        color: root.p.incident ? root.p.urgentColor : (root.p.status.indicator === "unknown" ? root.p.dim : root.p.pal.green)
                        SequentialAnimation on opacity {
                            running: root.p.incident && !Theme.reducedMotion
                            loops: Animation.Infinite
                            alwaysRunToEnd: true
                            NumberAnimation { to: 0.3; duration: 700 }
                            NumberAnimation { to: 1; duration: 700 }
                        }
                    }
                    HoverHandler { id: statusHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: root.pulse.openUrl(root.p.statusUrl) }
                    PulseHint {
                        ui: root.p
                        shown: statusHover.hovered
                        anchors.top: parent.bottom
                        anchors.left: parent.left
                        label: root.p.status.description || (root.p.status.indicator === "unknown" ? "Status unknown (offline?)" : "All systems operational")
                    }
                }
                Item { Layout.fillWidth: true }
                IconButton {
                    glyph: root.pulse.unreadAlerts > 0 ? "\u{f116b}" : "\u{f009a}"
                    hint: root.pulse.alertsView ? "Back to tabs" : "Alerts"
                    on: root.pulse.alertsView
                    badge: root.pulse.unreadAlerts
                    onClicked: { root.pulse.alertsView = !root.pulse.alertsView; if (root.pulse.alertsView) root.pulse.markAlertsRead(); }
                }
                IconButton {
                    glyph: "\u{f0415}"
                    hint: "Ask " + root.p.label + "\u2026 (n)"
                    onClicked: root.pulse.launcherOpen ? root.pulse.closeLauncher() : root.pulse.openLauncher("")
                }
                IconButton {
                    glyph: "\u{f0450}"
                    hint: "Refresh (r)"
                    spinning: root.p.scanBusy || root.p.usageBusy
                    onClicked: root.p.refreshAll()
                }
                IconButton {
                    glyph: "\u{f03cc}"
                    hint: root.p.provider === "codex" ? "Usage on chatgpt.com" : "Usage on claude.ai"
                    onClicked: root.pulse.openUrl(root.p.usageUrl)
                }
            }

            // ---- account: who this CLI is signed in as --------------------------
            RowLayout {
                objectName: "agentPulseAccount"
                Layout.fillWidth: true
                Layout.topMargin: -root.p.sp(6)
                spacing: root.p.sp(6)
                visible: root.p.accountLine !== "" || !root.p.health.signedIn
                Text {
                    textFormat: Text.PlainText
                    text: "\u{f0004}"
                    color: root.p.health.signedIn ? root.p.dim : root.p.urgentColor
                    font.family: root.p.fontFamily
                    font.pixelSize: root.p.fCaption
                }
                Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: root.p.health.signedIn ? root.p.accountLine : "Not signed in: run " + root.p.cli
                    color: root.p.health.signedIn ? root.p.dim : root.p.urgentColor
                    font.family: root.p.fontFamily
                    font.pixelSize: root.p.fCaption
                    elide: Text.ElideRight
                }
                PulseTag {
                    ui: root.p
                    visible: (root.p.account.role || "") !== ""
                    label: root.p.account.role || ""
                    tint: root.p.dim
                }
                PulseRowAction {
                    ui: root.p
                    visible: root.p.accountEmail !== ""
                    glyph: "\u{f018f}"
                    hint: "Copy email"
                    done: root.pulse.copiedId === root.p.accountEmail
                    onClicked: root.pulse.copyText(root.p.accountEmail)
                }
            }

            // ---- hero ---------------------------------------------------------
            RowLayout {
                Layout.fillWidth: true
                spacing: root.p.sp(14)

                Ring {
                    Layout.preferredWidth: root.p.sp(62)
                    Layout.preferredHeight: root.p.sp(62)
                    used: root.p.sessionWin ? root.p.sessionWin.pct : 0
                    known: root.p.sessionWin !== null
                    caption: root.pulse.showRemaining ? "session left" : "session"
                    onClicked: root.pulse.tab = 1
                }

                RowLayout {
                    id: heroStats
                    Layout.fillWidth: true
                    spacing: 0
                    readonly property var sp: root.p.sessionWin ? Model.pace(root.p.sessionWin, root.pulse.now) : null

                    HeroStat {
                        Layout.fillWidth: true
                        value: root.p.sessionWin && root.p.sessionWin.resetsAt ? Model.duration(root.p.sessionWin.resetsAt - root.pulse.now) : "\u2013"
                        caption: heroStats.sp && heroStats.sp.state !== "unknown"
                            ? heroStats.sp.arrow + " " + (heroStats.sp.state === "on" ? "on pace" : Math.abs(heroStats.sp.delta) + " pts " + (heroStats.sp.delta > 0 ? "ahead" : "under"))
                            : "until reset"
                        tint: !heroStats.sp ? root.p.fg : heroStats.sp.state === "hot" ? root.p.urgentColor : heroStats.sp.state === "ahead" ? root.p.pal.yellow : root.p.fg
                        onClicked: root.pulse.tab = 1
                    }
                    Divider {}
                    HeroStat {
                        Layout.fillWidth: true
                        value: root.p.weeklyWin ? root.pulse.pctText(root.p.weeklyWin.pct) : "\u2013"
                        tint: root.p.weeklyWin ? root.p.gauge(root.p.weeklyWin.pct) : root.p.fg
                        caption: root.pulse.showRemaining ? "weekly left" : "weekly"
                        onClicked: root.pulse.tab = 1
                    }
                    Divider {}
                    HeroStat {
                        Layout.fillWidth: true
                        value: !root.p.stats ? "\u2013" : root.p.showCost ? Model.cost(root.p.stats.today.cost) : Model.tokens(root.p.stats.today.tokens)
                        caption: root.p.showCost ? "today" : "tokens today"
                        onClicked: root.pulse.tab = 2
                    }
                    Divider {}
                    HeroStat {
                        Layout.fillWidth: true
                        value: root.p.approvals > 0 ? String(root.p.approvals) : root.p.waiting > 0 ? String(root.p.waiting) : String(root.p.sessions.length)
                        tint: root.p.approvals > 0 ? root.p.urgentColor : root.p.waiting > 0 ? root.p.accent : root.p.fg
                        caption: root.p.approvals > 0 ? "need approval" : root.p.waiting > 0 ? "waiting" : (root.p.busy > 0 ? root.p.busy + " working" : "sessions")
                        onClicked: root.pulse.tab = 0
                    }
                }
            }

            // ---- launcher -----------------------------------------------------
            Column {
                Layout.fillWidth: true
                visible: root.pulse.launcherOpen
                spacing: root.p.sp(8)

                PulseField {
                    id: launchInput
                    objectName: "agentPulseLaunchInput"
                    ui: root.p
                    width: parent.width
                    markKind: root.p.provider
                    strongBorder: true
                    placeholderText: "Ask " + root.p.label + "\u2026  Enter to start in " + Model.shortPath(root.pulse.launchCwd, root.pulse.home)
                        + "  \u00b7  Tab: folder  \u00b7  Esc"
                    onKeyPressed: event => {
                        if (event.key === Qt.Key_Escape) { root.pulse.closeLauncher(); event.accepted = true; }
                        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { root.pulse.launch(launchInput.text); event.accepted = true; }
                        else if (event.key === Qt.Key_Tab) { root.pulse.cycleLaunchFolder(1); event.accepted = true; }
                        else if (event.key === Qt.Key_Backtab) { root.pulse.cycleLaunchFolder(-1); event.accepted = true; }
                    }
                }
                FolderStrip {
                    width: parent.width
                    chosen: root.pulse.launchCwd
                    withHome: true
                    onPicked: cwd => { root.pulse.launchCwd = cwd; launchInput.focusInput(); }
                }
            }

            // ---- incident banner ----------------------------------------------
            Rectangle {
                Layout.fillWidth: true
                visible: root.p.incident
                implicitHeight: banner.implicitHeight + root.p.sp(14)
                radius: root.p.radius
                color: Qt.alpha(root.p.urgentColor, 0.12)
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: root.pulse.openUrl(root.p.status.incidents.length ? root.p.status.incidents[0].url : root.p.statusUrl) }
                Rectangle { width: root.p.sp(3); height: parent.height; radius: 1; color: root.p.urgentColor }
                Column {
                    id: banner
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: root.p.sp(12)
                    anchors.rightMargin: root.p.sp(10)
                    spacing: root.p.sp(2)
                    Text {
                        width: parent.width
                        textFormat: Text.PlainText
                        text: root.p.status.description || ""
                        color: root.p.urgentColor
                        font.family: root.p.fontFamily
                        font.pixelSize: root.p.fBodySmall
                        font.bold: true
                        elide: Text.ElideRight
                    }
                    Repeater {
                        model: root.p.status.incidents || []
                        Text {
                            required property var modelData
                            width: parent.width
                            textFormat: Text.PlainText
                            text: modelData.name + " \u00b7 " + modelData.status
                            color: root.p.fg
                            font.family: root.p.fontFamily
                            font.pixelSize: root.p.fCaption
                            elide: Text.ElideRight
                        }
                    }
                }
            }

            // ---- tabs ---------------------------------------------------------
            Item {
                Layout.fillWidth: true
                implicitHeight: tabsRow.implicitHeight
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: root.p.line }
                Row {
                    id: tabsRow
                    spacing: root.p.sp(18)
                    Tab { glyph: "\u{f040a}"; label: "Live"; count: root.p.sessions.length; badge: root.p.waiting; selected: root.pulse.tab === 0; onClicked: root.pulse.tab = 0 }
                    Tab { glyph: "\u{f029a}"; label: "Usage"; selected: root.pulse.tab === 1; onClicked: root.pulse.tab = 1 }
                    Tab { glyph: "\u{f0128}"; label: "Stats"; selected: root.pulse.tab === 2; onClicked: root.pulse.tab = 2 }
                    Tab { glyph: "\u{f02da}"; label: "History"; selected: root.pulse.tab === 3; onClicked: root.pulse.tab = 3 }
                    Tab { glyph: "\u{f0493}"; label: "Setup"; dot: root.p.healthIssue; selected: root.pulse.tab === 4; onClicked: root.pulse.tab = 4 }
                }
            }

            // ---- alerts log ---------------------------------------------------
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.pulse.alertsView
                spacing: root.p.sp(10)
                RowLayout {
                    Layout.fillWidth: true
                    Section { text: "Alerts \u00b7 last " + root.pulse.alertLog.length }
                    Item { Layout.fillWidth: true }
                    PulseTag { ui: root.p; visible: root.pulse.alertLog.length > 0; label: "Clear"; tint: root.p.dim; clickable: true; onClicked: root.pulse.clearAlerts() }
                }
                Scroller {
                    id: alertScroll
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Column {
                        width: alertScroll.width
                        spacing: root.p.sp(2)
                        Repeater {
                            model: root.pulse.alertLog
                            AlertRow { required property var modelData; e: modelData; width: parent.width }
                        }
                        Empty {
                            visible: root.pulse.alertLog.length === 0
                            width: parent.width
                            height: alertScroll.height
                            glyph: "\u{f009a}"
                            message: "No alerts yet."
                        }
                    }
                }
            }

            StackLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: !root.pulse.alertsView
                currentIndex: root.pulse.tab

                // ================================================== LIVE
                Scroller {
                    id: liveScroll
                    Column {
                        width: liveScroll.width
                        spacing: root.p.sp(2)
                        Repeater {
                            model: root.p.sessions
                            SessionRow {
                                required property var modelData
                                required property int index
                                s: modelData
                                rowIndex: index
                                width: parent.width
                            }
                        }
                        Empty {
                            visible: root.p.sessions.length === 0
                            width: parent.width
                            height: root.p.jobs.length ? root.p.sp(170) : liveScroll.height
                            markKind: root.p.provider
                            message: root.p.provider === "codex" ? "No Codex session is running." : "No Claude Code session is running."
                            actionLabel: "Ask " + root.p.label + "\u2026"
                            onAction: root.pulse.openLauncher("")
                        }
                        Column {
                            width: parent.width
                            visible: root.p.jobs.length > 0
                            topPadding: root.p.sp(12)
                            spacing: root.p.sp(4)
                            Section { text: "Background jobs \u00b7 last 7 days" }
                            Repeater {
                                model: root.p.jobs
                                JobRow { required property var modelData; j: modelData; width: parent.width }
                            }
                        }
                    }
                }

                // ================================================== USAGE
                Scroller {
                    id: usageScroll
                    Column {
                        width: usageScroll.width
                        spacing: root.p.sp(18)
                        topPadding: root.p.sp(4)

                        Repeater {
                            model: root.p.usage.windows || []
                            LimitMeter { required property var modelData; w: modelData; width: parent.width }
                        }
                        Empty {
                            visible: (root.p.usage.windows || []).length === 0
                            width: parent.width
                            height: root.p.sp(200)
                            glyph: "\u{f029a}"
                            message: root.p.usage.error ? "Usage unavailable: " + root.p.usage.error : "Loading usage\u2026"
                        }

                        Column {
                            width: parent.width
                            spacing: root.p.sp(8)
                            visible: (root.p.usage.breakdown || []).some(function(r) { return r.pct > 0; })
                            Section { text: "This week by surface" }
                            Row {
                                width: parent.width
                                height: root.p.sp(6)
                                spacing: root.p.sp(2)
                                Repeater {
                                    model: (root.p.usage.breakdown || []).filter(function(r) { return r.pct > 0; })
                                    Rectangle {
                                        required property var modelData
                                        required property int index
                                        height: parent.height
                                        width: Math.max(height, (parent.width - parent.spacing * 3) * modelData.pct / 100)
                                        radius: root.p.radius / 2
                                        color: [root.p.accent, root.p.pal.magenta, root.p.pal.cyan, root.p.pal.yellow][index % 4]
                                    }
                                }
                            }
                            Flow {
                                width: parent.width
                                spacing: root.p.sp(14)
                                Repeater {
                                    model: (root.p.usage.breakdown || []).filter(function(r) { return r.pct > 0; })
                                    Row {
                                        required property var modelData
                                        required property int index
                                        spacing: root.p.sp(5)
                                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: root.p.sp(7); height: width; radius: 2; color: [root.p.accent, root.p.pal.magenta, root.p.pal.cyan, root.p.pal.yellow][index % 4] }
                                        Text { textFormat: Text.PlainText; text: modelData.label + " " + modelData.pct + "%"; color: root.p.dim; font.family: root.p.fontFamily; font.pixelSize: root.p.fCaption }
                                    }
                                }
                            }
                        }

                        Column {
                            width: parent.width
                            spacing: root.p.sp(6)
                            visible: root.p.usage.extra !== null && root.p.usage.extra !== undefined
                            readonly property var ex: root.p.usage.extra || ({})
                            Section { text: parent.ex.currency === "credits" ? "Credits" : "Extra usage" }
                            BarLine {
                                width: parent.width
                                readonly property var ex: root.p.usage.extra || ({})
                                label: ex.currency === "credits"
                                    ? (ex.unlimited ? "Unlimited credits" : "Credits balance")
                                    : "Spent " + Model.cost(ex.used) + (ex.limit ? " of " + Model.cost(ex.limit) : "")
                                value: ex.balance !== null && ex.balance !== undefined
                                    ? (ex.currency === "credits" ? String(ex.balance) : Model.cost(ex.balance) + " left") : ""
                                ratio: ex.limit ? ex.used / ex.limit : 0
                                tint: root.p.gauge(ex.limit ? 100 * ex.used / ex.limit : 0)
                            }
                        }

                        Text {
                            width: parent.width
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            text: (root.p.usage.updatedAt
                                    ? (root.p.localUsage ? "Codex's last local record, " : "Updated ") + Model.ago(root.p.usage.updatedAt, root.pulse.now)
                                    : "Not updated yet")
                                + (root.p.usage.stale && root.p.usage.error ? " \u00b7 " + root.p.usage.error : "")
                                + (root.p.usage.retryAt > root.pulse.now ? " \u00b7 next try in " + Model.duration(root.p.usage.retryAt - root.pulse.now) : "")
                                + "  \u00b7  the white mark is an even burn rate"
                            color: root.p.usage.stale ? root.p.pal.orange : root.p.faint
                            font.family: root.p.fontFamily
                            font.pixelSize: root.p.fCaption
                        }
                    }
                }

                // ================================================== STATS
                Scroller {
                    id: statsScroll
                    Column {
                        width: statsScroll.width
                        spacing: root.p.sp(18)
                        topPadding: root.p.sp(4)
                        visible: root.p.stats !== null

                        FlatStats {
                            width: parent.width
                            items: root.p.stats ? [
                                [root.p.showCost ? Model.cost(root.p.stats.today.cost) : Model.tokens(root.p.stats.today.tokens), "Today", root.p.showCost ? Model.tokens(root.p.stats.today.tokens) + " tok" : "tokens"],
                                [root.p.showCost ? Model.cost(root.p.stats.week.cost) : Model.tokens(root.p.stats.week.tokens), "7 days", root.p.showCost ? Model.tokens(root.p.stats.week.tokens) + " tok" : "tokens"],
                                [root.p.showCost ? Model.cost(root.p.stats.month.cost) : Model.tokens(root.p.stats.month.tokens), "30 days", root.p.showCost ? Model.tokens(root.p.stats.month.tokens) + " tok" : "tokens"]] : []
                        }

                        // 7-day chart.
                        Item {
                            width: parent.width
                            height: root.p.sp(104)
                            Row {
                                anchors.fill: parent
                                spacing: root.p.sp(8)
                                Repeater {
                                    model: root.p.stats ? Model.chartBars(root.p.showCost ? root.p.stats.chart
                                        : root.p.stats.chart.map(function(c) { return { label: c.label, cost: c.tokens, tokens: c.tokens }; })) : []
                                    Item {
                                        id: dayCol
                                        required property var modelData
                                        required property int index
                                        readonly property bool today: index === 6
                                        width: (parent.width - 6 * parent.spacing) / 7
                                        height: parent.height
                                        HoverHandler { id: barHover }
                                        Text {
                                            id: dayLabel
                                            anchors.bottom: parent.bottom
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            textFormat: Text.PlainText
                                            text: dayCol.today ? "Today" : dayCol.modelData.label
                                            color: dayCol.today ? root.p.fg : root.p.dim
                                            font.family: root.p.fontFamily
                                            font.pixelSize: root.p.fCaption
                                            font.bold: dayCol.today
                                        }
                                        Rectangle {
                                            id: bar7
                                            anchors.bottom: dayLabel.top
                                            anchors.bottomMargin: root.p.sp(5)
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: parent.width * 0.7
                                            height: Math.max(2, (parent.height - dayLabel.height - root.p.sp(24)) * dayCol.modelData.ratio)
                                            radius: root.p.radius / 2
                                            color: dayCol.today || barHover.hovered ? root.p.accent : Qt.alpha(root.p.accent, 0.38)
                                            Behavior on height { NumberAnimation { duration: Theme.reducedMotion ? 0 : 400; easing.type: Easing.OutCubic } }
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.bottom: bar7.top
                                            anchors.bottomMargin: root.p.sp(3)
                                            visible: dayCol.modelData.cost > 0 || dayCol.modelData.tokens > 0
                                            textFormat: Text.PlainText
                                            text: root.p.showCost ? Model.cost(dayCol.modelData.cost).replace(".00", "") : Model.tokens(dayCol.modelData.tokens)
                                            color: dayCol.today || barHover.hovered ? root.p.fg : root.p.faint
                                            font.family: root.p.fontFamily
                                            font.pixelSize: Math.round(root.p.fCaption * 0.9)
                                        }
                                    }
                                }
                            }
                        }

                        Column {
                            width: parent.width
                            spacing: root.p.sp(12)
                            Section { text: "Projects \u00b7 last 7 days" }
                            Repeater {
                                model: root.p.stats ? root.p.stats.projects : []
                                ProjectRow { required property var modelData; pr: modelData; width: parent.width }
                            }
                        }

                        Column {
                            width: parent.width
                            spacing: root.p.sp(10)
                            Section { text: "Models \u00b7 last 7 days" }
                            Repeater {
                                model: root.p.stats ? root.p.stats.models : []
                                Column {
                                    id: modelCol
                                    required property var modelData
                                    width: parent.width
                                    spacing: root.p.sp(4)
                                    RowLayout {
                                        width: parent.width
                                        spacing: root.p.sp(8)
                                        PulseModelTag { ui: root.p; model: modelCol.modelData.model }
                                        Text { Layout.fillWidth: true; textFormat: Text.PlainText; text: modelCol.modelData.messages + " replies"; color: root.p.dim; font.family: root.p.fontFamily; font.pixelSize: root.p.fCaption }
                                        Text { textFormat: Text.PlainText; text: (root.p.showCost ? Model.cost(modelCol.modelData.cost) + "  \u00b7  " : "") + Model.tokens(modelCol.modelData.tokens); color: root.p.fg; font.family: root.p.fontFamily; font.pixelSize: root.p.fCaption }
                                    }
                                    PulseThin { ui: root.p; width: parent.width; ratio: root.p.stats.week.tokens ? modelCol.modelData.tokens / root.p.stats.week.tokens : 0; tint: root.p.modelColor(modelCol.modelData.model) }
                                }
                            }
                        }

                        Text {
                            width: parent.width
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            text: root.p.showCost
                                ? "Costs are API-equivalent estimates from local transcripts, cache included. Your plan bills a flat fee."
                                : root.p.provider === "codex" ? "Tokens from Codex's local session logs, cached input included. Codex shows no cost estimates."
                                : "Tokens from local transcripts, cache included."
                            color: root.p.faint
                            font.family: root.p.fontFamily
                            font.pixelSize: root.p.fCaption
                        }
                    }
                    Empty { visible: root.p.stats === null; width: statsScroll.width; height: statsScroll.height; glyph: "\u{f0128}"; message: "Reading transcripts\u2026" }
                }

                // ================================================== HISTORY
                ColumnLayout {
                    spacing: root.p.sp(10)

                    PulseField {
                        id: search
                        objectName: "agentPulseSearch"
                        ui: root.p
                        Layout.fillWidth: true
                        glyph: "\u{f0349}"
                        placeholderText: "Search project, title, prompt, branch"
                        onTextEdited: root.pulse.query = search.text
                        onKeyPressed: event => { if (root.handleKey(event, true)) event.accepted = true; }
                    }

                    // Start a new session in a recent folder: one scrolling strip.
                    Column {
                        Layout.fillWidth: true
                        spacing: root.p.sp(6)
                        visible: root.pulse.query === "" && root.p.folders.length > 0
                        Section { text: "New session in  \u00b7  right-click to pin" }
                        FolderStrip { width: parent.width; onPicked: cwd => root.pulse.openLauncher(cwd) }
                    }

                    Scroller {
                        id: historyScroll
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Column {
                            width: historyScroll.width
                            spacing: root.p.sp(2)
                            Repeater {
                                model: root.p.historyRows
                                HistoryRow { required property var modelData; required property int index; r: modelData; rowIndex: index; width: parent.width }
                            }
                            Empty {
                                visible: root.p.historyRows.length === 0
                                width: parent.width
                                height: root.p.sp(200)
                                glyph: "\u{f02da}"
                                message: root.pulse.query ? "Nothing matches \u201c" + root.pulse.query + "\u201d." : "No past sessions in the last 30 days."
                            }
                        }
                    }
                }

                // ================================================== SETUP
                Scroller {
                    id: setupScroll
                    Column {
                        width: setupScroll.width
                        spacing: root.p.sp(18)
                        topPadding: root.p.sp(4)
                        visible: root.p.inventory !== null

                        // ---- health
                        Column {
                            width: parent.width
                            spacing: root.p.sp(8)
                            Section { text: "Health" }
                            HealthLine {
                                glyph: "\u{f0a1e}"
                                level: root.p.version.update ? "warn" : root.p.version.local ? "ok" : "off"
                                label: (root.p.provider === "codex" ? "Codex CLI " : "Claude Code ") + (root.p.version.local || "?")
                                detail: !root.p.version.local ? root.p.cli + " was not found on PATH"
                                    : root.p.version.update ? "Update " + root.p.version.latest + " available"
                                        + (root.p.version.install === "system" ? " \u00b7 installed by the system: update with your packages" : "")
                                    : (root.p.version.latest ? "up to date" : "")
                                actionLabel: root.p.version.update ? "Update" : ""
                                onAction: root.pulse.updateCli(root.p)
                            }
                            HealthLine {
                                glyph: "\u{f0306}"
                                level: !root.p.health.signedIn || root.p.loginDaysLeft <= 0 ? "bad" : root.p.loginDaysLeft < 3 ? "warn" : "ok"
                                label: !root.p.health.signedIn ? "Not signed in"
                                    : "Signed in" + (root.p.accountEmail ? " as " + root.p.accountEmail : "") + (root.p.health.plan ? " \u00b7 " + root.p.health.plan.charAt(0).toUpperCase() + root.p.health.plan.slice(1)
                                        : root.p.health.authMode === "apikey" ? " \u00b7 API key" : "")
                                detail: !root.p.health.signedIn ? "run " + root.p.cli + " to sign in"
                                    : root.p.loginDaysLeft <= 0 ? "sign-in expired: run " + root.p.cli
                                    : root.p.accountOrganization ? root.p.accountOrganization + (root.p.account.role ? " (" + root.p.account.role + ")" : "")
                                        + (root.p.health.refreshExpiresAt ? " \u00b7 sign-in valid " + Model.duration(root.p.loginDaysLeft * 86400) + " more" : "")
                                    : root.p.health.refreshExpiresAt ? "token refreshes itself \u00b7 sign-in valid " + Model.duration(root.p.loginDaysLeft * 86400) + " more"
                                    : root.p.health.lastRefresh ? "token refreshes itself \u00b7 last refreshed " + Model.ago(root.p.health.lastRefresh, root.pulse.now)
                                    : "token refreshes itself"
                            }
                            Repeater {
                                model: root.p.health.mcpNeedsAuth || []
                                HealthLine {
                                    required property var modelData
                                    glyph: "\u{f048b}"
                                    level: "bad"
                                    label: "MCP " + modelData.name + " needs sign-in"
                                    detail: "open " + root.p.cli + " and run /mcp" + (modelData.source && modelData.source !== "user" ? " \u00b7 from " + modelData.source : "")
                                }
                            }
                        }

                        // ---- sounds
                        Column {
                            width: parent.width
                            spacing: root.p.sp(8)
                            RowLayout {
                                width: parent.width
                                spacing: root.p.sp(6)
                                Section { text: "Sounds" }
                                Item { Layout.fillWidth: true }
                                PulseTag { ui: root.p; label: root.pulse.soundsOn ? "On" : "Off"; tint: root.pulse.soundsOn ? root.p.pal.green : root.p.dim; clickable: true; onClicked: root.pulse.setSetting("sounds", root.pulse.soundsOn ? "false" : "true") }
                                PulseTag { ui: root.p; label: "\u2212"; tint: root.p.dim; clickable: true; onClicked: root.pulse.setSetting("soundVolume", Math.max(0, root.pulse.soundVolume - 10)) }
                                Text { textFormat: Text.PlainText; text: root.pulse.soundVolume + "%"; color: root.p.fg; font.family: root.p.fontFamily; font.pixelSize: root.p.fCaption }
                                PulseTag { ui: root.p; label: "+"; tint: root.p.dim; clickable: true; onClicked: root.pulse.setSetting("soundVolume", Math.min(100, root.pulse.soundVolume + 10)) }
                            }
                            SoundRow { kind: "finished"; title: "Agent finished"; key: "soundFinished"; value: root.pulse.soundFinished; width: parent.width }
                            SoundRow { kind: "needs"; title: "Needs you"; key: "soundNeedsYou"; value: root.pulse.soundNeedsYou; width: parent.width }
                            SoundRow { kind: "warning"; title: "Warning"; key: "soundWarning"; value: root.pulse.soundWarning; width: parent.width }
                        }

                        FlatStats {
                            width: parent.width
                            items: root.p.inventory ? [
                                [String(root.p.inventory.plugins.length), "Plugins", root.p.inventory.plugins.filter(function(x) { return x.enabled; }).length + " enabled"],
                                [String(root.p.inventory.skills.length + root.p.inventory.plugins.reduce(function(n, x) { return n + x.skills.length; }, 0)), "Skills", root.p.inventory.skills.length + " personal"],
                                [String(root.p.inventory.mcp.length), "MCP servers", root.p.inventory.mcp.filter(function(m) { return m.scope.indexOf("plugin:") === 0; }).length + " from plugins"]] : []
                        }

                        Column {
                            width: parent.width
                            spacing: root.p.sp(10)
                            visible: root.p.inventory !== null && root.p.inventory.plugins.length > 0
                            Section { text: "Plugins" }
                            Repeater {
                                model: root.p.inventory ? root.p.inventory.plugins : []
                                RowLayout {
                                    id: pluginRow
                                    required property var modelData
                                    width: parent.width
                                    spacing: root.p.sp(10)
                                    PulseProjectTile { ui: root.p; Layout.alignment: Qt.AlignTop; name: pluginRow.modelData.name; size: root.p.sp(26); dimmed: !pluginRow.modelData.enabled }
                                    Column {
                                        Layout.fillWidth: true
                                        spacing: root.p.sp(2)
                                        RowLayout {
                                            width: parent.width
                                            spacing: root.p.sp(6)
                                            Text { textFormat: Text.PlainText; text: pluginRow.modelData.name; color: pluginRow.modelData.enabled ? root.p.fg : root.p.dim; font.family: root.p.fontFamily; font.pixelSize: root.p.fBodySmall; font.bold: true }
                                            Text { Layout.fillWidth: true; textFormat: Text.PlainText; text: pluginRow.modelData.enabled ? pluginRow.modelData.market : pluginRow.modelData.market + " \u00b7 disabled"; color: root.p.faint; font.family: root.p.fontFamily; font.pixelSize: root.p.fCaption; elide: Text.ElideRight }
                                            Text { textFormat: Text.PlainText; text: pluginRow.modelData.version; color: root.p.faint; font.family: root.p.fontFamily; font.pixelSize: root.p.fCaption }
                                        }
                                        Text {
                                            width: parent.width
                                            visible: text !== ""
                                            textFormat: Text.PlainText
                                            wrapMode: Text.Wrap
                                            text: [].concat(pluginRow.modelData.skills, pluginRow.modelData.commands.map(function(c) { return "/" + c; }),
                                                pluginRow.modelData.agents.map(function(a) { return "agent:" + a; }),
                                                pluginRow.modelData.mcp.map(function(m) { return "mcp:" + m; })).join("  \u00b7  ")
                                            color: root.p.dim
                                            font.family: root.p.fontFamily
                                            font.pixelSize: root.p.fCaption
                                        }
                                    }
                                }
                            }
                        }

                        Column {
                            width: parent.width
                            spacing: root.p.sp(8)
                            visible: root.p.inventory !== null && root.p.inventory.skills.length > 0
                            Section { text: "Personal skills" }
                            Repeater {
                                model: root.p.inventory ? root.p.inventory.skills : []
                                Column {
                                    id: skillCol
                                    required property var modelData
                                    width: parent.width
                                    spacing: root.p.sp(1)
                                    Text { textFormat: Text.PlainText; text: skillCol.modelData.name; color: root.p.fg; font.family: root.p.fontFamily; font.pixelSize: root.p.fBodySmall; font.bold: true }
                                    Text { width: parent.width; textFormat: Text.PlainText; text: skillCol.modelData.description; color: root.p.dim; font.family: root.p.fontFamily; font.pixelSize: root.p.fCaption; elide: Text.ElideRight }
                                }
                            }
                        }

                        Column {
                            width: parent.width
                            spacing: root.p.sp(6)
                            Section { text: "MCP servers" }
                            Repeater {
                                model: root.p.inventory ? root.p.inventory.mcp : []
                                RowLayout {
                                    id: mcpRow
                                    required property var modelData
                                    width: parent.width
                                    spacing: root.p.sp(8)
                                    Text { textFormat: Text.PlainText; text: "\u{f048b}"; color: mcpRow.modelData.enabled === false ? root.p.faint : root.p.accent; font.family: root.p.fontFamily; font.pixelSize: root.p.fBodySmall }
                                    Text { textFormat: Text.PlainText; text: mcpRow.modelData.name; color: mcpRow.modelData.enabled === false ? root.p.dim : root.p.fg; font.family: root.p.fontFamily; font.pixelSize: root.p.fBodySmall; font.bold: true }
                                    Text { Layout.fillWidth: true; textFormat: Text.PlainText; text: mcpRow.modelData.scope + (mcpRow.modelData.type ? " \u00b7 " + mcpRow.modelData.type : "") + (mcpRow.modelData.enabled === false ? " \u00b7 disabled" : ""); color: root.p.faint; font.family: root.p.fontFamily; font.pixelSize: root.p.fCaption }
                                }
                            }
                            Text {
                                visible: root.p.inventory !== null && root.p.inventory.mcp.length === 0
                                textFormat: Text.PlainText
                                text: "None configured."
                                color: root.p.dim
                                font.family: root.p.fontFamily
                                font.pixelSize: root.p.fCaption
                            }
                        }
                    }
                    Empty { visible: root.p.inventory === null; width: setupScroll.width; height: setupScroll.height; glyph: "\u{f0493}"; message: "Reading your setup\u2026" }
                }
            }

            // ---- footer hint --------------------------------------------------
            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: "1\u20135 tabs" + (root.pulse.providers.length > 1 ? "  \u00b7  [ ] agent" : "")
                    + "  \u00b7  \u2191\u2193 Enter  \u00b7  n new  \u00b7  r refresh  \u00b7  Esc close"
                color: root.p.faint
                font.family: root.p.fontFamily
                font.pixelSize: Math.round(root.p.fCaption * 0.92)
                horizontalAlignment: Text.AlignHCenter
            }
        }
    }

    // ================================================================ PARTS

    component Scroller: Flickable {
        clip: true
        contentHeight: contentItem.childrenRect.height
        boundsBehavior: Flickable.StopAtBounds
    }

    component Section: Text {
        textFormat: Text.PlainText
        color: root.p.dim
        font.family: root.p.fontFamily
        font.pixelSize: Math.round(root.p.fCaption * 0.92)
        font.bold: true
        font.letterSpacing: 1.2
        font.capitalization: Font.AllUppercase
    }

    component Divider: Rectangle {
        Layout.preferredWidth: 1
        Layout.preferredHeight: root.p.sp(30)
        Layout.alignment: Qt.AlignVCenter
        color: root.p.line
    }

    component Empty: Item {
        id: em
        property string glyph: ""
        property string markKind: ""
        property string message: ""
        property string actionLabel: ""
        signal action()
        Column {
            anchors.centerIn: parent
            spacing: root.p.sp(10)
            PulseMark {
                visible: em.markKind !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                kind: em.markKind
                size: Math.round(root.p.fDisplay * 1.2)
                tint: Qt.alpha(root.p.fg, 0.16)
            }
            Text { visible: em.markKind === ""; anchors.horizontalCenter: parent.horizontalCenter; textFormat: Text.PlainText; text: em.glyph; color: Qt.alpha(root.p.fg, 0.16); font.family: root.p.fontFamily; font.pixelSize: Math.round(root.p.fDisplay * 1.2) }
            Text { anchors.horizontalCenter: parent.horizontalCenter; textFormat: Text.PlainText; text: em.message; color: root.p.dim; font.family: root.p.fontFamily; font.pixelSize: root.p.fBody }
            PulseTag { ui: root.p; anchors.horizontalCenter: parent.horizontalCenter; visible: em.actionLabel !== ""; label: em.actionLabel; tint: root.p.accent; clickable: true; onClicked: em.action() }
        }
    }

    component IconButton: Rectangle {
        id: ib
        property string glyph: ""
        property string hint: ""
        property bool spinning: false
        property bool on: false
        property int badge: 0
        signal clicked()
        implicitWidth: root.p.sp(30)
        implicitHeight: root.p.sp(30)
        radius: root.p.radius
        color: ib.on ? Qt.alpha(root.p.accent, 0.14) : ibHover.hovered ? root.p.subtle : "transparent"
        HoverHandler { id: ibHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: ib.clicked() }
        Rectangle {
            visible: ib.badge > 0
            z: 2
            x: parent.width - width + root.p.sp(2)
            y: -root.p.sp(2)
            height: Math.round(root.p.fCaption * 1.2)
            width: Math.max(height, ibBadge.implicitWidth + root.p.sp(6))
            radius: root.p.radius
            color: root.p.accent
            Text { id: ibBadge; anchors.centerIn: parent; textFormat: Text.PlainText; text: ib.badge > 99 ? "99+" : String(ib.badge); color: root.p.onAccent; font.family: root.p.fontFamily; font.pixelSize: Math.round(root.p.fCaption * 0.85); font.bold: true }
        }
        Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: ib.glyph
            color: ib.on ? root.p.accent : ibHover.hovered ? root.p.fg : root.p.dim
            font.family: root.p.fontFamily
            font.pixelSize: root.p.fTitle
            RotationAnimation on rotation { running: ib.spinning && !Theme.reducedMotion; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
        }
        PulseHint { ui: root.p; shown: ibHover.hovered; label: ib.hint; anchors.top: parent.bottom; anchors.topMargin: root.p.sp(4); anchors.right: parent.right }
    }

    component Tab: Item {
        id: t
        property string glyph: ""
        property string label: ""
        property int count: -1
        property int badge: 0
        property bool dot: false
        property bool selected: false
        signal clicked()
        implicitWidth: tRow.implicitWidth + (dot ? root.p.sp(6) : 0)
        implicitHeight: tRow.implicitHeight + root.p.sp(10)
        Rectangle { visible: t.dot; anchors.right: parent.right; y: root.p.sp(1); width: root.p.sp(5); height: width; radius: width / 2; color: root.p.accent }
        HoverHandler { id: tHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: { root.pulse.alertsView = false; t.clicked(); } }
        Row {
            id: tRow
            spacing: root.p.sp(6)
            Text { textFormat: Text.PlainText; text: t.glyph; color: t.selected ? root.p.accent : (tHover.hovered ? root.p.fg : root.p.dim); font.family: root.p.fontFamily; font.pixelSize: root.p.fBodySmall }
            Text { textFormat: Text.PlainText; text: t.label; color: t.selected || tHover.hovered ? root.p.fg : root.p.dim; font.family: root.p.fontFamily; font.pixelSize: root.p.fBodySmall; font.bold: t.selected }
            Text {
                visible: t.count >= 0
                textFormat: Text.PlainText
                text: t.badge > 0 ? t.badge + "/" + t.count : String(t.count)
                color: t.badge > 0 || t.selected ? root.p.accent : root.p.faint
                font.family: root.p.fontFamily
                font.pixelSize: root.p.fCaption
                font.bold: t.badge > 0
                y: Math.round((root.p.fBodySmall - root.p.fCaption) * 0.8)
            }
        }
        Rectangle {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 2
            radius: 1
            color: root.p.accent
            opacity: t.selected && !root.pulse.alertsView ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.animationFast } }
        }
    }

    // Big value over a small caption; the whole thing is a shortcut.
    component HeroStat: Item {
        id: hs
        property string value: ""
        property string caption: ""
        property color tint: root.p.fg
        signal clicked()
        implicitHeight: hsCol.implicitHeight
        implicitWidth: hsCol.implicitWidth
        HoverHandler { id: hsHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: hs.clicked() }
        Column {
            id: hsCol
            anchors.centerIn: parent
            spacing: root.p.sp(1)
            Text { anchors.horizontalCenter: parent.horizontalCenter; textFormat: Text.PlainText; text: hs.value; color: hs.tint; font.family: root.p.fontFamily; font.pixelSize: Math.round(root.p.fTitle * 1.05); font.bold: true }
            Text { anchors.horizontalCenter: parent.horizontalCenter; textFormat: Text.PlainText; text: hs.caption; color: hsHover.hovered ? root.p.fg : root.p.dim; font.family: root.p.fontFamily; font.pixelSize: Math.round(root.p.fCaption * 0.95) }
        }
    }

    // Three flat figures with hairline dividers; no boxes.
    component FlatStats: RowLayout {
        id: fs
        property var items: []
        spacing: 0
        Repeater {
            model: fs.items
            RowLayout {
                id: fsItem
                required property var modelData
                required property int index
                Layout.fillWidth: true
                spacing: 0
                Rectangle { visible: fsItem.index > 0; Layout.preferredWidth: 1; Layout.preferredHeight: root.p.sp(40); color: root.p.line }
                Column {
                    Layout.fillWidth: true
                    spacing: root.p.sp(1)
                    Text { anchors.horizontalCenter: parent.horizontalCenter; textFormat: Text.PlainText; text: fsItem.modelData[0]; color: root.p.fg; font.family: root.p.fontFamily; font.pixelSize: Math.round(root.p.fTitle * 1.15); font.bold: true }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; textFormat: Text.PlainText; text: fsItem.modelData[1]; color: root.p.dim; font.family: root.p.fontFamily; font.pixelSize: root.p.fCaption }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; visible: fsItem.modelData[2] !== ""; textFormat: Text.PlainText; text: fsItem.modelData[2]; color: root.p.faint; font.family: root.p.fontFamily; font.pixelSize: Math.round(root.p.fCaption * 0.9) }
                }
            }
        }
    }

    // Session ring: track, a gauge-coloured arc that sweeps to its value, % inside.
    component Ring: Item {
        id: rg
        // used: the limit's used percentage; the ring shows used or what is left.
        property real used: 0
        readonly property real pct: root.pulse.shownPct(used)
        property bool known: false
        property string caption: ""
        property real shown: 0
        signal clicked()
        onPctChanged: shown = pct
        Component.onCompleted: shown = pct
        Behavior on shown { NumberAnimation { duration: Theme.reducedMotion ? 0 : 700; easing.type: Easing.OutCubic } }
        onShownChanged: arc.requestPaint()
        readonly property color tone: root.p.gauge(used)
        onToneChanged: arc.requestPaint()
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: rg.clicked() }
        Canvas {
            id: arc
            anchors.fill: parent
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const lw = Math.max(3, width * 0.085);
                const r = Math.min(width, height) / 2 - lw / 2 - 1;
                const cx = width / 2;
                const cy = height / 2;
                ctx.lineWidth = lw;
                ctx.lineCap = "round";
                ctx.strokeStyle = Qt.rgba(root.p.fg.r, root.p.fg.g, root.p.fg.b, 0.1);
                ctx.beginPath(); ctx.arc(cx, cy, r, 0, Math.PI * 2); ctx.stroke();
                if (!rg.known || rg.shown <= 0) return;
                ctx.strokeStyle = rg.tone;
                ctx.beginPath();
                ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * Math.min(1, rg.shown / 100));
                ctx.stroke();
            }
        }
        Column {
            anchors.centerIn: parent
            spacing: -root.p.sp(2)
            Text { anchors.horizontalCenter: parent.horizontalCenter; textFormat: Text.PlainText; text: rg.known ? Math.round(rg.shown) + "%" : "\u2013"; color: rg.known ? rg.tone : root.p.dim; font.family: root.p.fontFamily; font.pixelSize: Math.round(root.p.fBody * 1.05); font.bold: true }
            Text { anchors.horizontalCenter: parent.horizontalCenter; textFormat: Text.PlainText; text: rg.caption; color: root.p.dim; font.family: root.p.fontFamily; font.pixelSize: Math.round(root.p.fCaption * 0.8) }
        }
    }

    // Activity over the last 30 minutes, filled under the line.
    component Spark: Canvas {
        id: spk
        property var buckets: []
        property color tint: root.p.accent
        onBucketsChanged: requestPaint()
        onTintChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const pts = Model.sparkPoints(buckets);
            if (pts.length < 2) return;
            const h = height - 2;
            const w = width;
            ctx.beginPath();
            ctx.moveTo(0, height);
            for (let i = 0; i < pts.length; i++) ctx.lineTo(pts[i].x * w, 1 + h - pts[i].y * h);
            ctx.lineTo(w, height);
            ctx.closePath();
            ctx.fillStyle = Qt.rgba(tint.r, tint.g, tint.b, 0.18);
            ctx.fill();
            ctx.beginPath();
            for (let j = 0; j < pts.length; j++) {
                const x = pts[j].x * w;
                const y = 1 + h - pts[j].y * h;
                if (j === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
            }
            ctx.lineWidth = 1.4;
            ctx.strokeStyle = tint;
            ctx.stroke();
        }
    }

    component BarLine: Column {
        id: bl
        property string label: ""
        property string value: ""
        property real ratio: 0
        property color tint: root.p.accent
        spacing: root.p.sp(4)
        RowLayout {
            width: parent.width
            Text { Layout.fillWidth: true; textFormat: Text.PlainText; text: bl.label; color: root.p.fg; font.family: root.p.fontFamily; font.pixelSize: root.p.fBodySmall; elide: Text.ElideRight }
            Text { textFormat: Text.PlainText; text: bl.value; color: root.p.dim; font.family: root.p.fontFamily; font.pixelSize: root.p.fCaption }
        }
        PulseThin { ui: root.p; width: parent.width; ratio: bl.ratio; tint: bl.tint }
    }

    // One plan limit: big %, countdown, a thermometer bar with an even-pace marker.
    component LimitMeter: Column {
        id: lm
        property var w: ({})
        readonly property var pc: Model.pace(w, root.pulse.now)
        // The recent burn rate from saved readings; null until there are enough.
        readonly property var f: Model.forecast(((root.p.usage.history || {})[w.id]) || [], w, root.pulse.now)
        readonly property string runsOut: f
            ? (f.beforeReset ? "at this rate: 100% " + (f.hitsAt - root.pulse.now < 86400 && new Date(f.hitsAt * 1000).getDate() === new Date(root.pulse.now * 1000).getDate()
                ? Qt.formatDateTime(new Date(f.hitsAt * 1000), "HH:mm")
                : Qt.formatDateTime(new Date(f.hitsAt * 1000), "ddd HH:mm")) : "")
            : (pc.runsOutBeforeReset ? "runs out in " + Model.duration(pc.runsOutIn) : "")
        readonly property color c: root.p.gauge(w.pct)
        readonly property string scope: String(w.id || "").indexOf("model:") === 0 ? String(w.id).slice(6) : ""
        spacing: root.p.sp(7)
        RowLayout {
            width: parent.width
            spacing: root.p.sp(8)
            Text { textFormat: Text.PlainText; text: lm.scope ? "Weekly" : (lm.w.label || ""); color: root.p.fg; font.family: root.p.fontFamily; font.pixelSize: root.p.fBody; font.bold: true }
            PulseModelTag { ui: root.p; visible: lm.scope !== ""; model: lm.scope }
            Text {
                textFormat: Text.PlainText
                text: lm.w.windowSec === 18000 ? "5-hour window" : lm.w.windowSec === 604800 ? "7-day window"
                    : Model.duration(lm.w.windowSec || 0) + " window"
                color: root.p.faint
                font.family: root.p.fontFamily
                font.pixelSize: root.p.fCaption
            }
            Item { Layout.fillWidth: true }
            Text { textFormat: Text.PlainText; text: root.pulse.pctText(lm.w.pct || 0); color: lm.c; font.family: root.p.fontFamily; font.pixelSize: Math.round(root.p.fTitle * 1.1); font.bold: true }
            Text { Layout.alignment: Qt.AlignBaseline; textFormat: Text.PlainText; text: root.pulse.showRemaining ? "left" : "used"; color: root.p.faint; font.family: root.p.fontFamily; font.pixelSize: root.p.fCaption }
        }
        Item {
            width: parent.width
            height: root.p.sp(8)
            Rectangle {
                visible: root.pulse.showRemaining
                anchors.fill: parent
                radius: root.p.radius
                color: root.p.line
            }
            Rectangle {
                visible: !root.pulse.showRemaining
                anchors.fill: parent
                radius: root.p.radius
                opacity: 0.16
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: root.p.pal.green }
                    GradientStop { position: 0.5; color: root.p.pal.yellow }
                    GradientStop { position: 0.75; color: root.p.pal.orange }
                    GradientStop { position: 0.9; color: root.p.pal.red }
                }
            }
            // What is left: one bar in the gauge colour of what is used.
            Rectangle {
                visible: root.pulse.showRemaining
                width: parent.width * root.pulse.shownPct(lm.w.pct || 0) / 100
                height: parent.height
                radius: root.p.radius
                color: lm.c
                Behavior on width { NumberAnimation { duration: Theme.reducedMotion ? 0 : 600; easing.type: Easing.OutCubic } }
            }
            Item {
                visible: !root.pulse.showRemaining
                width: parent.width * Math.max(0, Math.min(1, (lm.w.pct || 0) / 100))
                height: parent.height
                clip: true
                Behavior on width { NumberAnimation { duration: Theme.reducedMotion ? 0 : 600; easing.type: Easing.OutCubic } }
                Rectangle {
                    width: lm.width
                    height: parent.height
                    radius: root.p.radius
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: root.p.pal.green }
                        GradientStop { position: 0.5; color: root.p.pal.yellow }
                        GradientStop { position: 0.75; color: root.p.pal.orange }
                        GradientStop { position: 0.9; color: root.p.pal.red }
                    }
                }
            }
            Rectangle {
                visible: lm.pc.state !== "unknown"
                // An even burn rate: used so far, or left so far.
                x: parent.width * (root.pulse.showRemaining ? 100 - lm.pc.elapsed : lm.pc.elapsed) / 100 - width / 2
                y: -root.p.sp(3)
                width: 2
                height: parent.height + root.p.sp(6)
                radius: 1
                color: root.p.fg
                opacity: 0.85
            }
        }
        RowLayout {
            width: parent.width
            Text {
                textFormat: Text.PlainText
                text: lm.pc.state === "unknown" ? "" : lm.pc.arrow + " " + (lm.pc.state === "on" ? "on pace"
                    : Math.abs(lm.pc.delta) + " pts " + (lm.pc.delta > 0 ? "ahead" : "under"))
                    + (lm.runsOut ? "  \u00b7  " + lm.runsOut : "")
                color: lm.pc.state === "hot" ? root.p.urgentColor : lm.pc.state === "ahead" ? root.p.pal.yellow : root.p.dim
                font.family: root.p.fontFamily
                font.pixelSize: root.p.fCaption
            }
            Item { Layout.fillWidth: true }
            Text {
                textFormat: Text.PlainText
                text: lm.w.resetsAt ? "resets in " + Model.duration(lm.w.resetsAt - root.pulse.now) : ""
                color: root.p.dim
                font.family: root.p.fontFamily
                font.pixelSize: root.p.fCaption
            }
        }
        Text {
            readonly property var a: Model.dailyAllowance(lm.w, root.pulse.now)
            visible: a !== null
            width: parent.width
            textFormat: Text.PlainText
            text: a ? "\u2248" + (a.perDay < 1 ? "<1" : Math.floor(a.perDay)) + "% a day keeps you within this limit" : ""
            color: root.p.dim
            font.family: root.p.fontFamily
            font.pixelSize: root.p.fCaption
            elide: Text.ElideRight
        }
    }

    // Folders to start a session in: pinned first. Left click picks, right click pins.
    component FolderStrip: Flickable {
        id: fstrip
        property string chosen: ""
        property bool withHome: false
        signal picked(string cwd)
        readonly property var items: withHome
            ? [{ cwd: root.pulse.home, project: "~", pinned: root.pulse.isPinned(root.pulse.home) }].concat(root.p.folders.filter(function(f) { return f.cwd !== root.pulse.home; }))
            : root.p.folders
        height: fsRow.implicitHeight
        contentWidth: fsRow.implicitWidth
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: function(event) {
                const d = event.angleDelta.x !== 0 ? event.angleDelta.x : event.angleDelta.y;
                fstrip.contentX = Math.max(0, Math.min(Math.max(0, fstrip.contentWidth - fstrip.width), fstrip.contentX - d * 0.6));
            }
        }
        Row {
            id: fsRow
            spacing: root.p.sp(4)
            Repeater {
                model: fstrip.items.slice(0, 16)
                Rectangle {
                    id: folder
                    required property var modelData
                    readonly property bool isChosen: fstrip.chosen === modelData.cwd
                    implicitWidth: fRow.implicitWidth + root.p.sp(14)
                    implicitHeight: fRow.implicitHeight + root.p.sp(10)
                    radius: root.p.radius
                    color: isChosen ? Qt.alpha(root.p.accent, 0.12) : (fHover.hovered ? root.p.subtle : "transparent")
                    border.width: 1
                    border.color: isChosen ? root.p.accent : fHover.hovered ? Qt.alpha(root.p.projectColor(modelData.project), 0.6) : root.p.line
                    HoverHandler { id: fHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { acceptedButtons: Qt.LeftButton; onTapped: fstrip.picked(folder.modelData.cwd) }
                    TapHandler { acceptedButtons: Qt.RightButton; onTapped: root.pulse.togglePin(folder.modelData.cwd) }
                    Row {
                        id: fRow
                        anchors.centerIn: parent
                        spacing: root.p.sp(7)
                        PulseProjectTile { ui: root.p; name: folder.modelData.project; size: root.p.sp(20) }
                        Text { anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText; text: folder.modelData.project; color: root.p.fg; font.family: root.p.fontFamily; font.pixelSize: root.p.fCaption }
                        Text {
                            visible: !!folder.modelData.pinned
                            anchors.verticalCenter: parent.verticalCenter
                            textFormat: Text.PlainText
                            text: "\u{f0403}"
                            color: root.p.accent
                            font.family: root.p.fontFamily
                            font.pixelSize: Math.round(root.p.fCaption * 0.9)
                        }
                    }
                }
            }
        }
    }

    // A background job (claude --bg / scheduled runs).
    component JobRow: Rectangle {
        id: jr
        property var j: ({})
        readonly property string st: String(j.state || "")
        readonly property color tint: /blocked|failed|error/.test(st) ? root.p.urgentColor
            : /done|completed|finished/.test(st) ? root.p.pal.green : root.p.accent
        implicitHeight: jrBody.implicitHeight + root.p.sp(16)
        radius: root.p.radius
        color: jrHover.hovered ? root.p.subtle : "transparent"
        HoverHandler { id: jrHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: root.pulse.resume(root.p, { sessionId: jr.j.sessionId, cwd: jr.j.cwd }) }
        RowLayout {
            id: jrBody
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: root.p.sp(10)
            anchors.rightMargin: root.p.sp(10)
            spacing: root.p.sp(10)
            PulseProjectTile { ui: root.p; Layout.alignment: Qt.AlignTop; name: jr.j.project || ""; size: root.p.sp(28) }
            Column {
                Layout.fillWidth: true
                spacing: root.p.sp(3)
                RowLayout {
                    width: parent.width
                    spacing: root.p.sp(8)
                    Text { Layout.fillWidth: true; textFormat: Text.PlainText; text: jr.j.name || ""; color: root.p.fg; font.family: root.p.fontFamily; font.pixelSize: root.p.fBodySmall; font.bold: true; elide: Text.ElideRight }
                    PulseTag { ui: root.p; label: jr.st; tint: jr.tint }
                }
                Text {
                    width: parent.width
                    visible: text !== ""
                    textFormat: Text.PlainText
                    text: jr.j.needs || jr.j.detail || jr.j.intent || ""
                    color: /blocked|failed|error/.test(jr.st) ? root.p.urgentColor : root.p.dim
                    font.family: root.p.fontFamily
                    font.pixelSize: root.p.fCaption
                    elide: Text.ElideRight
                }
                Text {
                    textFormat: Text.PlainText
                    text: (jr.j.project || "") + "  \u00b7  " + Model.tokens(jr.j.tokens) + " tok  \u00b7  updated " + Model.ago(jr.j.updatedAt, root.pulse.now) + (jrHover.hovered ? "  \u00b7  click to resume" : "")
                    color: root.p.faint
                    font.family: root.p.fontFamily
                    font.pixelSize: Math.round(root.p.fCaption * 0.92)
                }
            }
        }
    }

    // One health check: a status glyph, a label, a detail, an optional action.
    component HealthLine: RowLayout {
        id: hl
        property string glyph: ""
        property string level: "ok"     // ok / warn / bad / off
        property string label: ""
        property string detail: ""
        property string actionLabel: ""
        signal action()
        width: parent ? parent.width : 0
        spacing: root.p.sp(10)
        readonly property color tint: level === "bad" ? root.p.urgentColor : level === "warn" ? root.p.accent : level === "off" ? root.p.faint : root.p.pal.green
        Rectangle {
            Layout.preferredWidth: root.p.sp(26)
            Layout.preferredHeight: root.p.sp(26)
            radius: root.p.radius
            color: Qt.alpha(hl.tint, 0.14)
            Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: hl.glyph; color: hl.tint; font.family: root.p.fontFamily; font.pixelSize: root.p.fBodySmall }
        }
        Column {
            Layout.fillWidth: true
            spacing: root.p.sp(1)
            Text { textFormat: Text.PlainText; text: hl.label; color: root.p.fg; font.family: root.p.fontFamily; font.pixelSize: root.p.fBodySmall; font.bold: true }
            Text { width: parent.width; visible: hl.detail !== ""; textFormat: Text.PlainText; text: hl.detail; color: hl.level === "bad" || hl.level === "warn" ? hl.tint : root.p.dim; font.family: root.p.fontFamily; font.pixelSize: root.p.fCaption; elide: Text.ElideRight }
        }
        PulseTag { ui: root.p; visible: hl.actionLabel !== ""; label: hl.actionLabel; tint: root.p.accent; clickable: true; onClicked: hl.action() }
    }

    // One event's sound: current choice with a play button, and a picker below.
    component SoundRow: Column {
        id: sw
        property string kind: "finished"
        property string title: ""
        property string key: ""
        property string value: "pulse"
        readonly property bool opened: root.pulse.soundPicker === kind
        spacing: root.p.sp(6)
        Rectangle {
            width: parent.width
            implicitHeight: swRow.implicitHeight + root.p.sp(12)
            radius: root.p.radius
            color: swHover.hovered || sw.opened ? root.p.subtle : "transparent"
            HoverHandler { id: swHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: root.pulse.soundPicker = sw.opened ? "" : sw.kind }
            RowLayout {
                id: swRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: root.p.sp(8)
                anchors.rightMargin: root.p.sp(8)
                spacing: root.p.sp(10)
                Text { textFormat: Text.PlainText; text: sw.title; color: root.p.fg; font.family: root.p.fontFamily; font.pixelSize: root.p.fBodySmall; font.bold: true; Layout.preferredWidth: root.p.sp(130) }
                Text { Layout.fillWidth: true; textFormat: Text.PlainText; text: root.pulse.soundLabel(sw.value); color: root.p.accent; font.family: root.p.fontFamily; font.pixelSize: root.p.fCaption; elide: Text.ElideRight }
                PulseRowAction { ui: root.p; glyph: "\u{f040a}"; hint: "Play"; onClicked: root.pulse.previewSound(sw.value, sw.kind) }
                Text { textFormat: Text.PlainText; text: sw.opened ? "\u{f0143}" : "\u{f0140}"; color: root.p.dim; font.family: root.p.fontFamily; font.pixelSize: root.p.fBodySmall }
            }
        }
        Flow {
            width: parent.width
            visible: sw.opened
            spacing: root.p.sp(4)
            leftPadding: root.p.sp(8)
            Repeater {
                model: root.pulse.ownSounds.map(function(o) { return o[0]; }).concat(root.pulse.systemSounds).concat(["none"])
                Rectangle {
                    id: opt
                    required property var modelData
                    readonly property bool chosen: sw.value === modelData || (sw.value === "claude" && modelData === "pulse")
                    readonly property bool own: String(modelData).indexOf("pulse") === 0
                    implicitWidth: optRow.implicitWidth + root.p.sp(14)
                    implicitHeight: optRow.implicitHeight + root.p.sp(8)
                    radius: root.p.radius
                    color: chosen ? Qt.alpha(root.p.accent, 0.14) : optHover.hovered ? root.p.subtle : "transparent"
                    border.width: 1
                    border.color: chosen ? root.p.accent : root.p.line
                    HoverHandler { id: optHover; cursorShape: Qt.PointingHandCursor }
                    // Click: hear it and choose it.
                    TapHandler { onTapped: { root.pulse.previewSound(opt.modelData, sw.kind); root.pulse.setSetting(sw.key, opt.modelData); } }
                    Row {
                        id: optRow
                        anchors.centerIn: parent
                        spacing: root.p.sp(5)
                        Text { anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText; text: opt.modelData === "none" ? "\u{f075f}" : (opt.chosen ? "\u{f012c}" : "\u{f040a}"); color: opt.chosen || opt.own ? root.p.accent : root.p.dim; font.family: root.p.fontFamily; font.pixelSize: Math.round(root.p.fCaption * 0.9) }
                        Text { anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText; text: root.pulse.soundLabel(opt.modelData); color: root.p.fg; font.family: root.p.fontFamily; font.pixelSize: root.p.fCaption; font.bold: opt.own }
                    }
                }
            }
        }
    }

    // One entry in the alert log.
    component AlertRow: Rectangle {
        id: ar
        property var e: ({})
        readonly property var ep: root.pulse.providerById(e.provider)
        readonly property color tone: ep.toneColor(e.tone)
        implicitHeight: arBody.implicitHeight + root.p.sp(14)
        radius: root.p.radius
        color: arHover.hovered ? root.p.subtle : "transparent"
        HoverHandler { id: arHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: root.pulse.actOn(ar.e) }
        Rectangle { x: 0; anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.topMargin: root.p.sp(8); anchors.bottomMargin: root.p.sp(8); width: root.p.sp(3); radius: 1; color: ar.tone }
        RowLayout {
            id: arBody
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: root.p.sp(12)
            anchors.rightMargin: root.p.sp(10)
            spacing: root.p.sp(10)
            PulseProjectTile { ui: ar.ep; Layout.alignment: Qt.AlignTop; name: ar.e.project || "?"; size: root.p.sp(26) }
            Column {
                Layout.fillWidth: true
                spacing: root.p.sp(2)
                RowLayout {
                    width: parent.width
                    spacing: root.p.sp(6)
                    PulseMark { kind: ar.e.provider || "claude"; size: root.p.fCaption; tint: ar.tone }
                    Text { textFormat: Text.PlainText; text: ar.e.title || ar.e.headline || ""; color: ar.tone; font.family: root.p.fontFamily; font.pixelSize: root.p.fBodySmall; font.bold: true }
                    Text { Layout.fillWidth: true; textFormat: Text.PlainText; text: ar.e.project ? "\u00b7  " + ar.e.project : ""; color: root.p.fg; font.family: root.p.fontFamily; font.pixelSize: root.p.fBodySmall; elide: Text.ElideRight }
                    Text { textFormat: Text.PlainText; text: Model.ago(ar.e.ts, root.pulse.now); color: root.p.faint; font.family: root.p.fontFamily; font.pixelSize: root.p.fCaption }
                }
                Text { width: parent.width; visible: (ar.e.body || "") !== ""; textFormat: Text.PlainText; text: ar.e.body || ""; color: root.p.dim; font.family: root.p.fontFamily; font.pixelSize: root.p.fCaption; elide: Text.ElideRight }
            }
        }
    }

    // One live session.
    component SessionRow: Rectangle {
        id: sr
        property var s: ({})
        property int rowIndex: 0
        readonly property bool isWaiting: s.status === "waiting"
        readonly property bool blocked: isWaiting && !!s.approval
        readonly property color stateTint: blocked ? root.p.urgentColor : root.p.accent
        readonly property var modeTag: Model.modeInfo(s.mode)
        readonly property bool ctxHot: ctxRatio * 100 >= root.pulse.contextWarnPct
        readonly property bool sel: root.pulse.selected === rowIndex && root.pulse.tab === 0
        readonly property bool open: srHover.hovered || sel
        readonly property real ctxRatio: Math.min(1, (s.context || 0) / Model.contextLimit(s.model, s.contextMax))
        readonly property var sub: s.sub || ({ running: 0, done: 0, tokens: 0, cost: 0, active: [] })
        readonly property color tone: root.p.projectColor(s.project)
        implicitHeight: srBody.implicitHeight + root.p.sp(20)
        radius: root.p.radius
        color: open ? root.p.subtle : "transparent"
        border.width: sel ? 1 : 0
        border.color: Qt.alpha(root.p.accent, 0.45)
        Behavior on color { ColorAnimation { duration: Theme.animationFast } }
        HoverHandler { id: srHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: root.pulse.focusSession(sr.s) }

        // Waiting for you: an accent edge; red while blocked on an approval.
        Rectangle {
            visible: sr.isWaiting
            x: 0
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.topMargin: root.p.sp(10)
            anchors.bottomMargin: root.p.sp(10)
            width: root.p.sp(3)
            radius: width / 2
            color: sr.stateTint
        }

        RowLayout {
            id: srBody
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: root.p.sp(10)
            anchors.rightMargin: root.p.sp(10)
            anchors.topMargin: root.p.sp(10)
            spacing: root.p.sp(12)

            PulseProjectTile { ui: root.p; Layout.alignment: Qt.AlignTop; name: sr.s.project || "" }

            Column {
                Layout.fillWidth: true
                spacing: root.p.sp(5)

                // project, then the status (or actions on hover)
                Item {
                    width: parent.width
                    height: Math.max(nameText.implicitHeight, root.p.sp(22))
                    Text {
                        id: nameText
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - (sr.open ? actions.width : statusRow.implicitWidth) - root.p.sp(8)
                        textFormat: Text.PlainText
                        text: sr.s.project || ""
                        color: root.p.fg
                        font.family: root.p.fontFamily
                        font.pixelSize: root.p.fBody
                        font.bold: true
                        elide: Text.ElideRight
                    }
                    Row {
                        id: statusRow
                        visible: !sr.open
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: root.p.sp(5)
                        Text {
                            textFormat: Text.PlainText
                            text: sr.blocked ? "\u{f0026}" : sr.isWaiting ? "\u{f0e1e}" : "\u{f0772}"
                            color: sr.isWaiting ? sr.stateTint : root.p.dim
                            font.family: root.p.fontFamily
                            font.pixelSize: root.p.fCaption
                            RotationAnimation on rotation { running: !sr.isWaiting && !Theme.reducedMotion; from: 0; to: 360; duration: 1400; loops: Animation.Infinite }
                        }
                        Text {
                            textFormat: Text.PlainText
                            text: sr.blocked ? Model.waitLabel(sr.s).replace(/ \u00b7 .*/, "") + " \u00b7 " + Model.duration(root.pulse.now - sr.s.since)
                                : (sr.isWaiting ? "waiting " : "working ") + Model.duration(root.pulse.now - sr.s.since)
                            color: sr.isWaiting ? sr.stateTint : root.p.dim
                            font.family: root.p.fontFamily
                            font.pixelSize: root.p.fCaption
                            font.bold: sr.isWaiting
                        }
                    }
                    Row {
                        id: actions
                        visible: sr.open
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: root.p.sp(2)
                        PulseRowAction { ui: root.p; glyph: "\u{f018f}"; hint: "Copy session ID"; done: root.pulse.copiedId === sr.s.sessionId; onClicked: root.pulse.copyText(sr.s.sessionId) }
                        PulseRowAction { ui: root.p; glyph: "\u{f0770}"; hint: "Open folder"; onClicked: root.pulse.openFolder(sr.s.cwd) }
                        PulseRowAction { ui: root.p; glyph: "\u{f0a1e}"; hint: "Open in editor"; onClicked: root.pulse.openEditor(sr.s.cwd) }
                        PulseRowAction { ui: root.p; glyph: root.pulse.isPinned(sr.s.cwd) ? "\u{f0403}" : "\u{f0931}"; hint: root.pulse.isPinned(sr.s.cwd) ? "Unpin project" : "Pin project"; onClicked: root.pulse.togglePin(sr.s.cwd) }
                        PulseRowAction { ui: root.p; glyph: "\u{f0415}"; hint: "New session here"; onClicked: root.pulse.openLauncher(sr.s.cwd) }
                        PulseRowAction { ui: root.p; glyph: "\u{f0b2a}"; hint: "Go to terminal"; onClicked: root.pulse.focusSession(sr.s) }
                    }
                }

                Text {
                    width: parent.width
                    visible: text !== ""
                    textFormat: Text.PlainText
                    text: sr.s.title || sr.s.name || ""
                    color: Qt.alpha(root.p.fg, 0.82)
                    font.family: root.p.fontFamily
                    font.pixelSize: root.p.fBodySmall
                    elide: Text.ElideRight
                }

                // What it is doing now, or what it is waiting on you for.
                Rectangle {
                    width: parent.width
                    visible: !!sr.s.doing || sr.blocked
                    implicitHeight: doingRow.implicitHeight + (sr.blocked ? root.p.sp(8) : 0)
                    radius: root.p.radius
                    color: sr.blocked ? Qt.alpha(root.p.urgentColor, 0.12) : "transparent"
                    Row {
                        id: doingRow
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: sr.blocked ? root.p.sp(8) : 0
                        spacing: root.p.sp(6)
                        readonly property var call: sr.blocked ? sr.s.approval : sr.s.doing
                        Text {
                            textFormat: Text.PlainText
                            text: Model.toolGlyph(doingRow.call ? doingRow.call.tool : "")
                            color: sr.blocked ? root.p.urgentColor : Qt.alpha(root.p.accent, 0.9)
                            font.family: root.p.fontFamily
                            font.pixelSize: root.p.fCaption
                        }
                        Text {
                            width: parent.width - root.p.sp(30)
                            textFormat: Text.PlainText
                            text: sr.blocked ? (doingRow.call && doingRow.call.detail
                                    ? (doingRow.call.tool ? doingRow.call.tool.replace(/^mcp__/, "") + ":  " : "") + doingRow.call.detail
                                    : "Answer in the terminal  \u00b7  click to jump there")
                                : Model.doingLabel(doingRow.call)
                            color: sr.blocked ? root.p.urgentColor : root.p.dim
                            font.family: root.p.fontFamily
                            font.pixelSize: root.p.fCaption
                            font.bold: sr.blocked
                            elide: Text.ElideRight
                        }
                    }
                }

                // model, mode, branch, tokens, cost
                Flow {
                    width: parent.width
                    spacing: root.p.sp(10)
                    Repeater {
                        model: sr.s.models && sr.s.models.length ? sr.s.models : (sr.s.modelName ? [sr.s.modelName] : [])
                        PulseModelTag { required property var modelData; ui: root.p; model: modelData }
                    }
                    PulseTag {
                        ui: root.p
                        visible: sr.modeTag.label !== ""
                        label: sr.modeTag.label
                        tint: sr.modeTag.level === "danger" ? root.p.urgentColor : sr.modeTag.level === "warn" ? root.p.pal.yellow : root.p.pal.blue
                    }
                    PulseMeta { ui: root.p; visible: (sr.s.branch || "") !== ""; glyph: "\u{e725}"; text: sr.s.branch || "" }
                    PulseMeta { ui: root.p; visible: !!sr.s.outdated; glyph: "\u{f0026}"; text: "old version " + (sr.s.version || "") }
                    PulseMeta { ui: root.p; glyph: "\u{f0bef}"; text: Model.tokens((sr.s.tokens || 0) + sr.sub.tokens) }
                    PulseMeta { ui: root.p; visible: root.p.showCost; glyph: "\u{f01c1}"; text: Model.cost((sr.s.cost || 0) + sr.sub.cost).replace("$", "") }
                    PulseMeta { ui: root.p; visible: sr.open; glyph: "\u{f0369}"; text: (sr.s.turns || 0) + " replies" }
                }

                // context and activity
                RowLayout {
                    width: parent.width
                    spacing: root.p.sp(12)
                    Column {
                        Layout.fillWidth: true
                        spacing: root.p.sp(3)
                        PulseThin { ui: root.p; width: parent.width; height: root.p.sp(3); ratio: sr.ctxRatio; tint: sr.ctxHot ? root.p.urgentColor : root.p.gauge(sr.ctxRatio * 100) }
                        Text {
                            textFormat: Text.PlainText
                            text: "context " + Math.round(sr.ctxRatio * 100) + "%  \u00b7  " + Model.tokens(sr.s.context) + (sr.ctxHot ? "  \u00b7  time to /compact" : "")
                            color: sr.ctxHot ? root.p.urgentColor : root.p.faint
                            font.family: root.p.fontFamily
                            font.pixelSize: Math.round(root.p.fCaption * 0.9)
                            font.bold: sr.ctxHot
                        }
                    }
                    Column {
                        spacing: root.p.sp(3)
                        Spark { width: root.p.sp(96); height: root.p.sp(18); buckets: sr.s.spark || []; tint: sr.tone }
                        Text {
                            anchors.right: parent.right
                            textFormat: Text.PlainText
                            text: (sr.s.rate ? Model.tokens(sr.s.rate) : "0") + " tok/min"
                            color: root.p.faint
                            font.family: root.p.fontFamily
                            font.pixelSize: Math.round(root.p.fCaption * 0.9)
                        }
                    }
                }

                // Subagents.
                Column {
                    width: parent.width
                    spacing: root.p.sp(2)
                    visible: sr.sub.running + sr.sub.done > 0 || sr.s.agentCalls > 0
                    Text {
                        textFormat: Text.PlainText
                        text: "\u{f0645}  " + (sr.sub.running > 0 ? sr.sub.running + " subagent" + (sr.sub.running > 1 ? "s" : "") + " running" : "subagents idle")
                            + (sr.sub.done ? "  \u00b7  " + sr.sub.done + " done" : "")
                            + (sr.sub.tokens ? "  \u00b7  " + Model.tokens(sr.sub.tokens) + (root.p.showCost ? "  " + Model.cost(sr.sub.cost) : "") : "")
                        color: sr.sub.running > 0 ? root.p.accent : root.p.dim
                        font.family: root.p.fontFamily
                        font.pixelSize: root.p.fCaption
                        font.bold: sr.sub.running > 0
                    }
                    Repeater {
                        model: sr.sub.active || []
                        Text {
                            required property var modelData
                            width: parent.width
                            leftPadding: root.p.sp(18)
                            textFormat: Text.PlainText
                            text: modelData.type + " \u00b7 " + modelData.desc
                            color: root.p.dim
                            font.family: root.p.fontFamily
                            font.pixelSize: root.p.fCaption
                            elide: Text.ElideRight
                        }
                    }
                }

                Text {
                    width: parent.width
                    visible: sr.open && (sr.s.prompt || "") !== ""
                    textFormat: Text.PlainText
                    text: "\u{f0b7a}  " + (sr.s.prompt || "")
                    color: root.p.dim
                    font.family: root.p.fontFamily
                    font.pixelSize: root.p.fCaption
                    wrapMode: Text.Wrap
                    maximumLineCount: 4
                    elide: Text.ElideRight
                }
            }
        }
    }

    component ProjectRow: RowLayout {
        id: prow
        property var pr: ({})
        readonly property real share: root.p.stats && root.p.stats.week.tokens ? pr.tokens / root.p.stats.week.tokens : 0
        spacing: root.p.sp(10)
        PulseProjectTile { ui: root.p; Layout.alignment: Qt.AlignTop; name: prow.pr.project || ""; size: root.p.sp(28) }
        Column {
            Layout.fillWidth: true
            spacing: root.p.sp(4)
            RowLayout {
                width: parent.width
                spacing: root.p.sp(8)
                Text { Layout.fillWidth: true; textFormat: Text.PlainText; text: prow.pr.project || ""; color: root.p.fg; font.family: root.p.fontFamily; font.pixelSize: root.p.fBodySmall; font.bold: true; elide: Text.ElideRight }
                Text { textFormat: Text.PlainText; text: root.p.showCost ? Model.cost(prow.pr.cost) : Model.tokens(prow.pr.tokens); color: root.p.fg; font.family: root.p.fontFamily; font.pixelSize: root.p.fBodySmall; font.bold: true }
            }
            PulseThin { ui: root.p; width: parent.width; ratio: prow.share; tint: root.p.projectColor(prow.pr.project) }
            Row {
                spacing: root.p.sp(8)
                Repeater { model: prow.pr.models || []; PulseModelTag { required property var modelData; ui: root.p; model: modelData } }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: prow.pr.sessions + (prow.pr.sessions === 1 ? " session" : " sessions") + "  \u00b7  " + Model.tokens(prow.pr.tokens) + " tok"
                        + (prow.pr.subTokens ? "  \u00b7  subagents " + Math.round(100 * prow.pr.subTokens / Math.max(1, prow.pr.tokens)) + "%" : "")
                    color: root.p.faint
                    font.family: root.p.fontFamily
                    font.pixelSize: Math.round(root.p.fCaption * 0.92)
                }
            }
        }
    }

    component HistoryRow: Rectangle {
        id: hr
        property var r: ({})
        property int rowIndex: 0
        readonly property bool sel: root.pulse.selected === rowIndex && root.pulse.tab === 3
        readonly property bool open: hrHover.hovered || sel
        implicitHeight: hrBody.implicitHeight + root.p.sp(16)
        radius: root.p.radius
        color: open ? root.p.subtle : "transparent"
        border.width: sel ? 1 : 0
        border.color: Qt.alpha(root.p.accent, 0.45)
        Behavior on color { ColorAnimation { duration: Theme.animationFast } }
        HoverHandler { id: hrHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: root.pulse.resume(root.p, hr.r) }
        RowLayout {
            id: hrBody
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: root.p.sp(10)
            anchors.rightMargin: root.p.sp(10)
            spacing: root.p.sp(10)
            PulseProjectTile { ui: root.p; Layout.alignment: Qt.AlignTop; name: hr.r.project || ""; size: root.p.sp(28) }
            Column {
                Layout.fillWidth: true
                spacing: root.p.sp(3)
                Item {
                    width: parent.width
                    height: Math.max(hTitle.implicitHeight, root.p.sp(22))
                    Text {
                        id: hTitle
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - (hr.open ? hActions.width : hAgo.implicitWidth) - root.p.sp(8)
                        textFormat: Text.PlainText
                        text: hr.r.title || hr.r.prompt || "Untitled"
                        color: root.p.fg
                        font.family: root.p.fontFamily
                        font.pixelSize: root.p.fBodySmall
                        font.bold: true
                        elide: Text.ElideRight
                    }
                    Text {
                        id: hAgo
                        visible: !hr.open
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        text: Model.ago(hr.r.last, root.pulse.now)
                        color: root.p.faint
                        font.family: root.p.fontFamily
                        font.pixelSize: root.p.fCaption
                    }
                    Row {
                        id: hActions
                        visible: hr.open
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: root.p.sp(2)
                        PulseRowAction { ui: root.p; glyph: "\u{f0e7a}"; hint: "Resume (Enter)"; onClicked: root.pulse.resume(root.p, hr.r) }
                        PulseRowAction { ui: root.p; glyph: "\u{f018f}"; hint: "Copy session ID"; done: root.pulse.copiedId === hr.r.sessionId; onClicked: root.pulse.copyText(hr.r.sessionId) }
                        PulseRowAction { ui: root.p; glyph: "\u{f0770}"; hint: "Open folder"; onClicked: root.pulse.openFolder(hr.r.cwd) }
                    }
                }
                Text {
                    width: parent.width
                    visible: (hr.r.prompt || "") !== "" && hr.r.prompt !== hr.r.title
                    textFormat: Text.PlainText
                    text: hr.r.prompt || ""
                    color: root.p.dim
                    font.family: root.p.fontFamily
                    font.pixelSize: root.p.fCaption
                    elide: Text.ElideRight
                }
                Row {
                    spacing: root.p.sp(10)
                    Text { anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText; text: hr.r.project || ""; color: root.p.projectColor(hr.r.project); font.family: root.p.fontFamily; font.pixelSize: Math.round(root.p.fCaption * 0.92); font.bold: true }
                    PulseModelTag { ui: root.p; model: hr.r.model || "" }
                    PulseMeta { ui: root.p; visible: (hr.r.branch || "") !== ""; glyph: "\u{e725}"; text: hr.r.branch || "" }
                    PulseMeta { ui: root.p; glyph: "\u{f0bef}"; text: Model.tokens(hr.r.tokens) }
                    PulseMeta { ui: root.p; visible: root.p.showCost; glyph: "\u{f01c1}"; text: Model.cost(hr.r.cost).replace("$", "") }
                }
            }
        }
    }
}
