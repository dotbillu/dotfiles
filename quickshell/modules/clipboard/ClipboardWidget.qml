import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

import "../../theme"

PanelWindow {
    id: rootWindow

    property var targetScreen: null
    screen: targetScreen ? targetScreen : (Quickshell.screens[0] ?? null)

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: rootWindow.visible ? 1 : 0
    WlrLayershell.exclusiveZone: -1
    WlrLayershell.namespace: "quickshell:clipboard"

    visible: false

    readonly property var categories: [
        { id: "all", label: "All" },
        { id: "text", label: "Text" },
        { id: "image", label: "Images" },
        { id: "code", label: "Code" },
        { id: "link", label: "Links" }
    ]

    property var clipHistory: []
    property var filteredHistory: []
    property string searchText: ""
    property string selectedCategory: "all"
    property int selectedIndex: -1
    property var currentItem: null
    property string previewText: ""
    property bool searchActive: false

    function show() {
        visible = true
        card.opacity = 0
        card.scale = 0.97
        entryAnim.start()
        refreshList.running = true
        focusTimer.restart()
    }

    function hide() {
        exitAnim.start()
    }

    function toggle() {
        if (visible) hide()
        else show()
    }

    ParallelAnimation {
        id: entryAnim
        NumberAnimation { target: card; property: "opacity"; to: 1; duration: 150; easing.type: Easing.OutCubic }
        NumberAnimation { target: card; property: "scale"; to: 1.0; duration: 150; easing.type: Easing.OutCubic }
        NumberAnimation { target: backdrop; property: "opacity"; to: 1; duration: 150 }
    }

    SequentialAnimation {
        id: exitAnim
        ParallelAnimation {
            NumberAnimation { target: card; property: "opacity"; to: 0; duration: 120; easing.type: Easing.InCubic }
            NumberAnimation { target: card; property: "scale"; to: 0.97; duration: 120; easing.type: Easing.InCubic }
            NumberAnimation { target: backdrop; property: "opacity"; to: 0; duration: 120 }
        }
        ScriptAction {
            script: {
                rootWindow.visible = false
                rootWindow.searchActive = false
                rootWindow.searchText = ""
            }
        }
    }

    Timer {
        id: focusTimer
        interval: 50
        onTriggered: {
            if (rootWindow.searchActive) {
                searchInput.forceActiveFocus()
            } else {
                keyHandler.forceActiveFocus()
            }
        }
    }

    // Process to query recent clipboard items
    Process {
        id: refreshList
        command: ["/home/abhay/.config/quickshell/modules/clipboard/get_clips.sh"]
        stdout: StdioCollector {
            onStreamFinished: {
                let lines = this.text.trim().split("\n")
                let newList = []
                for (let i = 0; i < lines.length; i++) {
                    let line = lines[i].trim()
                    if (line === "") continue
                    let parts = line.split("\t")
                    if (parts.length >= 5) {
                        let id = parts[0]
                        let type = parts[1]
                        let imgPath = parts[2]
                        let ts = parts[3]
                        let rawText = parts.slice(4).join("\t")
                        let isImg = (type === "IMAGE")

                        let cat = "text"
                        if (isImg) {
                            cat = "image"
                        } else if (rawText.startsWith("http://") || rawText.startsWith("https://") || rawText.startsWith("www.")) {
                            cat = "link"
                        } else if (rawText.includes("\n") || rawText.startsWith("curl ") || rawText.startsWith("git ") || rawText.startsWith("sudo ") || rawText.startsWith("pacman ") || rawText.startsWith("docker ") || rawText.includes("function") || rawText.includes("=>") || rawText.includes("const ") || rawText.includes("let ") || rawText.includes("import ") || rawText.includes("{")) {
                            cat = "code"
                        }

                        newList.push({
                            id: id,
                            rawText: rawText,
                            isImage: isImg,
                            imagePath: imgPath,
                            timestamp: ts,
                            timeFormatted: rootWindow.formatTimestamp(ts),
                            category: cat
                        })
                    }
                }
                rootWindow.clipHistory = newList
                rootWindow.updateFilteredList()
            }
        }
    }

    function formatTimestamp(ts) {
        if (!ts) return ""
        let num = parseInt(ts)
        if (isNaN(num)) return ""
        let now = Math.floor(Date.now() / 1000)
        let diff = now - num
        if (diff < 60) return "now"
        if (diff < 3600) return Math.floor(diff / 60) + "m"
        if (diff < 86400) return Math.floor(diff / 3600) + "h"
        if (diff < 172800) return "1d"
        return Math.floor(diff / 86400) + "d"
    }

    function formatImageLabel(rawText) {
        if (!rawText) return "Image"
        let clean = rawText.replace(/\[\[\s*binary data\s*/i, "").replace(/\s*\]\]/g, "").trim()
        let parts = clean.split(/\s+/)
        if (parts.length >= 4) {
            return parts[3] + " (" + parts[0] + " " + parts[1] + ")"
        }
        return clean || "Image"
    }

    function selectItem(idx) {
        if (idx < 0 || idx >= filteredHistory.length) {
            selectedIndex = -1
            currentItem = null
            previewText = ""
            return
        }
        selectedIndex = idx
        let item = filteredHistory[idx]
        currentItem = item

        if (clipListView) {
            clipListView.currentIndex = idx
            clipListView.positionViewAtIndex(idx, ListView.Contain)
        }

        if (item.isImage) {
            previewText = ""
        } else {
            previewText = item.rawText
            fetchFullText(item.id)
        }
    }

    function fetchFullText(id) {
        if (!id) return
        previewProc.itemId = id
        previewProc.running = false
        previewProc.running = true
    }

    function updateFilteredList() {
        let q = searchText.trim().toLowerCase()
        let cat = selectedCategory
        let res = []
        for (let i = 0; i < clipHistory.length; i++) {
            let item = clipHistory[i]
            if (cat !== "all" && item.category !== cat) continue
            if (q !== "" && !item.rawText.toLowerCase().includes(q)) continue
            res.push(item)
        }
        filteredHistory = res
        if (res.length > 0) {
            let targetIdx = selectedIndex
            if (targetIdx < 0 || targetIdx >= res.length) targetIdx = 0
            selectItem(targetIdx)
        } else {
            selectItem(-1)
        }
    }

    function nextCategory() {
        let curIdx = 0
        for (let i = 0; i < categories.length; i++) {
            if (categories[i].id === selectedCategory) {
                curIdx = i
                break
            }
        }
        let nextIdx = (curIdx + 1) % categories.length
        selectedCategory = categories[nextIdx].id
    }

    function prevCategory() {
        let curIdx = 0
        for (let i = 0; i < categories.length; i++) {
            if (categories[i].id === selectedCategory) {
                curIdx = i
                break
            }
        }
        let prevIdx = (curIdx - 1 + categories.length) % categories.length
        selectedCategory = categories[prevIdx].id
    }

    Process {
        id: previewProc
        property string itemId: ""
        command: ["/home/abhay/.config/quickshell/modules/clipboard/decode_preview.sh", itemId]
        stdout: StdioCollector {
            onStreamFinished: {
                if (rootWindow.currentItem && rootWindow.currentItem.id === previewProc.itemId) {
                    rootWindow.previewText = this.text
                }
            }
        }
    }

    Process {
        id: copyProc
        property string itemId: ""
        command: ["bash", "-c", "cliphist decode " + itemId + " | wl-copy"]
    }

    Process {
        id: deleteProc
        property string itemId: ""
        command: ["/home/abhay/.config/quickshell/modules/clipboard/delete_clip.sh", itemId]
    }

    function deleteItem(item) {
        if (!item || !item.id) return
        let targetId = item.id

        // Execute backend delete
        deleteProc.itemId = targetId
        deleteProc.running = false
        deleteProc.running = true

        // Remove from clipHistory in-place
        let newHistory = []
        for (let i = 0; i < clipHistory.length; i++) {
            if (clipHistory[i].id !== targetId) {
                newHistory.push(clipHistory[i])
            }
        }
        clipHistory = newHistory

        // Re-filter and keep logical selection position
        let curIdx = selectedIndex
        updateFilteredList()
        if (filteredHistory.length > 0) {
            let nextIdx = Math.min(curIdx, filteredHistory.length - 1)
            selectItem(nextIdx)
        } else {
            selectItem(-1)
        }
    }

    function copyItemAndClose(item) {
        if (!item) return
        copyProc.itemId = item.id
        copyProc.running = true
        rootWindow.hide()
    }

    onSearchTextChanged: updateFilteredList()
    onSelectedCategoryChanged: updateFilteredList()

    // Scrim backdrop (clicking dismisses)
    Rectangle {
        id: backdrop
        anchors.fill: parent
        color: "#99000000"
        opacity: 0

        MouseArea {
            anchors.fill: parent
            onClicked: rootWindow.hide()
        }
    }

    // Global keyboard listener
    Item {
        id: keyHandler
        anchors.fill: parent
        focus: true

        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Escape) {
                if (rootWindow.searchActive) {
                    rootWindow.searchActive = false
                    rootWindow.searchText = ""
                    keyHandler.forceActiveFocus()
                } else {
                    rootWindow.hide()
                }
                event.accepted = true
            } else if (event.key === Qt.Key_Slash && !rootWindow.searchActive) {
                rootWindow.searchActive = true
                searchInput.forceActiveFocus()
                event.accepted = true
            } else if (event.key === Qt.Key_Right && !rootWindow.searchActive) {
                rootWindow.nextCategory()
                event.accepted = true
            } else if (event.key === Qt.Key_Left && !rootWindow.searchActive) {
                rootWindow.prevCategory()
                event.accepted = true
            } else if (event.key === Qt.Key_Down) {
                if (rootWindow.selectedIndex < rootWindow.filteredHistory.length - 1) {
                    rootWindow.selectItem(rootWindow.selectedIndex + 1)
                }
                event.accepted = true
            } else if (event.key === Qt.Key_Up) {
                if (rootWindow.selectedIndex > 0) {
                    rootWindow.selectItem(rootWindow.selectedIndex - 1)
                }
                event.accepted = true
            } else if (event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace) {
                if (!rootWindow.searchActive && rootWindow.currentItem) {
                    rootWindow.deleteItem(rootWindow.currentItem)
                    event.accepted = true
                }
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                if (rootWindow.currentItem) {
                    rootWindow.copyItemAndClose(rootWindow.currentItem)
                }
                event.accepted = true
            }
        }
    }

    // Centered slick minimal floating card
    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(920, parent.width - 64)
        height: Math.min(580, parent.height - 80)
        radius: 14
        color: "#09090D"
        border.color: "#20FFFFFF"
        border.width: 1
        clip: true

        MouseArea {
            anchors.fill: parent
            preventStealing: true
            onClicked: {}
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 10

            // Top Bar: Categories on left, search trigger on right
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                spacing: 8

                // Minimal category tabs
                Row {
                    spacing: 4
                    Repeater {
                        model: rootWindow.categories
                        delegate: Rectangle {
                            required property var modelData
                            height: 28
                            radius: 6
                            implicitWidth: catLabel.implicitWidth + 16
                            color: rootWindow.selectedCategory === modelData.id ? "#20FFFFFF" : (catMouse.containsMouse ? "#10FFFFFF" : "transparent")

                            Text {
                                id: catLabel
                                anchors.centerIn: parent
                                text: modelData.label
                                font.pixelSize: 11
                                font.bold: rootWindow.selectedCategory === modelData.id
                                color: rootWindow.selectedCategory === modelData.id ? Theme.colors.accent : Theme.colors.textSecondary
                            }

                            MouseArea {
                                id: catMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: rootWindow.selectedCategory = modelData.id
                            }
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                // Search field / trigger
                Rectangle {
                    implicitWidth: rootWindow.searchActive ? 220 : 120
                    height: 28
                    radius: 6
                    color: rootWindow.searchActive ? "#151520" : "transparent"
                    border.color: rootWindow.searchActive ? Theme.colors.borderActive : "transparent"
                    border.width: 1
                    Behavior on implicitWidth { NumberAnimation { duration: 120 } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 6

                        Text {
                            text: "󰍉"
                            font.pixelSize: 12
                            color: rootWindow.searchActive ? Theme.colors.accent : Theme.colors.textMuted
                        }

                        TextInput {
                            id: searchInput
                            Layout.fillWidth: true
                            color: Theme.colors.textPrimary
                            font.pixelSize: 11
                            clip: true
                            selectByMouse: true
                            visible: rootWindow.searchActive
                            onTextChanged: rootWindow.searchText = text

                            Keys.onPressed: function(event) {
                                if (event.key === Qt.Key_Escape) {
                                    rootWindow.searchActive = false
                                    rootWindow.searchText = ""
                                    keyHandler.forceActiveFocus()
                                    event.accepted = true
                                } else if (event.key === Qt.Key_Down) {
                                    if (rootWindow.selectedIndex < rootWindow.filteredHistory.length - 1) {
                                        rootWindow.selectItem(rootWindow.selectedIndex + 1)
                                    }
                                    event.accepted = true
                                } else if (event.key === Qt.Key_Up) {
                                    if (rootWindow.selectedIndex > 0) {
                                        rootWindow.selectItem(rootWindow.selectedIndex - 1)
                                    }
                                    event.accepted = true
                                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                    if (rootWindow.currentItem) {
                                        rootWindow.copyItemAndClose(rootWindow.currentItem)
                                    }
                                    event.accepted = true
                                }
                            }
                        }

                        Text {
                            visible: !rootWindow.searchActive
                            text: "type / to search"
                            color: Theme.colors.textMuted
                            font.pixelSize: 10
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        visible: !rootWindow.searchActive
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            rootWindow.searchActive = true
                            searchInput.forceActiveFocus()
                        }
                    }
                }
            }

            // Divider
            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: "#18FFFFFF"
            }

            // 2-Pane Content Area
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 12

                // LEFT: Clean Items List
                Rectangle {
                    Layout.fillHeight: true
                    Layout.preferredWidth: 380
                    radius: 8
                    color: "#0D0D13"
                    clip: true

                    ListView {
                        id: clipListView
                        anchors.fill: parent
                        anchors.margins: 4
                        clip: true
                        spacing: 3
                        model: rootWindow.filteredHistory
                        currentIndex: rootWindow.selectedIndex

                        ScrollBar.vertical: ScrollBar {
                            id: vbar
                            active: true
                            width: 4
                        }

                        boundsBehavior: Flickable.StopAtBounds
                        highlightFollowsCurrentItem: true
                        highlightMoveDuration: 0

                        delegate: Rectangle {
                            id: itemDelegate
                            required property var modelData
                            required property int index
                            width: clipListView.width - (vbar.visible ? vbar.width + 4 : 0)
                            height: 40
                            radius: 6
                            color: (index === rootWindow.selectedIndex) ? "#24FFFFFF" : (itemMouse.containsMouse ? "#10FFFFFF" : "transparent")

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 8

                                // Left accent strip when active
                                Rectangle {
                                    width: 2
                                    height: 16
                                    radius: 1
                                    color: Theme.colors.accent
                                    visible: index === rootWindow.selectedIndex
                                }

                                // Image thumbnail preview on the left
                                Rectangle {
                                    width: 26
                                    height: 26
                                    radius: 4
                                    color: "#06060A"
                                    clip: true
                                    visible: modelData.isImage

                                    Image {
                                        anchors.fill: parent
                                        source: modelData.isImage ? ("file://" + modelData.imagePath) : ""
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        smooth: true
                                    }
                                }

                                // Type icon for non-images
                                Text {
                                    visible: !modelData.isImage
                                    font.pixelSize: modelData.category === "code" ? 11 : 13
                                    font.bold: modelData.category === "code"
                                    font.family: modelData.category === "code" ? "monospace" : "sans-serif"
                                    color: (index === rootWindow.selectedIndex) ? Theme.colors.accent : Theme.colors.textMuted
                                    text: {
                                        if (modelData.category === "link") return "󰌹"
                                        if (modelData.category === "code") return "</>"
                                        return "󰅍"
                                    }
                                }

                                // Item preview text / image dimensions & size
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.isImage ? rootWindow.formatImageLabel(modelData.rawText) : modelData.rawText
                                    font.pixelSize: 12
                                    color: (index === rootWindow.selectedIndex) ? Theme.colors.textPrimary : Theme.colors.textSecondary
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }

                                // Time badge on the right of each row (smaller)
                                Text {
                                    text: modelData.timeFormatted
                                    font.pixelSize: 9
                                    color: (index === rootWindow.selectedIndex) ? Theme.colors.accent : Theme.colors.textMuted
                                    opacity: 0.65
                                    visible: !deleteBtnMouse.containsMouse && !itemMouse.containsMouse
                                }

                                // Delete button on hover or active row
                                Rectangle {
                                    width: 22
                                    height: 22
                                    radius: 4
                                    color: deleteBtnMouse.containsMouse ? "#33FF5555" : "transparent"
                                    visible: deleteBtnMouse.containsMouse || itemMouse.containsMouse || index === rootWindow.selectedIndex
                                    z: 10

                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰅖"
                                        font.pixelSize: 12
                                        color: deleteBtnMouse.containsMouse ? "#FF5555" : Theme.colors.textMuted
                                    }

                                    MouseArea {
                                        id: deleteBtnMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            rootWindow.deleteItem(modelData)
                                        }
                                    }
                                }
                            }

                            MouseArea {
                                id: itemMouse
                                anchors.fill: parent
                                anchors.rightMargin: 30
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: rootWindow.selectItem(index)
                                onDoubleClicked: rootWindow.copyItemAndClose(modelData)
                            }
                        }
                    }

                    // Empty indicator
                    Text {
                        anchors.centerIn: parent
                        visible: rootWindow.filteredHistory.length === 0
                        text: rootWindow.searchText !== "" ? "No matches" : "Empty"
                        font.pixelSize: 11
                        color: Theme.colors.textMuted
                    }
                }

                // Vertical separator
                Rectangle {
                    Layout.fillHeight: true
                    width: 1
                    color: "#18FFFFFF"
                }

                // RIGHT: Pure Live Preview Pane
                Rectangle {
                    Layout.fillHeight: true
                    Layout.fillWidth: true
                    radius: 8
                    color: "#0D0D13"
                    clip: true

                    // Text / Code Preview
                    ScrollView {
                        anchors.fill: parent
                        anchors.margins: 12
                        visible: rootWindow.currentItem !== null && !rootWindow.currentItem.isImage
                        clip: true
                        ScrollBar.vertical: ScrollBar { active: true }

                        TextArea {
                            text: rootWindow.previewText
                            readOnly: true
                            wrapMode: TextEdit.Wrap
                            font.pixelSize: 12
                            font.family: (rootWindow.currentItem && rootWindow.currentItem.category === "code") ? "monospace" : "sans-serif"
                            color: Theme.colors.textPrimary
                            background: null
                            selectByMouse: true
                        }
                    }

                    // Image Preview (reliable aspect-fit scaling)
                    Item {
                        anchors.fill: parent
                        anchors.margins: 12
                        visible: rootWindow.currentItem !== null && rootWindow.currentItem.isImage

                        Image {
                            anchors.fill: parent
                            source: (rootWindow.currentItem && rootWindow.currentItem.isImage) ? ("file://" + rootWindow.currentItem.imagePath) : ""
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            smooth: true
                            mipmap: true
                        }

                        // Dimensions & size badge in preview
                        Rectangle {
                            anchors.bottom: parent.bottom
                            anchors.right: parent.right
                            anchors.margins: 6
                            height: 20
                            radius: 4
                            color: "#9011111B"
                            border.color: Theme.colors.border
                            border.width: 1
                            implicitWidth: imgMetaText.implicitWidth + 12

                            Text {
                                id: imgMetaText
                                anchors.centerIn: parent
                                text: rootWindow.currentItem ? rootWindow.formatImageLabel(rootWindow.currentItem.rawText) : ""
                                font.pixelSize: 10
                                color: Theme.colors.textSecondary
                            }
                        }
                    }

                    // Empty selection hint
                    Text {
                        anchors.centerIn: parent
                        visible: rootWindow.currentItem === null
                        text: "Select a clip to preview"
                        font.pixelSize: 11
                        color: Theme.colors.textMuted
                    }
                }
            }

            // Minimal Footer: Just keyboard hints
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 18

                Text {
                    text: "← → filter   •   ↑ ↓ navigate   •   ↵ copy & dismiss   •   / search   •   esc close"
                    color: Theme.colors.textMuted
                    font.pixelSize: 10
                }

                Item { Layout.fillWidth: true }

                Text {
                    text: rootWindow.filteredHistory.length + " clips"
                    color: Theme.colors.textMuted
                    font.pixelSize: 10
                }
            }
        }
    }
}
