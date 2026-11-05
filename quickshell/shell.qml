import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

import "modules/workspace"
import "modules/clock"
import "modules/media"
import "modules/systemcontrols"
import "modules/notifications"
import "modules/clipboard"
import "modules/expose"
import "modules/battery"
import "theme"

ShellRoot {
    id: shellRoot

    signal requestClipboardToggle(string screenName)

    Process {
        id: focusedMonProc
        command: ["bash", "-c", "hyprctl monitors -j | jq -r '.[] | select(.focused) | .name'"]
        stdout: StdioCollector {
            onStreamFinished: {
                let name = this.text.trim()
                if (name) shellRoot.requestClipboardToggle(name)
            }
        }
    }

    IpcHandler {
        target: "clipboard"
        function toggle() {
            let focusedName = (typeof Hyprland !== "undefined" && Hyprland.focusedMonitor && Hyprland.focusedMonitor.name) ? Hyprland.focusedMonitor.name : ""
            if (focusedName !== "") {
                shellRoot.requestClipboardToggle(focusedName)
            } else {
                focusedMonProc.running = false
                focusedMonProc.running = true
            }
        }
        function open() {
            toggle()
        }
        function close() {
            shellRoot.requestClipboardToggle("__CLOSE__")
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: bar

            required property var modelData

            screen: modelData

            anchors {
                top: true
                left: true
                right: true
            }

            exclusionMode: ExclusionMode.Ignore

            property bool barVisible: false
            property bool anyWidgetOpen: systemControls.openWidget !== "" || clockModule.widgetOpen || clipboardModule.widgetOpen || archLauncher.statsOpen
            onAnyWidgetOpenChanged: {
                if (!anyWidgetOpen && !barHover.hovered && !triggerHover.hovered) {
                    barHideDelay.restart();
                }
            }

            implicitHeight: barVisible ? 38 : 1

            color: "transparent"

            Item {
                id: triggerZone
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: Math.max(parent.height, 1)  // 1px when bar hidden, full bar when visible

                HoverHandler {
                    id: triggerHover
                    onHoveredChanged: {
                        if (hovered) {
                            barHideDelay.stop();
                            if (!bar.barVisible) {
                                barShowDelay.restart();
                            }
                        } else {
                            barShowDelay.stop();
                            if (bar.barVisible && !barHover.hovered && !bar.anyWidgetOpen) {
                                barHideDelay.restart();
                            }
                        }
                    }
                }
            }

            Timer {
                id: barShowDelay
                interval: 300 // Dwell time in ms (macOS style top-edge delay)
                onTriggered: {
                    if (triggerHover.hovered) {
                        bar.barVisible = true;
                    }
                }
            }

            // Full-bar hover handler – keeps bar open while cursor is anywhere inside
            HoverHandler {
                id: barHover
                onHoveredChanged: {
                    if (hovered) {
                        barHideDelay.stop();
                    } else {
                        if (!triggerHover.hovered && !bar.anyWidgetOpen) {
                            barHideDelay.restart();
                        }
                    }
                }
            }

            Timer {
                id: barHideDelay
                interval: 150
                onTriggered: {
                    if (!barHover.hovered && !triggerHover.hovered && !bar.anyWidgetOpen)
                        bar.barVisible = false;
                }
            }

            Rectangle {
                bottomLeftRadius: 200
                bottomRightRadius: 200
                width: parent.width
                height: 38
                anchors.bottom: parent.bottom
                color: Theme.colors.surface
                visible: bar.barVisible

                // Far left: Arch Launcher
                Row {
                    id: leftControls
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    ArchLauncher {
                        id: archLauncher
                        panelWindow: bar
                    }

                    Rectangle {
                        height: 35
                        width: toolsRow.implicitWidth + 12
                        radius: 18
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.colors.surface

                        Row {
                            id: toolsRow
                            anchors.centerIn: parent
                            spacing: 0

                            ClipboardModule {
                                id: clipboardModule
                                panelWindow: bar
                                barScreenX: leftControls.x + 48 // Approximate absolute offset

                                Connections {
                                    target: shellRoot
                                    function onRequestClipboardToggle(screenName) {
                                        if (screenName === "__CLOSE__") {
                                            clipboardModule.closeWidget()
                                        } else if (screenName === bar.screen.name) {
                                            clipboardModule.toggleWidget()
                                        }
                                    }
                                }
                            }

                            Item { width: 6 }
                            Rectangle {
                                width: 1; height: 14; color: Theme.colors.border
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Item { width: 6 }

                            // Wayscriber Annotate Button
                            Rectangle {
                                width: 28; height: 28; radius: 14
                                color: annotMouse.containsMouse ? Theme.colors.overlayLight : "transparent"
                                anchors.verticalCenter: parent.verticalCenter
                                Behavior on color { ColorAnimation { duration: 150 } }

                                Process {
                                    id: wayscriberProc
                                    command: ["bash", "-c", "wayscriber --daemon-toggle"]
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰏞" // Annotate icon
                                    font.pixelSize: 14
                                    color: annotMouse.containsMouse ? Theme.colors.accent : Theme.colors.textSecondary
                                    Behavior on color { ColorAnimation { duration: 150 } }
                                }

                                MouseArea {
                                    id: annotMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: wayscriberProc.startDetached()
                                }
                            }

                            Item { width: 6 }
                            Rectangle {
                                width: 1; height: 14; color: Theme.colors.border
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Item { width: 6 }

                            ExposeModule {
                                panelWindow: bar
                                barScreenX: leftControls.x + 88 // Approximate absolute offset
                            }


                        }
                    }
                }

                // Center modules
                Row {
                    id: barRow
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    Media {
                        id: mediaBar
                        anchors.verticalCenter: parent.verticalCenter
                        panelWindow: bar
                        barScreenX: barRow.x
                    }

                    Workspace {
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Clock {
                        id: clockModule
                        anchors.verticalCenter: parent.verticalCenter
                        panelWindow: bar
                        barScreenX: barRow.x + clockModule.x
                    }
                }

                // Right-side island + notifications
                Row {
                    id: rightControls
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    SystemControls {
                        id: systemControls
                        panelWindow: bar
                        barScreenX: rightControls.x
                    }

                    Notifications {}
                }
            }
        }
    }

    Variants {
        model: Quickshell.screens
        BatteryWarning {
            required property var modelData
            screen: modelData
        }
    }
}
