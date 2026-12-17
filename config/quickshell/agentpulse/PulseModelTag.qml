import QtQuick

PulseTag {
    property string model: ""

    label: model
    tint: ui ? ui.modelColor(model) : "#7f9fc9"
    visible: model !== ""
}
