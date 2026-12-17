import QtQuick
import QtQuick.Layouts
import qs.core
import "PulseModel.js" as Model

pragma ComponentBehavior: Bound

// The panel widget: one pill per agent. Each shows the agent's mark,
// coloured by usage, the limit on the bar and a badge with the sessions
// waiting for you. The mark breathes while the agent works and shakes,
// with a ripple, when a session finishes or needs you.
// Left click opens the panel on that agent, right click jumps to the
// session that has waited longest, middle click refreshes.
RowLayout {
    id: root

    required property var pulse
    signal openRequested(string provider)

    readonly property bool shown: pulse.widgetEnabled
        && (!pulse.contextual || pulse.sessionTotal > 0 || pulse.visible)
    property var hovers: ({})
    readonly property string hoveredProvider: hovers.claude ? "claude" : hovers.codex ? "codex" : ""

    visible: shown && pulse.providers.length > 0
    spacing: Theme.compactSpacing

    function tooltip(p) {
        if (!p) return "";
        const parts = [p.label];
        const w = p.mainWin;
        if (w) parts.push(w.label + " " + Math.round(w.pct) + "%" + (w.resetsAt ? ", resets in " + Model.duration(w.resetsAt - root.pulse.now) : ""));
        if (p.bw.worst && p.bw.worst.pct >= 90) parts.push(p.bw.worst.label + " " + Math.round(p.bw.worst.pct) + "%");
        if (p.sessions.length) parts.push(p.sessions.length + (p.sessions.length === 1 ? " session" : " sessions")
            + (p.waiting ? ", " + p.waiting + " waiting" : "") + (p.busy ? ", " + p.busy + " working" : ""));
        if (p.incident) parts.push("status: " + p.status.description);
        if (p.usage.error) parts.push("usage: " + p.usage.error);
        return parts.join("  \u00b7  ");
    }
    readonly property string tooltipText: tooltip(hoveredProvider === "" ? null : pulse.providerById(hoveredProvider))

    Repeater {
        model: root.pulse.providers

        PanelPill {
            id: pill

            required property var modelData
            readonly property var p: modelData

            objectName: "agentPulseIndicator-" + p.provider
            Layout.preferredWidth: face.implicitWidth + Theme.compactWidgetHorizontalPadding * 2
            Layout.preferredHeight: Theme.compactWidgetSize
            active: root.pulse.visible && root.pulse.current === p
            hovered: pillMouse.containsMouse

            Connections {
                target: root.pulse
                function onPulseRequested(provider) { if (provider === pill.p.provider) pulseAnim.restart(); }
            }

            Row {
                id: face
                anchors.centerIn: parent
                spacing: Theme.scaledSize(4)

                Item {
                    width: mark.width
                    height: Math.max(mark.height, percent.implicitHeight)

                    Rectangle {
                        id: ring
                        anchors.centerIn: mark
                        width: Theme.scaledSize(22)
                        height: width
                        radius: width / 2
                        color: "transparent"
                        border.width: Math.max(1, Theme.scaledSize(2))
                        border.color: pill.p.accent
                        opacity: 0
                        scale: 0.6
                    }

                    PulseMark {
                        id: mark
                        anchors.verticalCenter: parent.verticalCenter
                        kind: pill.p.provider
                        size: Theme.scaledFontSize(14 * 1.05, 9)
                        tint: pill.p.markColor()
                        transform: Rotation { id: wobble; origin.x: mark.width / 2; origin.y: mark.height / 2; angle: 0 }
                        SequentialAnimation on opacity {
                            running: pill.p.busy > 0 && pill.p.waiting === 0 && !Theme.reducedMotion
                            loops: Animation.Infinite
                            alwaysRunToEnd: true
                            NumberAnimation { to: 0.45; duration: 900; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 1; duration: 900; easing.type: Easing.InOutSine }
                        }
                    }

                    // Another limit near its end, or an incident on the status page.
                    Rectangle {
                        visible: pill.p.otherCritical || pill.p.incident
                        width: Theme.scaledSize(5)
                        height: width
                        radius: width / 2
                        x: parent.width - width / 2
                        y: parent.height / 2 - mark.height / 2 - Theme.scaledSize(1)
                        color: pill.p.urgentColor
                    }
                }

                UiText {
                    id: percent
                    objectName: "agentPulsePercent-" + pill.p.provider
                    visible: root.pulse.showPercent && pill.p.mainWin !== null
                    anchors.verticalCenter: parent.verticalCenter
                    text: pill.p.mainWin ? Math.round(pill.p.mainWin.pct) + "%" : ""
                    color: Theme.textStrong
                    font.pixelSize: Theme.panelFontSize
                }

                Rectangle {
                    visible: root.pulse.showWaiting && pill.p.waiting > 0
                    anchors.verticalCenter: parent.verticalCenter
                    height: Math.round(Theme.panelFontSize * 1.25)
                    width: Math.max(height, waitText.implicitWidth + Theme.scaledSize(8))
                    radius: pill.p.radius
                    color: flash.running ? Theme.textStrong : (pill.p.approvals > 0 ? pill.p.urgentColor : pill.p.accent)

                    Text {
                        id: waitText
                        objectName: "agentPulseWaiting-" + pill.p.provider
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: String(pill.p.waiting)
                        color: pill.p.onAccent
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(Theme.panelFontSize * 0.85)
                        font.bold: true
                    }
                }
            }

            Timer { id: flash; interval: Theme.reducedMotion ? 0 : 1200 }
            ParallelAnimation {
                id: pulseAnim
                onStarted: if (flash.interval > 0) flash.restart()
                SequentialAnimation {
                    NumberAnimation { target: wobble; property: "angle"; to: -25; duration: Theme.reducedMotion ? 0 : 110; easing.type: Easing.OutCubic }
                    NumberAnimation { target: wobble; property: "angle"; to: 18; duration: Theme.reducedMotion ? 0 : 140; easing.type: Easing.InOutSine }
                    NumberAnimation { target: wobble; property: "angle"; to: -8; duration: Theme.reducedMotion ? 0 : 130; easing.type: Easing.InOutSine }
                    NumberAnimation { target: wobble; property: "angle"; to: 0; duration: Theme.reducedMotion ? 0 : 130; easing.type: Easing.OutCubic }
                }
                SequentialAnimation {
                    PropertyAction { target: ring; property: "scale"; value: 0.6 }
                    PropertyAction { target: ring; property: "opacity"; value: Theme.reducedMotion ? 0 : 0.9 }
                    ParallelAnimation {
                        NumberAnimation { target: ring; property: "scale"; to: 1.8; duration: Theme.reducedMotion ? 0 : 800; easing.type: Easing.OutCubic }
                        NumberAnimation { target: ring; property: "opacity"; to: 0; duration: Theme.reducedMotion ? 0 : 800; easing.type: Easing.OutCubic }
                    }
                }
            }

            MouseArea {
                id: pillMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                onContainsMouseChanged: {
                    const next = Object.assign({}, root.hovers);
                    next[pill.p.provider] = containsMouse;
                    root.hovers = next;
                }
                onClicked: function(mouse) {
                    if (mouse.button === Qt.RightButton) {
                        if (!root.pulse.focusWaiting()) root.openRequested(pill.p.provider);
                    } else if (mouse.button === Qt.MiddleButton) {
                        root.pulse.refreshAll();
                    } else {
                        root.openRequested(pill.p.provider);
                    }
                }
            }
        }
    }
}
