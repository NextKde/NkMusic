import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Kos.Ui
import "UiLanguage.mjs" as Language
Item {
    id: page
    required property var backend
    property real bottomContentInset: 100
    property alias queryText: query.text
    signal discoverRequested()
    signal saveToPlaylistRequested(string source, int row)
    signal partsRequested(string source, int row)
    signal directPartsDialogRequested()
    signal contextMenuRequested(Item anchor, real localX, real localY, var spec)

    Connections {
        target: page.backend
        function onDirectDetailLoaded(partCount, collectionCount, requestedPartIndex) {
            if (!page.visible) return
            if (requestedPartIndex >= 0 && requestedPartIndex < partCount) {
                page.backend.playPart(requestedPartIndex)
            } else if (partCount > 1 || collectionCount > 1) {
                page.directPartsDialogRequested()
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent; anchors.margins: 28; spacing: 14
        RowLayout {
            Layout.fillWidth: true
            MusicActionButton { text: Language.text("Discover", "发现"); onClicked: page.discoverRequested() }
            MusicTextField {
                id: query; objectName: "bilibiliSearchInput"; Layout.fillWidth: true
                searchField: true; materialForm: true; maximumLength: 200
                placeholderText: Language.text("Search videos or paste a BV link (?p=N supported)", "搜索视频，或粘贴 BV 链接（支持 ?p=N）")
                onAccepted: page.backend.search(text)
            }
            MusicActionButton { text: Language.text("Search", "搜索"); enabled: !page.backend.busy && query.text.trim().length > 0; onClicked: page.backend.search(query.text) }
        }
        Label {
            Layout.fillWidth: true; wrapMode: Text.WordWrap
            text: page.backend.error || (page.backend.busy ? Language.text("Searching…", "正在搜索…") : Language.text("Video audio · select a video to play, or open parts & collection.", "视频音频 · 选择视频播放，或查看分 P 与合集。"))
            color: page.backend.error ? AppTheme.destructive : AppTheme.mutedText
            textFormat: Text.PlainText
        }
        ListView {
            Layout.fillWidth: true; Layout.fillHeight: true; clip: true; spacing: 6
            model: page.backend.results
            ScrollBar.vertical: ScrollBar {}
            footer: Item { width: parent.width; height: page.bottomContentInset + 48
                MusicActionButton { anchors.horizontalCenter: parent.horizontalCenter; visible: page.backend.hasMore; enabled: !page.backend.busy; text: Language.text("Load more", "加载更多"); onClicked: page.backend.loadMore() }
            }
            delegate: Item {
                id: bRow
                required property var modelData
                required property int index
                width: ListView.view.width - 12; height: 66
                TapHandler {
                    acceptedButtons: Qt.RightButton
                    onTapped: eventPoint => page.contextMenuRequested(bRow, eventPoint.position.x, eventPoint.position.y, {
                        source: "bilibiliSearch",
                        row: bRow.index,
                        trackId: -1,
                        playlistId: -1,
                        title: bRow.modelData.title || "",
                        artist: bRow.modelData.creator || ""
                    })
                }
                RowLayout {
                    anchors.fill: parent; spacing: 10
                    Artwork { Layout.preferredWidth: 80; Layout.preferredHeight: 54; source: bRow.modelData.artwork; title: bRow.modelData.title }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 4
                        Label { Layout.fillWidth: true; text: bRow.modelData.title; textFormat: Text.PlainText; elide: Text.ElideRight; color: AppTheme.text; font.weight: Font.Medium }
                        Label { Layout.fillWidth: true; text: bRow.modelData.creator; textFormat: Text.PlainText; elide: Text.ElideRight; color: AppTheme.mutedText }
                    }
                    MusicActionButton { text: Language.text("Parts", "分 P"); onClicked: page.partsRequested("bilibiliSearch", bRow.index) }
                    MusicActionButton { iconOnly: true; iconName: "plus"; implicitWidth: 30; implicitHeight: 28; Accessible.name: Language.text("Add to queue", "加入队列"); hint: Accessible.name; onClicked: page.backend.enqueue(bRow.index) }
                    MusicActionButton { iconOnly: true; iconName: "playlist"; implicitWidth: 30; implicitHeight: 28; Accessible.name: Language.text("Save to local playlist", "保存到本机歌单"); hint: Accessible.name; onClicked: page.saveToPlaylistRequested("bilibiliSearch", bRow.index) }
                    MusicActionButton { text: Language.text("Play", "播放"); onClicked: page.backend.play(bRow.index) }
                }
            }
        }
    }
}
