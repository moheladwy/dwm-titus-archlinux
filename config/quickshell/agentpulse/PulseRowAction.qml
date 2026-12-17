import QtQuick

// Small action on a row; its MouseArea sits above the row's own tap.
Rectangle {
    id: root

    property var ui: null
    property string glyph: ""
    property string hint: ""
    property bool done: false
    signal clicked()

    width: ui ? ui.sp(24) : 24
    height: ui ? ui.sp(22) : 22
    radius: ui ? ui.radius : 4
    color: actionHover.hovered && ui ? Qt.alpha(ui.fg, 0.1) : "transparent"

    HoverHandler { id: actionHover; cursorShape: Qt.PointingHandCursor }
    MouseArea { anchors.fill: parent; onClicked: root.clicked() }

    Text {
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: root.done ? "\u{f012c}" : root.glyph
        color: !root.ui ? "grey" : root.done ? root.ui.pal.green : (actionHover.hovered ? root.ui.fg : root.ui.dim)
        font.family: root.ui ? root.ui.fontFamily : ""
        font.pixelSize: root.ui ? root.ui.fBodySmall : 12
    }

    PulseHint {
        ui: root.ui
        shown: actionHover.hovered
        label: root.done ? "Copied" : root.hint
        anchors.bottom: parent.top
        anchors.bottomMargin: root.ui ? root.ui.sp(3) : 3
        anchors.right: parent.right
    }
}
