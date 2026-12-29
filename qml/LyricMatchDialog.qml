import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Kos.Ui
import "UiLanguage.mjs" as Language

MusicDialog {
    id: dialog
    required property var music
    readonly property real maxListHeight: Math.max(160, Math.min(480, parent ? parent.height - 96 : 480) - 210)

    function formatDuration(ms) {
        const total = Math.max(0, Math.floor(Number(ms || 0) / 1000))
        if (total <= 0) return ""
        const m = Math.floor(total / 60)
        const s = total % 60
        return m + ":" + (s < 10 ? "0" : "") + s
    }

    function runSearch() {
        const q = searchField.text.trim()
        if (q.length > 0)
            dialog.music.searchLyricMatches(q)
    }

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(520, parent ? parent.width - 48 : 520)
    modal: true
    closeOnOutsideClick: true
    standardButtons: Dialog.Close
    title: Language.text("Match Lyrics", "匹配歌词")

    onOpened: {
        const suggested = music.suggestedLyricQuery()
        searchField.text = suggested
        searchField.forceActiveFocus()
        if (suggested.length > 0)
            music.searchLyricMatches(suggested)
    }

    contentItem: ColumnLayout {
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            MusicTextField {
                id: searchField
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                implicitHeight: 32
                searchField: true
                materialForm: true
                placeholderText: Language.text("Song title or artist", "输入歌名或歌手搜索歌词")
                onAccepted: dialog.runSearch()
            }
            LiquidDialogButton {
                primaryAction: true
                text: Language.text("Search", "搜索")
                enabled: !dialog.music.lyricMatchLoading && searchField.text.trim().length > 0
                onClicked: dialog.runSearch()
            }
        }

        // Loading / error / empty state card.
        Rectangle {
            visible: dialog.music.lyricMatchLoading
                || dialog.music.lyricMatchError.length > 0
                || dialog.music.lyricMatchCandidates.length === 0
            Layout.fillWidth: true
            radius: dialog.sectionCardRadius
            color: dialog.sectionCardColor
            border.width: 1
            border.color: dialog.sectionCardBorder
            implicitHeight: stateCol.implicitHeight + 36

            ColumnLayout {
                id: stateCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 20
                anchors.rightMargin: 20
                spacing: 8

                BusyIndicator {
                    visible: dialog.music.lyricMatchLoading
                    running: visible
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                }
                Label {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                    color: dialog.music.lyricMatchError.length > 0 ? AppTheme.destructive : AppTheme.mutedText
                    font.pixelSize: 12
                    text: dialog.music.lyricMatchLoading
                        ? Language.text("Searching matching lyrics…", "正在搜索匹配歌词…")
                        : dialog.music.lyricMatchError.length > 0
                            ? dialog.music.lyricMatchError
                            : Language.text("No matching songs found. Try a shorter query.", "未找到匹配歌曲，可尝试缩短关键词重试。")
                }
            }
        }

        // Candidate list card.
        Rectangle {
            visible: !dialog.music.lyricMatchLoading
                && dialog.music.lyricMatchError.length === 0
                && dialog.music.lyricMatchCandidates.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(dialog.maxListHeight, Math.max(58, dialog.music.lyricMatchCandidates.length * 52 + 10))
            radius: dialog.sectionCardRadius
            color: dialog.sectionCardColor
            border.width: 1
            border.color: dialog.sectionCardBorder

            ListView {
                id: candidateList
                anchors.fill: parent
                anchors.margins: 5
                clip: true
                spacing: 2
                model: dialog.music.lyricMatchCandidates
                ScrollBar.vertical: ScrollBar {}

                delegate: Item {
                    id: candRow
                    required property var modelData
                    required property int index
                    width: candidateList.width - (candidateList.contentHeight > candidateList.height ? 8 : 0)
                    height: 50

                    HoverHandler { id: candHover }

                    Rectangle {
                        anchors.fill: parent
                        radius: 9
                        color: candHover.hovered ? MusicColors.hoverFill : "transparent"
                    }

                    Rectangle {
                        visible: candRow.index < candidateList.count - 1 && !candHover.hovered
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        height: 1
                        color: AppTheme.dark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.05)
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const title = candRow.modelData.title || ""
                            const artist = candRow.modelData.artist || ""
                            const label = artist.length > 0 ? (title + " — " + artist) : title
                            dialog.music.applyLyricMatch(String(candRow.modelData.id || ""), label)
                            dialog.close()
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 10

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Label {
                                Layout.fillWidth: true
                                text: candRow.modelData.title || ""
                                textFormat: Text.PlainText
                                color: AppTheme.text
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }
                            Label {
                                Layout.fillWidth: true
                                readonly property string artist: candRow.modelData.artist || ""
                                readonly property string album: candRow.modelData.album || ""
                                text: artist + (album.length > 0 ? " · " + album : "")
                                textFormat: Text.PlainText
                                color: AppTheme.mutedText
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }
                        }

                        Label {
                            visible: text.length > 0
                            text: dialog.formatDuration(candRow.modelData.durationMs)
                            color: AppTheme.mutedText
                            font.pixelSize: 11
                        }
                    }
                }
            }
        }
    }
}
