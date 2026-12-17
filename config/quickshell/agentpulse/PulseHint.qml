import QtQuick

// A small tooltip that sits next to the item it explains.
Rectangle {
    id: root

    property var ui: null
    property string label: ""
    property bool shown: false

    visible: shown && label !== "" && ui !== null
    z: 20
    width: hintText.implicitWidth + ui.sp(12)
    height: hintText.implicitHeight + ui.sp(6)
    radius: ui ? ui.radius : 0
    color: ui ? ui.panelBg : "transparent"
    border.width: 1
    border.color: ui ? ui.line : "transparent"

    Text {
        id: hintText
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: root.label
        color: root.ui ? root.ui.fg : "white"
        font.family: root.ui ? root.ui.fontFamily : ""
        font.pixelSize: root.ui ? root.ui.fCaption : 11
    }
}
