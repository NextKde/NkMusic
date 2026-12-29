import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Kos.Ui
import "UiLanguage.mjs" as Language
ColumnLayout {
    id: section
    required property string heading
    required property var feed
    property bool requiresSignIn: false
    property real tileWidth: 208
    signal refreshRequested()
    signal retryRequested()
    signal moreRequested()
    signal playRequested(int row)
    signal enqueueRequested(int row)
    signal enqueueAllRequested()
    signal saveToPlaylistRequested(int row)
    signal partsRequested(int row)
    signal contextMenuRequested(Item anchor, real localX, real localY, var spec)
    signal signInRequested()
    spacing: 12
    RowLayout {
        Layout.fillWidth: true; spacing: 8
        Label { Layout.fillWidth: true; text: section.heading; color: AppTheme.text; font.pixelSize: 21; font.weight: Font.DemiBold }
        MusicActionButton {
            iconName: "plus"; iconSize: 13
            text: Language.text("Queue all", "全部入队")
            visible: !section.requiresSignIn && section.feed.items.length > 0
            onClicked: section.enqueueAllRequested()
        }
        MusicActionButton { text: Language.text("Refresh", "刷新"); visible: !section.requiresSignIn; enabled: !section.feed.loading; onClicked: section.refreshRequested() }
    }
    RowLayout {
        Layout.fillWidth: true
        visible: section.requiresSignIn || section.feed.loading || section.feed.error.length > 0 || (section.feed.loaded && section.feed.items.length === 0)
        Label {
            Layout.fillWidth: true; wrapMode: Text.WordWrap; color: AppTheme.mutedText
            text: section.requiresSignIn ? Language.text("Sign in to see videos from accounts you follow, across all categories.", "登录后查看关注账号的视频更新，包含各类视频。")
                : section.feed.loading ? Language.text("Loading…", "正在加载…")
                : section.feed.error === "verification" ? Language.text("Complete verification on Bilibili’s official website, then retry.", "请在哔哩哔哩官方网站完成验证后重试。")
                : section.feed.error === "rateLimited" ? Language.text("Too many requests. Wait and retry.", "请求过于频繁，请稍后重试。")
                : section.feed.error === "response" ? Language.text("Bilibili returned unavailable data. Retry this section later.", "哔哩哔哩返回的数据暂时不可用，请稍后重试此分区。")
                : section.feed.error.length > 0 ? Language.text("Could not load this section. Retry when connected.", "此分区暂时无法加载，请检查连接后重试。")
                : Language.text("No playable videos returned in this batch.", "这一批暂未返回可播放视频。")
        }
        MusicActionButton { visible: section.requiresSignIn; text: Language.text("Sign in", "登录"); onClicked: section.signInRequested() }
        MusicActionButton { visible: !section.requiresSignIn && !section.feed.loading && section.feed.error.length > 0; text: Language.text("Retry", "重试"); onClicked: section.retryRequested() }
    }
    ListView {
        id: videos
        Layout.fillWidth: true; Layout.preferredHeight: section.tileWidth * 0.5625 + 51
        visible: section.feed.items.length > 0 && !section.requiresSignIn
        orientation: ListView.Horizontal; spacing: 16; clip: true
        model: section.feed.items
        ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded }
        delegate: Item {
            id: card
            required property var modelData
            required property int index
            width: section.tileWidth; height: videos.height - 8
            Accessible.role: Accessible.ListItem
            Accessible.name: modelData.title || ""
            HoverHandler { id: cardHover }
            MouseArea {
                id: cardClick
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton
                cursorShape: Qt.PointingHandCursor
                onClicked: section.playRequested(card.index)
            }
            TapHandler {
                acceptedButtons: Qt.RightButton
                onTapped: eventPoint => section.contextMenuRequested(card, eventPoint.position.x, eventPoint.position.y, {
                    source: "bilibiliDiscovery",
                    row: card.index,
                    trackId: -1,
                    playlistId: -1,
                    title: card.modelData.title || "",
                    artist: card.modelData.artist || ""
                })
            }
            Item {
                anchors.fill: parent
                Artwork { id: image; width: parent.width; height: width * 0.5625; source: card.modelData.artwork || ""; title: card.modelData.title || ""; radius: 8 }
                Rectangle { anchors.fill: image; radius: 8; color: cardClick.pressed ? "#18000000" : cardHover.hovered ? "#12000000" : "transparent" }
                Rectangle {
                    visible: Number(card.modelData.partCount || 1) > 1
                    anchors.left: image.left; anchors.top: image.top; anchors.margins: 6
                    height: 18; width: partBadgeLabel.implicitWidth + 10; radius: 9
                    color: "#c8141418"
                    Label {
                        id: partBadgeLabel
                        anchors.centerIn: parent
                        text: Number(card.modelData.partCount || 1) + "P"
                        color: "#ffffff"; font.pixelSize: 10; font.weight: Font.DemiBold
                    }
                }
                Rectangle {
                    visible: cardHover.hovered
                    anchors.right: image.right; anchors.bottom: image.bottom; anchors.margins: 6
                    width: cardActions.implicitWidth + 6; height: 28; radius: 14
                    color: "#c8141418"
                    Row {
                        id: cardActions
                        anchors.centerIn: parent; spacing: 2
                        MusicActionButton {
                            flat: true; iconOnly: true; iconName: "list_number"; iconSize: 13; iconColor: "#ffffff"
                            surfaceColor: "#33485f"; implicitWidth: 24; implicitHeight: 24
                            Accessible.name: Language.text("Parts & collection", "分 P / 合集"); hint: Accessible.name
                            onClicked: section.partsRequested(card.index)
                        }
                        MusicActionButton {
                            flat: true; iconOnly: true; iconName: "plus"; iconSize: 13; iconColor: "#ffffff"
                            surfaceColor: "#33485f"; implicitWidth: 24; implicitHeight: 24
                            Accessible.name: Language.text("Add to queue", "加入队列"); hint: Accessible.name
                            onClicked: section.enqueueRequested(card.index)
                        }
                        MusicActionButton {
                            flat: true; iconOnly: true; iconName: "playlist"; iconSize: 13; iconColor: "#ffffff"
                            surfaceColor: "#33485f"; implicitWidth: 24; implicitHeight: 24
                            Accessible.name: Language.text("Save to local playlist", "保存到本机歌单"); hint: Accessible.name
                            onClicked: section.saveToPlaylistRequested(card.index)
                        }
                    }
                }
                Label { anchors.top: image.bottom; anchors.topMargin: 8; width: parent.width; text: card.modelData.title || ""; textFormat: Text.PlainText; elide: Text.ElideRight; color: AppTheme.text; font.pixelSize: 13 }
                Label { anchors.top: image.bottom; anchors.topMargin: 27; width: parent.width; text: card.modelData.artist || ""; textFormat: Text.PlainText; elide: Text.ElideRight; color: AppTheme.mutedText; font.pixelSize: 11 }
            }
        }
    }
    MusicActionButton { Layout.alignment: Qt.AlignLeft; text: Language.text("Load more videos", "加载更多视频"); visible: section.feed.more && !section.requiresSignIn; enabled: !section.feed.loading; onClicked: section.moreRequested() }
}
