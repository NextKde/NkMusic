import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Kos.Ui
import "UiLanguage.mjs" as Language
ColumnLayout {
    id: page
    required property var music
    property real bottomContentInset: 0
    property real topContentInset: 0
    property bool showHeading: true
    readonly property alias reviewList: list
    property var trackModel: music.libraryModel
    property string heading: Language.text("Songs", "歌曲")
    property string scopeDescription: ""
    property bool onlineView: false
    property bool albumView: false
    property Component headerContent: null
    property string emptyMessage: page.queueView ? Language.text("Your queue is empty", "播放队列为空") : Language.text("No songs here yet", "暂无歌曲")
    property Item detailsAnchorItem: null
    signal detailsRequested(int row)
    signal saveToPlaylistRequested(int row)
    property bool queueView: false
    property bool recentView: false
    property bool favoritesView: false
    property bool playlistView: false
    property double playlistId: -1
    signal importRequested()
    signal addToPlaylistRequested(double trackId)
    signal contextMenuRequested(Item anchor, real localX, real localY, var spec)
    spacing: 14
    RowLayout {
        visible: page.showHeading
        Layout.fillWidth: true; Layout.topMargin: 24; Layout.leftMargin: 32; Layout.rightMargin: 32
        Label { text: page.heading; color: AppTheme.text; font.pixelSize: 32; font.weight: Font.Bold; Layout.fillWidth: true }
        MusicActionButton { visible: !page.queueView && !page.onlineView && !page.favoritesView && !page.recentView; text: Language.text("Import", "导入"); onClicked: page.importRequested() }
        MusicActionButton { visible: page.queueView; text: Language.text("Clear queue", "清空队列"); enabled: page.trackModel.count > 0; onClicked: page.music.clearQueue() }
    }
    Label { visible: page.showHeading; Layout.leftMargin: 32; text: (page.recentView ? Language.text("On this device", "此设备上") + " · " : "") + (page.trackModel.count === 1 ? Language.text("1 song", "1 首歌曲") : Language.text("%1 songs", "%1 首歌曲").arg(page.trackModel.count)); color: AppTheme.mutedText }
    Label { visible: page.showHeading && page.scopeDescription.length > 0; Layout.fillWidth: true; Layout.leftMargin: 32; Layout.rightMargin: 32; text: page.scopeDescription; color: AppTheme.mutedText; font.pixelSize: 13; wrapMode: Text.WordWrap }
    Rectangle { visible: page.showHeading; Layout.fillWidth: true; height: 1; color: AppTheme.border; Layout.leftMargin: 32; Layout.rightMargin: 32 }
    RowLayout {
        visible: !page.showHeading && page.queueView
        Layout.fillWidth: true; Layout.topMargin: 4; Layout.leftMargin: 32; Layout.rightMargin: 32
        Label {
            Layout.fillWidth: true
            text: page.trackModel.count === 1 ? Language.text("1 song", "1 首歌曲") : Language.text("%1 songs", "%1 首歌曲").arg(page.trackModel.count)
            color: AppTheme.mutedText
        }
        MusicActionButton {
            text: Language.text("Clear queue", "清空队列")
            enabled: page.trackModel.count > 0
            onClicked: page.music.clearQueue()
        }
    }
    ListView {
        id: list
        Layout.fillWidth: true; Layout.fillHeight: true; clip: true
        header: Loader {
            width: list.width
            sourceComponent: page.headerContent
            height: item ? item.implicitHeight : page.topContentInset
        }
        model: page.trackModel
        cacheBuffer: 120
        leftMargin: 24; rightMargin: 24
        footer: Item { width: list.width; height: page.bottomContentInset }
        ScrollBar.vertical: ScrollBar {}
        delegate: ItemDelegate {
            id: row
            required property int index
            required property double trackId
            required property string title
            required property string artist
            required property string album
            required property string durationText
            required property string artworkUrl
            required property string providerId
            readonly property bool localFavorite: { const revision = page.music.favoritesRevision; return page.music.isTrackFavorite(page.onlineView ? "online" : page.albumView ? "album" : "library", page.onlineView || page.albumView ? index : trackId) }
            readonly property bool isCurrentRow: page.queueView
                ? row.index === page.music.queueIndex
                : (page.music.currentTrackId > 0 && (page.music.currentTrackId === row.trackId || ((page.onlineView || page.albumView) && row.providerId.length > 0 && row.providerId === page.music.currentProviderId)))
            objectName: index === 0 ? (page.albumView ? "reviewAlbumFirstSong" : page.playlistView ? "reviewLocalPlaylistFirstSong" : page.recentView ? "reviewRecentFirstSong" : "") : ""
            width: list.width - 48; x: 24; height: 62
            hoverEnabled: true
            onClicked: {
                if (page.albumView) page.music.playOnlineAlbumRow(index)
                else if (page.onlineView) page.music.playOnlineRow(index)
                else if (page.queueView) page.music.playQueueRow(index)
                else if (page.recentView) page.music.playRecentRow(index)
                else if (page.favoritesView) page.music.playFavoriteRow(index)
                else if (page.playlistView) page.music.playPlaylistRow(index)
                else page.music.playTrack(trackId)
            }
            background: Rectangle { radius: 6; color: page.queueView && row.isCurrentRow ? AppTheme.withAlpha(MusicColors.sidebarAccent, 0.10) : row.hovered ? MusicColors.hoverFill : row.index % 2 ? MusicColors.rowFill : "transparent" }
            TapHandler {
                acceptedButtons: Qt.RightButton
                onTapped: eventPoint => page.contextMenuRequested(row, eventPoint.position.x, eventPoint.position.y, {
                    source: page.queueView ? "queue" : page.onlineView ? "online" : page.albumView ? "album" : page.playlistView ? "playlist" : page.favoritesView ? "favorites" : page.recentView ? "recent" : "library",
                    row: row.index,
                    trackId: row.trackId,
                    playlistId: page.playlistId,
                    title: row.title,
                    artist: row.artist
                })
            }
            contentItem: RowLayout {
                spacing: 10
                Label { text: row.index + 1; color: row.isCurrentRow ? MusicColors.sidebarAccent : AppTheme.mutedText; Layout.preferredWidth: 22; horizontalAlignment: Text.AlignHCenter; font.weight: row.isCurrentRow ? Font.DemiBold : Font.Normal }
                Artwork { source: row.artworkUrl; title: row.title; Layout.preferredWidth: 40; Layout.preferredHeight: 40; radius: 5 }
                ColumnLayout {
                    Layout.fillWidth: true; Layout.minimumWidth: 120; spacing: 3
                    Label { textFormat: Text.PlainText; text: row.title; color: row.isCurrentRow ? MusicColors.sidebarAccent : AppTheme.text; Layout.fillWidth: true; elide: Text.ElideRight; font.weight: row.isCurrentRow ? Font.DemiBold : Font.Medium }
                    Label { textFormat: Text.PlainText; text: row.artist; color: AppTheme.mutedText; font.pixelSize: 12; Layout.fillWidth: true; elide: Text.ElideRight }
                }
                Label { textFormat: Text.PlainText; text: row.album; color: AppTheme.mutedText; Layout.preferredWidth: Math.max(60, list.width * .15); elide: Text.ElideRight }
                Label { text: row.durationText; color: AppTheme.mutedText; Layout.preferredWidth: 44 }
                RowLayout {
                    spacing: 2
                    Layout.alignment: Qt.AlignVCenter
                    MusicActionButton {
                        iconOnly: true; iconName: "heart"; iconFilled: row.localFavorite
                        iconColor: row.localFavorite ? MusicColors.sidebarAccent : AppTheme.mutedText
                        implicitWidth: 28; implicitHeight: 28
                        objectName: row.index === 0 ? (page.onlineView ? "reviewFavoriteOnlineFirst" : page.albumView ? "reviewFavoriteAlbumFirst" : "reviewFavoriteLocalFirst") : ""
                        Accessible.name: row.localFavorite ? Language.text("Remove local favorite", "取消本机收藏") : Language.text("Add local favorite", "加入本机收藏")
                        hint: Accessible.name
                        onClicked: page.music.toggleTrackFavorite(page.onlineView ? "online" : page.albumView ? "album" : "library", page.onlineView || page.albumView ? row.index : row.trackId)
                    }
                    Loader {
                        active: !page.queueView
                        visible: active
                        Layout.preferredWidth: active ? 28 : 0
                        Layout.preferredHeight: 28
                        sourceComponent: MusicActionButton {
                            iconOnly: true; iconName: "text_insert"; implicitWidth: 28; implicitHeight: 28
                            Accessible.name: Language.text("Play next", "下一首播放"); hint: Accessible.name
                            onClicked: { if (page.albumView) page.music.playAlbumRowNext(row.index); else if (page.onlineView) page.music.playOnlineNext(row.index); else page.music.playTrackNext(row.trackId) }
                        }
                    }
                    Loader {
                        active: page.queueView
                        visible: active
                        Layout.preferredWidth: active ? 28 : 0
                        Layout.preferredHeight: 28
                        sourceComponent: MusicActionButton {
                            enabled: row.index !== page.music.queueIndex && row.index !== page.music.queueIndex + 1
                            opacity: enabled ? 1 : 0
                            hoverEnabled: enabled
                            iconOnly: true; iconName: "arrow_up_to_line"; implicitWidth: 28; implicitHeight: 28
                            Accessible.name: Language.text("Move to play next", "移至下一首播放"); hint: enabled ? Accessible.name : ""
                            onClicked: page.music.moveQueueRowNext(row.index)
                        }
                    }
                    Loader {
                        active: page.queueView
                        visible: active
                        Layout.preferredWidth: active ? 28 : 0
                        Layout.preferredHeight: 28
                        sourceComponent: MusicActionButton {
                            iconOnly: true; iconName: "chevron_up"; implicitWidth: 28; implicitHeight: 28
                            enabled: row.index > 0
                            Accessible.name: Language.text("Move up", "上移"); hint: Accessible.name
                            onClicked: page.music.moveQueueRow(row.index, row.index - 1)
                        }
                    }
                    Loader {
                        active: page.queueView
                        visible: active
                        Layout.preferredWidth: active ? 28 : 0
                        Layout.preferredHeight: 28
                        sourceComponent: MusicActionButton {
                            iconOnly: true; iconName: "chevron_down"; implicitWidth: 28; implicitHeight: 28
                            enabled: row.index < list.count - 1
                            Accessible.name: Language.text("Move down", "下移"); hint: Accessible.name
                            onClicked: page.music.moveQueueRow(row.index, row.index + 1)
                        }
                    }
                    MusicActionButton {
                        iconOnly: true
                        objectName: page.albumView && row.index === 0 ? "reviewAlbumEnqueueFirst" : ""
                        iconName: page.queueView ? "minus" : "plus"; implicitWidth: 28; implicitHeight: 28
                        Accessible.name: page.queueView ? Language.text("Remove from queue", "移出队列") : Language.text("Add to queue", "加入队列"); hint: Accessible.name
                        onClicked: { if (page.queueView) page.music.removeQueueRow(row.index); else if (page.albumView) page.music.enqueueAlbumRow(row.index); else if (page.onlineView) page.music.enqueueOnlineRow(row.index); else page.music.enqueueTrack(row.trackId) }
                    }
                    Loader {
                        active: page.onlineView || page.albumView || page.queueView
                        visible: active
                        Layout.preferredWidth: active ? 28 : 0
                        Layout.preferredHeight: 28
                        sourceComponent: MusicActionButton {
                            iconOnly: true; iconName: "playlist"; implicitWidth: 28; implicitHeight: 28
                            objectName: (page.albumView || page.onlineView) && row.index === 0 ? (page.albumView ? "reviewSaveAlbumFirst" : "reviewSaveOnlineFirst") : ""
                            Accessible.name: Language.text("Save to local playlist", "保存到本机歌单"); hint: Accessible.name
                            onClicked: { if (page.queueView) page.addToPlaylistRequested(row.trackId); else page.saveToPlaylistRequested(row.index) }
                        }
                    }
                    Loader {
                        active: page.playlistView
                        visible: active
                        Layout.preferredWidth: active ? 28 : 0
                        Layout.preferredHeight: 28
                        sourceComponent: MusicActionButton {
                            iconOnly: true; iconName: "minus"; implicitWidth: 28; implicitHeight: 28
                            Accessible.name: Language.text("Remove from playlist", "从歌单移除")
                            hint: Accessible.name
                            onClicked: page.music.removeTrackFromPlaylist(page.playlistId, row.trackId)
                        }
                    }
                    Loader {
                        active: !page.queueView && !page.albumView
                        visible: active
                        Layout.preferredWidth: active ? 30 : 0
                        Layout.preferredHeight: 28
                        sourceComponent: MusicActionButton {
                            iconOnly: true
                            text: "···"; implicitWidth: 30; implicitHeight: 28
                            Accessible.name: page.onlineView ? Language.text("Song details", "歌曲详情") : Language.text("Add to playlist", "加入歌单"); hint: Accessible.name
                            onClicked: { if (page.onlineView) { page.detailsAnchorItem = this; page.detailsRequested(row.index); } else page.addToPlaylistRequested(row.trackId) }
                        }
                    }
                }
            }
        }
        Label {
            anchors.centerIn: parent; visible: list.count === 0
            text: page.emptyMessage; width: parent.width - 64; wrapMode: Text.WordWrap; horizontalAlignment: Text.AlignHCenter
            color: AppTheme.mutedText; font.pixelSize: 18
        }
    }
}
