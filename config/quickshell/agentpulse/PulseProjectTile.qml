import QtQuick
import "PulseModel.js" as Model

// A project's identity: its letter on a faint square of its colour.
Rectangle {
    id: root

    property var ui: null
    property string name: ""
    property real size: ui ? ui.sp(34) : 34
    property bool dimmed: false
    readonly property color tone: !ui ? "#888888" : dimmed ? ui.dim : ui.projectColor(name)

    implicitWidth: size
    implicitHeight: size
    radius: ui ? ui.radius : 4
    color: Qt.alpha(tone, 0.16)
    border.width: 1
    border.color: Qt.alpha(tone, 0.28)

    Text {
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: Model.projectLetter(root.name)
        color: root.tone
        font.family: root.ui ? root.ui.fontFamily : ""
        font.pixelSize: Math.round(root.size * 0.48)
        font.bold: true
    }
}
