import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Kos.Ui
import "UiLanguage.mjs" as Language

ScrollView {
    id: page
    required property var music
    property bool showHeading: true
    property real topContentInset: 0
    property real bottomContentInset: 0
    property real sidebarUnderlap: 0
    readonly property int contentMargin: 24
    readonly property bool sidebarContentVisible: visible && sidebarUnderlap > 0
        && (underSidebar(featuredPlaylists) || underSidebar(dailyPlaylists.viewport)
            || underSidebar(releases.viewport) || underSidebar(charts.viewport))
    readonly property bool signedIn: music.account.authenticated
    signal importRequested()
    signal onlineRequested()
    signal onlineAlbumRequested(int row)
    signal nowPlayingRequested()
    signal albumRequested(string filter, string title)
    signal collectionRequested(string section, int row)
    signal saveToPlaylistRequested(string section, int row)
    signal contextMenuRequested(Item anchor, real localX, real localY, var spec)
    contentWidth: availableWidth
    clip: true
    // Only a horizontally scrolled shelf inside the viewport can cover the sidebar.
    function underSidebar(view) {
        if (!view || !view.visible || view.contentX <= contentMargin)
            return false
        // Track layout and scroll offsets as bindings, including nested daily shelves.
        let top = 0
        for (let item = view; item && item !== page; item = item.parent)
            top += item.y
        return top < height && top + view.height > 0
    }
    function feed(key) { return music.discoveryFeed[key] || {items: [], loading: false, error: ""} }
    function hasFeedContentOrStatus(key) {
        const state = feed(key)
        return (state.items || []).length > 0 || state.loading === true || (state.error || "").length > 0
    }
    function homeOpticalState() { return { content: "real NetEase discovery", personalized: signedIn } }
    function scrollReleaseReview(fraction) { return "{}" }

    component SectionTitle: Item {
        id: sectionTitle
        property string title: ""
        property string subtitle: ""
        property string actionText: ""
        property bool showPlayActions: false
        signal actionRequested()
        signal playAllRequested()
        signal enqueueAllRequested()
        Layout.fillWidth: true
        implicitHeight: Math.max(titleCopy.implicitHeight, titleActions.height)
        ColumnLayout {
            id: titleCopy
            anchors.left: parent.left
            anchors.right: titleActions.visible ? titleActions.left : parent.right
            anchors.rightMargin: titleActions.visible ? 16 : 0
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            Label { text: sectionTitle.title; color: AppTheme.text; font.pixelSize: 21; font.weight: Font.Bold }
            Label { visible: text.length > 0; text: sectionTitle.subtitle; color: AppTheme.mutedText; font.pixelSize: 12; Layout.fillWidth: true; wrapMode: Text.WordWrap }
        }
        RowLayout {
            id: titleActions
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            visible: sectionTitle.showPlayActions || sectionTitle.actionText.length > 0
            MusicActionButton {
                visible: sectionTitle.showPlayActions
                iconName: "mediaPlay"; iconFilled: true; iconSize: 11; iconColor: MusicColors.sidebarAccent
                text: Language.text("Play all", "播放全部")
                implicitHeight: 28
                onClicked: sectionTitle.playAllRequested()
            }
            MusicActionButton {
                visible: sectionTitle.showPlayActions
                iconOnly: true; iconName: "plus"; iconSize: 13
                implicitWidth: 28; implicitHeight: 28
                Accessible.name: Language.text("Add all to queue", "全部加入队列")
                hint: Accessible.name
                onClicked: sectionTitle.enqueueAllRequested()
            }
            MusicActionButton {
                visible: sectionTitle.actionText.length > 0
                text: sectionTitle.actionText; implicitHeight: 28
                onClicked: sectionTitle.actionRequested()
            }
        }
    }
    component FeedState: RowLayout {
        property var state: ({})
        Layout.fillWidth: true
        visible: state.loading || (state.error || "").length > 0 || !(state.items || []).length
        Label {
            Layout.fillWidth: true; wrapMode: Text.WordWrap; color: AppTheme.mutedText; font.pixelSize: 13
            text: parent.state.loading ? Language.text("Loading music…", "正在加载音乐…")
                : parent.state.error ? Language.text("Could not load this section.", "暂时无法加载此栏目。")
                : Language.text("No music available right now.", "暂时没有可展示的音乐。")
        }
        MusicActionButton {
            visible: (parent.state.error || "").length > 0
            text: Language.text("Retry", "重试"); implicitHeight: 28
            onClicked: page.music.reloadDiscovery()
        }
    }
    component CoverShelf: ColumnLayout {
        id: shelf
        readonly property alias viewport: shelfView
        property string heading: ""
        property string section: ""
        property var state: ({items: []})
        property bool albums: false
        property int startIndex: 0
        Layout.fillWidth: true; spacing: 10
        SectionTitle { title: shelf.heading }
        FeedState { state: shelf.state }
        ListView {
            id: shelfView
            Layout.fillWidth: true; Layout.preferredHeight: 204
            visible: (shelf.state.items || []).length > 0
            orientation: ListView.Horizontal; spacing: 14; clip: false
            // A cached delegate can be culled. Paint only the real leading underlap.
            displayMarginBeginning: page.sidebarUnderlap > 0 ? page.sidebarUnderlap + page.contentMargin : 0
            cacheBuffer: Math.max(0, 320 - displayMarginBeginning / 2)
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded }
            model: (shelf.state.items || []).slice(shelf.startIndex)
            delegate: AlbumTile {
                required property var modelData
                required property int index
                width: 152; title: modelData.title || ""; subtitle: modelData.artist || ""
                artwork: modelData.artwork || ""
                onClicked: shelf.albums ? page.onlineAlbumRequested(index + shelf.startIndex) : page.collectionRequested(shelf.section, index + shelf.startIndex)
            }
        }
    }
    component SongSection: ColumnLayout {
        id: songSection
        property string heading: ""
        property string section: ""
        property int limit: 8
        property bool expanded: false
        property bool compact: false
        readonly property var state: page.feed(section)
        Layout.fillWidth: true; spacing: compact ? 8 : 10
        SectionTitle {
            title: songSection.heading
            showPlayActions: (songSection.state.items || []).length > 0
            actionText: (songSection.state.items || []).length <= songSection.limit ? "" : songSection.expanded ? Language.text("Show less", "收起") : Language.text("See all", "查看全部")
            onPlayAllRequested: page.music.playDiscoverySong(songSection.section, 0)
            onEnqueueAllRequested: page.music.enqueueDiscoverySection(songSection.section)
            onActionRequested: songSection.expanded = !songSection.expanded
        }
        FeedState { state: songSection.state }
        GridLayout {
            Layout.fillWidth: true; columns: width >= 620 ? 2 : 1
            columnSpacing: 20; rowSpacing: 0
            Repeater {
                model: (songSection.state.items || []).slice(0, songSection.expanded ? undefined : songSection.limit)
                delegate: Item {
                    id: songRow
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true; Layout.preferredWidth: 1
                    implicitHeight: songSection.compact ? 48 : 58
                    Accessible.role: Accessible.ListItem
                    Accessible.name: modelData.title || ""
                    HoverHandler { id: rowHover }
                    Rectangle {
                        anchors.fill: parent; radius: 8
                        color: rowHover.hovered ? MusicColors.hoverFill : "transparent"
                    }
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: page.music.playDiscoverySong(songSection.section, songRow.index)
                    }
                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        onTapped: eventPoint => page.contextMenuRequested(songRow, eventPoint.position.x, eventPoint.position.y, {
                            source: "discovery:" + songSection.section,
                            row: songRow.index,
                            trackId: -1,
                            playlistId: -1,
                            title: songRow.modelData.title || "",
                            artist: songRow.modelData.artist || ""
                        })
                    }
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 6; anchors.rightMargin: 8
                        spacing: songSection.compact ? 8 : 10
                        Artwork { Layout.preferredWidth: songSection.compact ? 38 : 44; Layout.preferredHeight: songSection.compact ? 38 : 44; source: songRow.modelData.artwork || ""; title: songRow.modelData.title || ""; radius: 6 }
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: songSection.compact ? 2 : 4
                            Label { Layout.fillWidth: true; text: songRow.modelData.title || ""; elide: Text.ElideRight; font.pixelSize: 13; font.weight: Font.Medium; color: AppTheme.text }
                            Label { Layout.fillWidth: true; text: songRow.modelData.artist || ""; elide: Text.ElideRight; font.pixelSize: 11; color: AppTheme.mutedText }
                        }
                        MusicActionButton {
                            flat: true; iconOnly: true; iconName: "text_insert"; iconSize: 13
                            implicitWidth: 26; implicitHeight: 26
                            objectName: songSection.section === "newSongs" && songRow.index === 0 ? "discoveryPlayNextFirst" : ""
                            Accessible.name: Language.text("Play next", "下一首播放"); hint: Accessible.name
                            onClicked: page.music.playDiscoveryNext(songSection.section, songRow.index)
                        }
                        MusicActionButton {
                            flat: true; iconOnly: true; iconName: "plus"; iconSize: 13
                            implicitWidth: 26; implicitHeight: 26
                            objectName: songSection.section === "newSongs" && songRow.index === 0 ? "discoveryEnqueueFirst" : ""
                            Accessible.name: Language.text("Add to queue", "加入队列"); hint: Accessible.name
                            onClicked: page.music.enqueueDiscoverySong(songSection.section, songRow.index)
                        }
                        MusicActionButton {
                            flat: true; iconOnly: true; iconName: "playlist"; iconSize: 13
                            implicitWidth: 26; implicitHeight: 26
                            objectName: songSection.section === "newSongs" && songRow.index === 0 ? "discoverySavePlaylistFirst" : ""
                            Accessible.name: Language.text("Save to local playlist", "保存到本机歌单"); hint: Accessible.name
                            onClicked: page.saveToPlaylistRequested(songSection.section, songRow.index)
                        }
                        VectorIcon { name: "mediaPlay"; filled: true; size: 12; color: MusicColors.sidebarAccent }
                    }
                }
            }
        }
    }

    ColumnLayout {
        width: page.availableWidth - page.sidebarUnderlap - 2 * page.contentMargin
        x: page.sidebarUnderlap + page.contentMargin; spacing: 20
        Item { Layout.preferredHeight: Math.max(0, page.topContentInset - 20); visible: page.topContentInset > 0 }
        Label { visible: page.showHeading; text: Language.text("Discover", "发现"); color: AppTheme.text; font.pixelSize: 28; font.weight: Font.Bold }
        ColumnLayout {
            Layout.fillWidth: true; spacing: 10
            visible: page.signedIn && (page.hasFeedContentOrStatus("dailySongs") || page.hasFeedContentOrStatus("dailyPlaylists"))
            SectionTitle {
                title: Language.text("Made for you", "为你推荐")
                subtitle: Language.text("A fresh daily selection for your NetEase account.", "来自你网易云账号的每日新推荐。")
            }
            SongSection { visible: page.hasFeedContentOrStatus("dailySongs"); heading: Language.text("Your daily mix", "每日推荐歌曲"); section: "dailySongs"; limit: 4 }
            CoverShelf { id: dailyPlaylists; visible: page.hasFeedContentOrStatus("dailyPlaylists"); Layout.topMargin: page.hasFeedContentOrStatus("dailySongs") ? 10 : 0; heading: Language.text("Playlists for you", "为你推荐的歌单"); section: "dailyPlaylists"; state: page.feed("dailyPlaylists") }
        }
        ColumnLayout {
            Layout.fillWidth: true; spacing: 10
            SectionTitle {
                title: Language.text("Find your next favorite", "遇见下一首心动")
                subtitle: Language.text("Explore playlists from NetEase Cloud Music.", "探索网易云音乐的歌单精选。")
            }
            FeedState { state: page.feed("playlists") }
            ListView {
                id: featuredPlaylists
                readonly property real cardWidth: (width - 32) / 2.5
                readonly property real cardHeight: cardWidth * 0.75
                Layout.fillWidth: true; Layout.preferredHeight: cardHeight
                visible: page.feed("playlists").items.length > 0
                orientation: ListView.Horizontal; spacing: 16
                // A cached delegate can be culled. Paint only the real leading underlap.
                displayMarginBeginning: page.sidebarUnderlap > 0 ? page.sidebarUnderlap + page.contentMargin : 0
                cacheBuffer: Math.max(0, 420 - displayMarginBeginning / 2)
                // Keep scrolled covers in the real scene for sidebar backdrop sampling.
                // The page clips at the window edge; the sidebar paints above this shelf.
                clip: false; boundsBehavior: Flickable.StopAtBounds
                ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded }
                model: page.feed("playlists").items
                delegate: AbstractButton {
                    id: feature
                    required property var modelData
                    required property int index
                    width: featuredPlaylists.cardWidth; height: featuredPlaylists.cardHeight
                    hoverEnabled: true
                    Accessible.name: modelData.title || ""
                    onClicked: page.collectionRequested("playlists", index)
                    background: Rectangle { radius: 12; color: MusicColors.placeholder }
                    contentItem: Item {
                        Artwork { anchors.fill: parent; source: modelData.artwork || ""; title: modelData.title || ""; radius: 12 }
                        Rectangle {
                            anchors.fill: parent; radius: 12
                            gradient: Gradient {
                                GradientStop { position: 0; color: "#08000000" }
                                GradientStop { position: .4; color: "#18000000" }
                                GradientStop { position: 1; color: "#dd000000" }
                            }
                        }
                        Column {
                            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 20; spacing: 8
                            Label { text: Language.text("PLAYLIST SPOTLIGHT", "歌单精选"); color: "#dddddd"; font.pixelSize: 10; font.weight: Font.DemiBold; font.letterSpacing: 1 }
                            Label { width: parent.width; text: modelData.title || ""; color: "white"; font.pixelSize: 22; font.weight: Font.Bold; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight }
                            Label { width: parent.width; text: modelData.artist || Language.text("NetEase Cloud Music", "网易云音乐"); color: "#dddddd"; font.pixelSize: 11; elide: Text.ElideRight }
                        }
                        Rectangle { anchors.fill: parent; radius: 12; color: feature.hovered ? "#0cffffff" : "transparent"; border.width: feature.visualFocus ? 2 : 0; border.color: MusicColors.sidebarAccent }
                    }
                    padding: 0
                }
            }
        }
        SongSection { heading: Language.text("New songs", "新歌速递"); section: "newSongs"; compact: true }
        CoverShelf { id: releases; heading: Language.text("New releases", "新碟上架"); albums: true; state: ({items: page.music.discoveryAlbums, loading: page.music.discoveryLoading, error: page.music.discoveryError}) }
        CoverShelf { id: charts; heading: Language.text("On the charts", "排行榜"); section: "charts"; state: page.feed("charts") }
        Item { Layout.preferredHeight: page.bottomContentInset + 16 }
    }
}
