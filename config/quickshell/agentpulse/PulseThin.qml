import QtQuick
import qs.core

// A thin progress line.
Rectangle {
    id: root

    property var ui: null
    property real ratio: 0
    property color tint: ui ? ui.accent : "#d97757"

    height: ui ? ui.sp(4) : 4
    radius: height / 2
    color: ui ? ui.line : "#33ffffff"

    Rectangle {
        width: Math.max(parent.height, parent.width * Math.max(0, Math.min(1, parent.ratio)))
        height: parent.height
        radius: parent.radius
        color: root.tint
        Behavior on width { NumberAnimation { duration: Theme.reducedMotion ? 0 : 400; easing.type: Easing.OutCubic } }
    }
}
