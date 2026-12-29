import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Kos.Ui
import "UiLanguage.mjs" as Language

Item {
    id: drawer
    required property var music
    property bool open: false
    property real topClearance: 44
    property real bottomClearance: 80
    property real openProgress: open ? 1 : 0
    signal fullQueueRequested()
    signal contextMenuRequested(Item anchor, real localX, real localY, var spec)

    Behavior on openProgress {
        NumberAnimation { duration: AppTheme.reduceMotion ? 0 : 220; easing.type: Easing.OutCubic }
    }

    visible: openProgress > 0.01
    enabled: open

    onOpenChanged: {
        if (open && music.queueIndex >= 0 && music.queueIndex < queueList.count) {
            Qt.callLater(() => queueList.positionViewAtIndex(music.queueIndex, ListView.Center))
        }
    }

    // Covers only the middle canvas so WindowChrome above and PlayerBar below stay clickable.
    MouseArea {
        x: 0
        y: Math.max(0, drawer.topClearance - 9)
        width: parent.width
        height: Math.max(0, parent.height - y - drawer.bottomClearance)
        onClicked: drawer.open = false
    }

    Rectangle {
        id: panel
        width: Math.min(344, drawer.width - 24)
        anchors.right: parent.right
        anchors.rightMargin: 12
        y: drawer.topClearance
        height: Math.max(200, drawer.height - drawer.topClearance - drawer.bottomClearance)
        radius: 16
        color: AppTheme.dark ? "#f2242428" : "#f5f7f7f9"
        border.width: 1
        border.color: AppTheme.dark ? AppTheme.withAlpha("#ffffff", 0.14) : AppTheme.withAlpha("#000000", 0.11)
        opacity: drawer.openProgress
        transform: Translate { x: (1 - drawer.openProgress) * (panel.width + 24) }

        // Swallow clicks inside the drawer panel so they don't dismiss the scrim.
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton }

        // Inner top highlight matching macOS floating panels.
        Rectangle {
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            anchors.leftMargin: 16; anchors.rightMargin: 16; anchors.topMargin: 1
            height: 1
            color: AppTheme.dark ? AppTheme.withAlpha("#ffffff", 0.10) : AppTheme.withAlpha("#ffffff", 0.85)
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 16; Layout.rightMargin: 10
                Layout.topMargin: 14; Layout.bottomMargin: 12
                spacing: 4
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 2
                    Label {
                        text: Language.text("Play Queue", "播放队列")
                        color: AppTheme.text
                        font.pixelSize: 15; font.weight: Font.DemiBold
                        elide: Text.ElideRight; Layout.fillWidth: true
                    }
                    Label {
                        readonly property int total: drawer.music.queueModel.count
                        readonly property int currentPos: drawer.music.queueIndex >= 0 && drawer.music.queueIndex < total ? drawer.music.queueIndex + 1 : 0
                        text: total === 0
                            ? Language.text("Empty", "空队列")
                            : (total === 1
                                ? Language.text("1 song", "1 首歌曲")
                                : Language.text("%1 songs", "%1 首歌曲").arg(total))
                              + (currentPos > 0 ? " · " + currentPos + "/" + total : "")
                        color: AppTheme.mutedText; font.pixelSize: 11
                        elide: Text.ElideRight; Layout.fillWidth: true
                    }
                }
                MusicActionButton {
                    flat: true; iconOnly: true; iconName: "arrow_up_left_arrow_down_right"; iconSize: 13
                    implicitWidth: 26; implicitHeight: 26
                    Accessible.name: Language.text("Open full queue view", "打开完整队列视图"); hint: Accessible.name
                    onClicked: { drawer.open = false; drawer.fullQueueRequested() }
                }
                MusicActionButton {
                    flat: true; iconOnly: true; iconName: "trash"; iconSize: 13
                    implicitWidth: 26; implicitHeight: 26
                    enabled: drawer.music.queueModel.count > 0
                    Accessible.name: Language.text("Clear queue", "清空队列"); hint: Accessible.name
                    onClicked: drawer.music.clearQueue()
                }
                MusicActionButton {
                    flat: true; iconOnly: true; iconName: "xmark"; iconSize: 12
                    implicitWidth: 26; implicitHeight: 26
                    Accessible.name: Language.text("Close", "关闭"); hint: Accessible.name
                    onClicked: drawer.open = false
                }
            }

            Rectangle {
                Layout.fillWidth: true; Layout.leftMargin: 12; Layout.rightMargin: 12
                implicitHeight: 1; color: AppTheme.border
            }

            ListView {
                id: queueList
                Layout.fillWidth: true; Layout.fillHeight: true
                Layout.topMargin: 6; Layout.bottomMargin: 8
                clip: true
                model: drawer.visible ? drawer.music.queueModel : null
                ScrollBar.vertical: ScrollBar {}
                delegate: Item {
                    id: qRow
                    required property int index
                    required property double trackId
                    required property string title
                    required property string artist
                    required property string durationText
                    required property string artworkUrl
                    readonly property bool isCurrent: index === drawer.music.queueIndex
                    readonly property bool canMoveNext: index !== drawer.music.queueIndex && index !== drawer.music.queueIndex + 1

                    width: queueList.width; height: 52
                    HoverHandler { id: itemHover }
                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: 8; anchors.rightMargin: 8
                        anchors.topMargin: 1; anchors.bottomMargin: 1
                        radius: 8
                        color: qRow.isCurrent
                            ? AppTheme.withAlpha(MusicColors.sidebarAccent, 0.12)
                            : itemHover.hovered ? MusicColors.hoverFill : "transparent"
                    }
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: drawer.music.playQueueRow(qRow.index)
                    }
                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        onTapped: eventPoint => drawer.contextMenuRequested(qRow, eventPoint.position.x, eventPoint.position.y, {
                            source: "queue",
                            row: qRow.index,
                            trackId: qRow.trackId,
                            playlistId: -1,
                            title: qRow.title,
                            artist: qRow.artist
                        })
                    }
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14; anchors.rightMargin: 14
                        spacing: 9
                        Item {
                            Layout.preferredWidth: 36; Layout.preferredHeight: 36
                            Artwork { anchors.fill: parent; source: qRow.artworkUrl; title: qRow.title; radius: 5 }
                            Rectangle {
                                visible: qRow.isCurrent
                                anchors.fill: parent; radius: 5
                                color: AppTheme.withAlpha("#000000", 0.36)
                                VectorIcon { anchors.centerIn: parent; name: "play_fill"; filled: true; size: 13; color: "#ffffff" }
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true; Layout.minimumWidth: 60; spacing: 2
                            Label {
                                Layout.fillWidth: true; text: qRow.title; textFormat: Text.PlainText
                                elide: Text.ElideRight; font.pixelSize: 12
                                font.weight: qRow.isCurrent ? Font.DemiBold : Font.Medium
                                color: qRow.isCurrent ? MusicColors.sidebarAccent : AppTheme.text
                            }
                            Label {
                                Layout.fillWidth: true; text: qRow.artist; textFormat: Text.PlainText
                                elide: Text.ElideRight; font.pixelSize: 11
                                color: AppTheme.mutedText
                            }
                        }
                        Label {
                            visible: !itemHover.hovered
                            text: qRow.durationText
                            font.pixelSize: 11; color: AppTheme.mutedText
                        }
                        RowLayout {
                            visible: itemHover.hovered
                            spacing: 1
                            MusicActionButton {
                                visible: qRow.canMoveNext
                                flat: true; iconOnly: true; iconName: "arrow_up_to_line"; iconSize: 12
                                implicitWidth: 24; implicitHeight: 24
                                Accessible.name: Language.text("Move to play next", "移至下一首播放"); hint: Accessible.name
                                onClicked: drawer.music.moveQueueRowNext(qRow.index)
                            }
                            MusicActionButton {
                                flat: true; iconOnly: true; iconName: "chevron_up"; iconSize: 12
                                implicitWidth: 24; implicitHeight: 24
                                enabled: qRow.index > 0
                                Accessible.name: Language.text("Move up", "上移"); hint: Accessible.name
                                onClicked: drawer.music.moveQueueRow(qRow.index, qRow.index - 1)
                            }
                            MusicActionButton {
                                flat: true; iconOnly: true; iconName: "chevron_down"; iconSize: 12
                                implicitWidth: 24; implicitHeight: 24
                                enabled: qRow.index < queueList.count - 1
                                Accessible.name: Language.text("Move down", "下移"); hint: Accessible.name
                                onClicked: drawer.music.moveQueueRow(qRow.index, qRow.index + 1)
                            }
                            MusicActionButton {
                                flat: true; iconOnly: true; iconName: "minus"; iconSize: 12
                                implicitWidth: 24; implicitHeight: 24
                                Accessible.name: Language.text("Remove from queue", "移出队列"); hint: Accessible.name
                                onClicked: drawer.music.removeQueueRow(qRow.index)
                            }
                        }
                    }
                }
                Label {
                    anchors.centerIn: parent
                    visible: queueList.count === 0
                    width: parent.width - 48
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    color: AppTheme.mutedText
                    font.pixelSize: 13
                    text: Language.text("Your queue is empty.\nAdd songs from any list to keep playing.", "播放队列为空。\n从任意列表添加歌曲即可连续播放。")
                }
            }
        }
    }
}
