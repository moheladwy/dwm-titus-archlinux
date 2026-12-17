import QtQuick

// A glyph and a value: branch, tokens, cost.
Row {
    id: root

    property var ui: null
    property string glyph: ""
    property string text: ""

    spacing: ui ? ui.sp(4) : 4

    Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: root.glyph
        color: root.ui ? root.ui.faint : "grey"
        font.family: root.ui ? root.ui.fontFamily : ""
        font.pixelSize: root.ui ? root.ui.fCaption : 11
    }
    Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: root.text
        color: root.ui ? root.ui.dim : "grey"
        font.family: root.ui ? root.ui.fontFamily : ""
        font.pixelSize: root.ui ? root.ui.fCaption : 11
    }
}
