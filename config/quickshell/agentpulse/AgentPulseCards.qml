import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.core
import "PulseModel.js" as Model

pragma ComponentBehavior: Bound

// Agent Pulse's own alert cards, top right under the panel. They slide in
// and stack (four at most); normal ones hide after 8 seconds and pause
// while hovered; approvals and questions stay until you deal with them.
// The window is only as big as the cards, so clicks around them pass through.
PopupWindow {
    id: root

    required property var pulse
    required property var panelWindow

    readonly property int cardWidth: Theme.scaledSize(380)
    readonly property int edgeMargin: Theme.rowSpacing

    visible: panelWindow !== null && panelWindow.screen !== null && cardModel.count > 0
    implicitWidth: cardWidth + Theme.scaledSize(8)
    implicitHeight: Math.max(1, cardsCol.implicitHeight + Theme.scaledSize(12))
    anchor.window: panelWindow
    anchor.rect.x: panelWindow ? Math.max(edgeMargin, panelWindow.width - implicitWidth - edgeMargin) : edgeMargin
    anchor.rect.y: Theme.panelHeight + Theme.scaledSize(8)
    color: Theme.transparent

    // A ListModel keeps cards already on screen stable (no re-entry, no
    // countdown reset) when a new one arrives.
    ListModel { id: cardModel }
    Connections {
        target: root.pulse
        function onCardsChanged() {
            const cards = root.pulse.cards;
            const ids = {};
            for (let i = 0; i < cards.length; i++) ids[cards[i].id] = true;
            for (let r = cardModel.count - 1; r >= 0; r--) if (!ids[cardModel.get(r).cid]) cardModel.remove(r);
            const have = {};
            for (let m = 0; m < cardModel.count; m++) have[cardModel.get(m).cid] = true;
            for (let n = cards.length - 1; n >= 0; n--) if (!have[cards[n].id]) cardModel.insert(0, { cid: cards[n].id });
        }
    }

    Column {
        id: cardsCol
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.rightMargin: Theme.scaledSize(4)
        spacing: Theme.scaledSize(8)

        Repeater {
            model: cardModel

            Rectangle {
                id: ac

                required property string cid
                readonly property var e: root.pulse.cardById(cid) || ({})
                readonly property var ui: root.pulse.providerById(e.provider)
                property bool leaving: false
                property real slide: Theme.scaledSize(48)
                property real elapsed: 0
                readonly property real ttl: 8000
                readonly property color tone: ui.toneColor(e.tone)

                objectName: "agentPulseCard"
                width: root.cardWidth
                implicitHeight: acBody.implicitHeight + ui.sp(24)
                height: implicitHeight
                radius: ui.radius
                color: Theme.popupBackground
                border.width: 1
                border.color: Qt.alpha(ac.tone, acHover.hovered ? 0.7 : 0.4)
                opacity: 0
                transform: Translate { x: ac.slide }
                clip: true

                Component.onCompleted: { enterAnim.start(); markPulse.start(); }
                ParallelAnimation {
                    id: enterAnim
                    NumberAnimation { target: ac; property: "slide"; to: 0; duration: Theme.reducedMotion ? 0 : 260; easing.type: Easing.OutCubic }
                    NumberAnimation { target: ac; property: "opacity"; to: 1; duration: Theme.reducedMotion ? 0 : 200; easing.type: Easing.OutCubic }
                }
                function leave() {
                    if (leaving) return;
                    leaving = true;
                    exitAnim.start();
                }
                SequentialAnimation {
                    id: exitAnim
                    ParallelAnimation {
                        NumberAnimation { target: ac; property: "slide"; to: Theme.scaledSize(48); duration: Theme.reducedMotion ? 0 : 180; easing.type: Easing.InCubic }
                        NumberAnimation { target: ac; property: "opacity"; to: 0; duration: Theme.reducedMotion ? 0 : 180 }
                    }
                    ScriptAction { script: root.pulse.dismissCard(ac.cid) }
                }

                HoverHandler { id: acHover }
                // Countdown: paused while hovered; sticky cards wait (up to 10 minutes).
                Timer {
                    interval: 50
                    repeat: true
                    running: !ac.leaving && !acHover.hovered
                    onTriggered: {
                        ac.elapsed += interval;
                        if ((!ac.e.sticky && ac.elapsed >= ac.ttl) || ac.elapsed >= 600000) ac.leave();
                    }
                }

                // Event-colour edge.
                Rectangle { width: ac.ui.sp(3); height: parent.height; color: ac.tone }

                RowLayout {
                    id: acBody
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.leftMargin: ac.ui.sp(14)
                    anchors.rightMargin: ac.ui.sp(10)
                    anchors.topMargin: ac.ui.sp(12)
                    spacing: ac.ui.sp(12)

                    Item {
                        Layout.alignment: Qt.AlignTop
                        Layout.preferredWidth: ac.ui.sp(38)
                        Layout.preferredHeight: ac.ui.sp(38)
                        PulseProjectTile { anchors.fill: parent; ui: ac.ui; name: ac.e.project || "?"; size: ac.ui.sp(38) }
                        // The agent's mark in the event colour, pulsing as the card arrives.
                        Rectangle {
                            id: mark
                            width: ac.ui.sp(18)
                            height: width
                            radius: width / 2
                            x: parent.width - width + ac.ui.sp(5)
                            y: -ac.ui.sp(5)
                            color: Theme.popupBackground
                            border.width: 1
                            border.color: Qt.alpha(ac.tone, 0.6)
                            PulseMark { anchors.centerIn: parent; kind: ac.e.provider || "claude"; size: Math.round(ac.ui.fCaption * 0.95); tint: ac.tone }
                            SequentialAnimation {
                                id: markPulse
                                loops: 2
                                NumberAnimation { target: mark; property: "scale"; to: 1.35; duration: Theme.reducedMotion ? 0 : 220; easing.type: Easing.OutCubic }
                                NumberAnimation { target: mark; property: "scale"; to: 1.0; duration: Theme.reducedMotion ? 0 : 260; easing.type: Easing.InOutSine }
                            }
                        }
                    }

                    Column {
                        Layout.fillWidth: true
                        spacing: ac.ui.sp(4)
                        RowLayout {
                            width: parent.width
                            spacing: ac.ui.sp(6)
                            Text { textFormat: Text.PlainText; text: ac.e.glyph || ""; color: ac.tone; font.family: ac.ui.fontFamily; font.pixelSize: ac.ui.fCaption }
                            Text { textFormat: Text.PlainText; text: ac.e.title || ac.e.headline || ""; color: ac.tone; font.family: ac.ui.fontFamily; font.pixelSize: ac.ui.fBodySmall; font.bold: true }
                            Text { Layout.fillWidth: true; textFormat: Text.PlainText; text: ac.e.project ? "\u00b7  " + ac.e.project : ""; color: ac.ui.fg; font.family: ac.ui.fontFamily; font.pixelSize: ac.ui.fBodySmall; elide: Text.ElideRight }
                            PulseRowAction { ui: ac.ui; glyph: "\u{f0156}"; hint: "Dismiss"; onClicked: ac.leave() }
                        }
                        Text {
                            width: parent.width
                            visible: text !== ""
                            textFormat: Text.PlainText
                            text: ac.e.body || ""
                            color: Qt.alpha(ac.ui.fg, 0.85)
                            font.family: ac.ui.fontFamily
                            font.pixelSize: ac.ui.fCaption
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }
                        Row {
                            spacing: ac.ui.sp(10)
                            visible: (ac.e.model || "") !== "" || (ac.e.tokens || 0) > 0
                            PulseModelTag { ui: ac.ui; model: ac.e.model || "" }
                            PulseMeta { ui: ac.ui; visible: (ac.e.tokens || 0) > 0; glyph: "\u{f0bef}"; text: Model.tokens(ac.e.tokens) }
                            PulseMeta { ui: ac.ui; visible: (ac.e.cost || 0) > 0; glyph: "\u{f01c1}"; text: Model.cost(ac.e.cost).replace("$", "") }
                        }
                        Row {
                            topPadding: ac.ui.sp(4)
                            spacing: ac.ui.sp(6)
                            PulseTag { ui: ac.ui; visible: (ac.e.button || "") !== ""; label: ac.e.button || ""; tint: ac.tone; clickable: true; onClicked: root.pulse.actOn(ac.e) }
                            PulseTag { ui: ac.ui; label: "Open panel"; tint: ac.ui.dim; clickable: true; onClicked: root.pulse.openFor(ac.e) }
                        }
                    }
                }

                // Time left, in the event colour (sticky cards show a still, full line).
                Rectangle {
                    anchors.bottom: parent.bottom
                    height: 2
                    width: ac.e.sticky ? parent.width : parent.width * Math.max(0, 1 - ac.elapsed / ac.ttl)
                    color: Qt.alpha(ac.tone, ac.e.sticky ? 0.5 : 0.8)
                }
            }
        }
    }
}
