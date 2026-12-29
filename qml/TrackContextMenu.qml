import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Kos.Ui
import "UiLanguage.mjs" as Language

Popup {
    id: menu
    required property var music
    property Item sourceItem: null
    property var spec: ({})
    property bool isFavorite: false
    signal saveToPlaylistRequested(string source, double rowOrId)
    signal partsRequested(string source, int row)

    parent: Overlay.overlay
    popupType: Popup.Item
    modal: false
    focus: true
    width: 224
    padding: 6
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    readonly property string source: String(spec.source || "")
    readonly property int rowIndex: Number(spec.row !== undefined ? spec.row : -1)
    readonly property double trackId: Number(spec.trackId !== undefined ? spec.trackId : -1)
    readonly property double playlistId: Number(spec.playlistId !== undefined ? spec.playlistId : -1)
    readonly property bool isQueue: source === "queue"
    readonly property bool isPlaylist: source === "playlist"
    readonly property bool isBilibili: source.indexOf("bilibili") === 0
    readonly property bool isLocalLike: source === "queue" || source === "playlist"
        || source === "favorites" || source === "recent" || source === "library"
    readonly property string favSource: isLocalLike ? "library" : source
    readonly property double favKey: isLocalLike ? trackId : rowIndex
    readonly property bool canMoveNext: isQueue && rowIndex >= 0
        && rowIndex !== music.queueIndex && rowIndex !== music.queueIndex + 1

    function clampPosition(px, py) {
        if (!parent) return
        menu.x = Math.max(8, Math.min(parent.width - menu.width - 8, px))
        menu.y = Math.max(8, Math.min(parent.height - menu.height - 8, py))
    }

    function openAt(targetItem, localX, localY, payload) {
        if (!targetItem || !parent || !payload) return
        spec = payload
        const fSrc = (["queue", "playlist", "favorites", "recent", "library"].indexOf(String(payload.source || "")) >= 0)
            ? "library" : String(payload.source || "")
        const fKey = fSrc === "library" ? Number(payload.trackId !== undefined ? payload.trackId : -1)
            : Number(payload.row !== undefined ? payload.row : -1)
        isFavorite = music.isTrackFavorite(fSrc, fKey)
        const pt = targetItem.mapToItem(parent, localX, localY)
        clampPosition(pt.x, pt.y)
        open()
        Qt.callLater(() => menu.clampPosition(pt.x, pt.y))
    }

    function sectionName(prefix) {
        return source.slice(prefix.length)
    }

    function playTrack() {
        if (source.indexOf("discovery:") === 0) music.playDiscoverySong(sectionName("discovery:"), rowIndex)
        else if (source.indexOf("personal:") === 0) music.playPersonalSong(sectionName("personal:"), rowIndex)
        else if (source === "online") music.playOnlineRow(rowIndex)
        else if (source === "album") music.playOnlineAlbumRow(rowIndex)
        else if (source === "queue") music.playQueueRow(rowIndex)
        else if (source === "playlist") music.playPlaylistRow(rowIndex)
        else if (source === "favorites") music.playFavoriteRow(rowIndex)
        else if (source === "recent") music.playRecentRow(rowIndex)
        else if (source === "media") music.playMediaSong(rowIndex, false)
        else if (source.indexOf("bilibiliDiscovery:") === 0) music.bilibili.discovery.play(sectionName("bilibiliDiscovery:"), rowIndex)
        else if (source === "bilibiliLibrary") music.bilibili.library.play(rowIndex)
        else if (source === "bilibiliSearch") music.bilibili.play(rowIndex)
        else music.playTrack(trackId)
    }

    function playNext() {
        if (source.indexOf("discovery:") === 0) music.playDiscoveryNext(sectionName("discovery:"), rowIndex)
        else if (source.indexOf("personal:") === 0) music.playPersonalNext(sectionName("personal:"), rowIndex)
        else if (source === "online") music.playOnlineNext(rowIndex)
        else if (source === "album") music.playAlbumRowNext(rowIndex)
        else if (source === "media") music.playMediaSongNext(rowIndex)
        else if (isBilibili) music.bilibili.playSourceNext(source, rowIndex)
        else music.playTrackNext(trackId)
    }

    function enqueueTrack() {
        if (source.indexOf("discovery:") === 0) music.enqueueDiscoverySong(sectionName("discovery:"), rowIndex)
        else if (source.indexOf("personal:") === 0) music.enqueuePersonalSong(sectionName("personal:"), rowIndex)
        else if (source === "online") music.enqueueOnlineRow(rowIndex)
        else if (source === "album") music.enqueueAlbumRow(rowIndex)
        else if (source === "media") music.playMediaSong(rowIndex, true)
        else if (source.indexOf("bilibiliDiscovery:") === 0) music.bilibili.discovery.enqueue(sectionName("bilibiliDiscovery:"), rowIndex)
        else if (source === "bilibiliLibrary") music.bilibili.library.enqueue(rowIndex)
        else if (source === "bilibiliSearch") music.bilibili.enqueue(rowIndex)
        else music.enqueueTrack(trackId)
    }

    background: Item {
        LiquidPopoverSurface {
            anchors.fill: parent
            backdrop: sceneBackdrop
            arrowHeight: 0
            arrowWidth: 0
            cornerRadius: 12
            LiquidBackdrop {
                id: sceneBackdrop
                sourceItem: menu.sourceItem
                registerAsDefault: false
                active: menu.visible && !AppTheme.reduceTransparency && GraphicsInfo.api !== GraphicsInfo.Software
                resolutionScale: 0.25
                maximumTextureSize: 512
                blur: available ? 0.85 : 0
            }
        }
        Rectangle {
            anchors.fill: parent
            radius: 12
            color: "transparent"
            border.width: 1
            border.color: AppTheme.border
        }
    }

    contentItem: ColumnLayout {
        spacing: 2
        Label {
            visible: String(menu.spec.title || "").length > 0
            Layout.fillWidth: true
            Layout.leftMargin: 8; Layout.rightMargin: 8
            Layout.topMargin: 2; Layout.bottomMargin: 2
            text: String(menu.spec.title || "")
            textFormat: Text.PlainText
            color: AppTheme.mutedText
            font.pixelSize: 11; font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Rectangle {
            visible: String(menu.spec.title || "").length > 0
            Layout.fillWidth: true; Layout.leftMargin: 6; Layout.rightMargin: 6
            Layout.topMargin: 2; Layout.bottomMargin: 2
            implicitHeight: 1; color: AppTheme.border
        }
        LiquidPopoverItem {
            Layout.fillWidth: true
            iconName: "play_fill"
            text: Language.text("Play", "播放")
            onClicked: { menu.playTrack(); menu.close() }
        }
        LiquidPopoverItem {
            visible: !menu.isQueue
            Layout.fillWidth: true
            iconName: "text_insert"
            text: Language.text("Play next", "下一首播放")
            onClicked: { menu.playNext(); menu.close() }
        }
        LiquidPopoverItem {
            visible: !menu.isQueue
            Layout.fillWidth: true
            iconName: "plus"
            text: Language.text("Add to queue", "加入队列")
            onClicked: { menu.enqueueTrack(); menu.close() }
        }
        LiquidPopoverItem {
            visible: menu.isBilibili
            Layout.fillWidth: true
            iconName: "list_number"
            text: Language.text("Parts & collection…", "查看分 P / 合集…")
            onClicked: {
                const targetSrc = menu.source
                const targetRow = menu.rowIndex
                menu.close()
                menu.partsRequested(targetSrc, targetRow)
            }
        }
        LiquidPopoverItem {
            visible: menu.canMoveNext
            Layout.fillWidth: true
            iconName: "arrow_up_to_line"
            text: Language.text("Move to play next", "移至下一首播放")
            onClicked: { menu.music.moveQueueRowNext(menu.rowIndex); menu.close() }
        }
        Rectangle {
            Layout.fillWidth: true; Layout.leftMargin: 6; Layout.rightMargin: 6
            Layout.topMargin: 2; Layout.bottomMargin: 2
            implicitHeight: 1; color: AppTheme.border
        }
        LiquidPopoverItem {
            Layout.fillWidth: true
            iconName: menu.isFavorite ? "heart_fill" : "heart"
            text: menu.isFavorite
                ? Language.text("Remove from favorites", "取消本机收藏")
                : Language.text("Add to favorites", "加入本机收藏")
            onClicked: { menu.music.toggleTrackFavorite(menu.favSource, menu.favKey); menu.close() }
        }
        LiquidPopoverItem {
            Layout.fillWidth: true
            iconName: "playlist"
            text: Language.text("Save to local playlist…", "保存到本机歌单…")
            onClicked: {
                const targetSrc = menu.isLocalLike ? "library" : menu.source
                const targetKey = menu.isLocalLike ? menu.trackId : menu.rowIndex
                menu.close()
                menu.saveToPlaylistRequested(targetSrc, targetKey)
            }
        }
        LiquidPopoverItem {
            visible: menu.isQueue
            Layout.fillWidth: true
            iconName: "minus"
            text: Language.text("Remove from queue", "移出队列")
            onClicked: { menu.music.removeQueueRow(menu.rowIndex); menu.close() }
        }
        LiquidPopoverItem {
            visible: menu.isPlaylist && menu.playlistId >= 0
            Layout.fillWidth: true
            iconName: "trash"
            text: Language.text("Remove from playlist", "从歌单移除")
            onClicked: { menu.music.removeTrackFromPlaylist(menu.playlistId, menu.trackId); menu.close() }
        }
    }
}
