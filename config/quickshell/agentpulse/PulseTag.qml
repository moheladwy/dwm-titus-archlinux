import QtQuick

// Flat label: tinted text on a faint tint.
Rectangle {
    id: root

    property var ui: null
    property string label: ""
    property color tint: ui ? ui.accent : "#d97757"
    property bool clickable: false
    signal clicked()

    implicitWidth: tagText.implicitWidth + (ui ? ui.sp(12) : 12)
    implicitHeight: tagText.implicitHeight + (ui ? ui.sp(4) : 4)
    radius: ui ? ui.radius : 4
    color: tagHover.hovered && clickable ? Qt.alpha(tint, 0.24) : Qt.alpha(tint, 0.14)

    HoverHandler { id: tagHover; cursorShape: root.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor }
    TapHandler { enabled: root.clickable; onTapped: root.clicked() }

    Text {
        id: tagText
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: root.label
        color: root.tint
        font.family: root.ui ? root.ui.fontFamily : ""
        font.pixelSize: root.ui ? Math.round(root.ui.fCaption * 0.95) : 10
        font.bold: true
    }
}
