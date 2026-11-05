import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

import "../../theme"

Rectangle {
    id: root

    property var panelWindow: null
    property int barScreenX: 0

    implicitHeight: 40
    implicitWidth: 40
    radius: 20
    color: "transparent"

    property bool widgetOpen: clipboardWidget.visible

    function toggleWidget() {
        clipboardWidget.toggle()
    }

    function closeWidget() {
        if (clipboardWidget.visible) clipboardWidget.hide()
    }

    Text {
        anchors.centerIn: parent
        text: "󰅍"
        font.pixelSize: 18
        color: rootHover.hovered || widgetOpen ? Theme.colors.accent : Theme.colors.textSecondary
        Behavior on color { ColorAnimation { duration: 150 } }
    }

    HoverHandler {
        id: rootHover
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: clipboardWidget.toggle()
    }

    ClipboardWidget {
        id: clipboardWidget
        targetScreen: root.panelWindow ? root.panelWindow.screen : null
    }
}
