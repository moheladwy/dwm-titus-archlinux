import QtQuick
import qs.core

// A one-line text field with a leading glyph (or the agent's mark) and a
// placeholder. Key handling is left to the owner through keyPressed.
Rectangle {
    id: root

    property var ui: null
    property string placeholderText: ""
    property string glyph: ""
    property string markKind: ""
    property bool strongBorder: false
    property alias text: input.text
    readonly property bool inputFocused: input.activeFocus
    signal textEdited()
    signal keyPressed(var event)

    function focusInput() { input.forceActiveFocus(); }
    function clear() { input.text = ""; }

    implicitHeight: Math.max(Theme.controlHeight, input.implicitHeight + Theme.scaledSize(14))
    radius: ui ? ui.radius : 4
    color: ui ? ui.subtle : "transparent"
    border.width: strongBorder || input.activeFocus ? 1 : 0
    border.color: !ui ? "transparent" : input.activeFocus || strongBorder ? (strongBorder ? ui.accent : Qt.alpha(ui.accent, 0.6)) : ui.line

    PulseMark {
        visible: root.markKind !== ""
        anchors.left: parent.left
        anchors.leftMargin: Theme.scaledSize(10)
        anchors.verticalCenter: parent.verticalCenter
        kind: root.markKind
        brand: root.markKind === "codex"
        size: root.ui ? root.ui.fBody : 13
        tint: root.ui ? root.ui.accent : "white"
    }

    Text {
        visible: root.markKind === ""
        anchors.left: parent.left
        anchors.leftMargin: Theme.scaledSize(11)
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: root.glyph
        color: root.ui ? root.ui.dim : "grey"
        font.family: root.ui ? root.ui.fontFamily : ""
        font.pixelSize: root.ui ? root.ui.fBody : 13
    }

    TextInput {
        id: input
        anchors.fill: parent
        anchors.leftMargin: Theme.scaledSize(32)
        anchors.rightMargin: Theme.scaledSize(10)
        verticalAlignment: TextInput.AlignVCenter
        color: root.ui ? root.ui.fg : "white"
        selectionColor: root.ui ? root.ui.accent : "white"
        selectedTextColor: root.ui ? root.ui.onAccent : "black"
        font.family: root.ui ? root.ui.fontFamily : ""
        font.pixelSize: root.ui ? root.ui.fBody : 13
        clip: true
        onTextEdited: root.textEdited()
        Keys.priority: Keys.BeforeItem
        Keys.onPressed: event => root.keyPressed(event)

        Text {
            anchors.fill: parent
            verticalAlignment: Text.AlignVCenter
            visible: input.text === ""
            textFormat: Text.PlainText
            text: root.placeholderText
            color: root.ui ? root.ui.faint : "grey"
            font: input.font
            elide: Text.ElideRight
        }
    }
}
