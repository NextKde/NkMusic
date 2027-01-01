import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import QtCore
import QtQuick.Window
import Qt5Compat.GraphicalEffects
import Kos.Ui
import "UiLanguage.mjs" as Language
import "MusicSourceCatalog.mjs" as SourceCatalog
ApplicationWindow {
    id: window
    readonly property Item musicPopupScene: appCanvas
    required property var music
    width: 1100; height: 680; minimumWidth: 1024; minimumHeight: 640
    visible: true; title: "KMusic"
    // Keep the requested alpha format stable through fullscreen and resize.
    // An opaque window clear can leave a persistent Wayland opaque region.
    color: "transparent"
    background: Rectangle {
        visible: !sidebarPanel.nativeTransparencyActive
        color: window.shellColor
    }
    flags: Qt.Window | Qt.FramelessWindowHint
    property string navigationArea: "discover"
    property string onlineProvider: "netease"
    function openSettings() {
        settingsLoader.active = true
        if (settingsLoader.item) settingsLoader.item.open()
    }
    function openBilibiliParts(source, row) {
        music.bilibili.openPartsForSource(source, row)
        bilibiliPartsDialog.open()
    }
    function openPrimary(area) {
        if (area === "settings") {
            openSettings()
            return
        }
        if (area === "discover" || area === "personal") {
            selectSource(onlineProvider)
            navigationArea = area
            if (area === "personal") destination = "personalHome"
        } else if (area === "local") {
            selectSource("local"); navigationArea = area; localPage.openSection("songs"); destination = "localHome"
        } else { navigationArea = area; destination = "mediaHome" }
    }
    property string selectedSource: "netease"
    property string selectedSourceEntry: "discover"
    property var sourceSearchDrafts: ({})
    property bool restoringSourceSearch: false
    function rememberSourceSearch(provider, query) {
        const next = Object.assign({}, sourceSearchDrafts)
        next[provider] = query
        sourceSearchDrafts = next
    }
    function savedSourceSearch(provider) { return sourceSearchDrafts[provider] || "" }
    property var sourcePrototypeEntry: ({})
    property var demoMediaAliases: ({})
    readonly property bool chineseNavigation: Language.chinese()
    readonly property var activeSource: SourceCatalog.source(selectedSource)
    function sourceLabel(item) { return SourceCatalog.label(item, chineseNavigation) || item.zh || item.en || "" }
    function openSourceEntry(entry) {
        selectedSourceEntry = entry.id
        if (entry.status === "connected") navigate(entry.route, sourceLabel(entry))
        else { sourcePrototypeEntry = entry; destination = "sourceDemo"; pageTitle = sourceLabel(entry) }
    }
    function selectSource(id) {
        restoringSourceSearch = true
        if (selectedSource !== id) music.bilibili.cancelBrowse()
        selectedSource = id
        if (id === "netease" || id === "bilibili") { onlineProvider = id; navigationArea = "discover" }
        else navigationArea = id === "local" ? "local" : "media"
        const sections = SourceCatalog.sections(id)
        if (sections.length && sections[0].entries.length) openSourceEntry(sections[0].entries[0])
        if (id === "bilibili") { pageTitle = "Bilibili"; selectedSourceEntry = "recommend"; destination = "bilibiliDiscover"; bilibiliPage.queryText = savedSourceSearch(id) }
        if (id === "netease") onlinePage.queryText = savedSourceSearch(id)
        music.setSearch(id === "local" ? savedSourceSearch(id) : "")
        restoringSourceSearch = false
    }
    property string destination: "new"
    property string lastContentDestination: "new"
    readonly property string contentDestination: destination === "now" ? lastContentDestination : destination
    property real nowPlayingProgress: destination === "now" ? 1 : 0
    Behavior on nowPlayingProgress {
        NumberAnimation { duration: AppTheme.reduceMotion ? 0 : 320; easing.type: Easing.OutCubic }
    }
    property string collectionReturnDestination: "new"
    property Item focusBeforeNow: null
    onDestinationChanged: {
        if (destination === "now") queueDrawer.open = false
        if (destination !== "now") lastContentDestination = destination
        else if (window.activeFocusItem && window.activeFocusItem !== nowPlaying)
            focusBeforeNow = window.activeFocusItem
    }
    function closeNowPlaying() {
        destination = lastContentDestination
        if (focusBeforeNow && focusBeforeNow.visible && focusBeforeNow.enabled)
            focusBeforeNow.forceActiveFocus(Qt.OtherFocusReason)
        else discoverNav.forceActiveFocus(Qt.OtherFocusReason)
    }
    property string pageTitle: Language.text("Songs", "歌曲")
    property double selectedPlaylist: -1
    readonly property bool sensitiveContentVisible: (window.contentDestination === "bilibiliDiscover" && music.bilibili.account.authenticated)
        || (accountDialog.visible && (accountDialog.account.qrImage.length > 0 || accountDialog.account.authenticated))
        || (window.contentDestination === "personalHome" && (window.onlineProvider === "bilibili" ? music.bilibili.account.authenticated : music.account.authenticated))
        || (headerAvatar.visible && headerAvatar.signedIn)
    property int sensitiveContentRevision: 0
    onSensitiveContentVisibleChanged: if (sensitiveContentVisible) ++sensitiveContentRevision
    function openPlaylistPicker(source, rowOrId) { if (music.preparePlaylistTrack(source, rowOrId)) addDialog.open() }
    function reviewClosePlaylistPicker() { addDialog.reject() }
    function reviewPlaylistName(text) { newPlaylistName.text = text }
    function reviewOpenLocalPlaylist(row) {
        if (row < 0 || row >= music.playlists.length) return
        const entry = music.playlists[row]; window.selectedPlaylist = entry.id; music.selectPlaylist(entry.id)
        window.destination = "playlist"; window.pageTitle = entry.name
    }
    function openAccount() {
        if (accountDialog.visible) return
        accountDialog.provider = window.onlineProvider === "bilibili" ? "bilibili" : "netease"
        accountDialog.account = accountDialog.provider === "bilibili" ? music.bilibili.account : music.account
        accountDialog.open()
    }
    function reviewBilibiliSearch(text) { selectSource("bilibili"); destination = "bilibili"; bilibiliPage.queryText = text; music.bilibili.search(text) }
    function reviewOnlineSearch(text) { window.selectSource("netease"); music.onlineSearchKind = "song"; destination = "online"; onlinePage.queryText = text; music.searchOnline(text) }
    function openReviewSelect(name) { if (name === "quality") { destination = "online"; onlinePage.openQualityMenu() } else { window.openPrimary("settings") } }
    function reviewMaterialAction(action, index) { destination = "now"; nowPlaying.reviewMaterialAction(action, index) }
    function materialReviewState() {
        const state = JSON.parse(nowPlaying.materialReviewState())
        state.homeButton = discover.homeOpticalState()
        state.playerControls = player.reviewState()
        state.navigation = { source: window.selectedSource, entry: window.selectedSourceEntry }
        state.playerPanel = { sampling: player.sampling, backdropAvailable: playerBackdrop.available,
            source: playerBackdrop.sourceItem.objectName, x: player.x, y: player.y, width: player.width, height: player.height,
            radius: player.radius, bottomInset: window.playerContentInset }
        state.sidebarSampling = sidebarPanel.sampling
        state.sidebarSource = sidebarBackdrop.sourceItem?.objectName ?? ""
        state.sidebarTint = sidebarPanel.tintStrength
        state.sidebarTransparencyActive = sidebarPanel.nativeTransparencyActive
        state.sidebarBlurRequested = sidebarPanel.nativeBlurActive
        state.sidebarBaseAlpha = sidebarPanel.color.a
        state.sidebarReducedTransparency = AppTheme.reduceTransparency
        state.appBackdropAvailable = appBackdrop.available
        state.underlay = "single real contentScene; original hidden, raw right proxy plus sampled sidebar"
        return JSON.stringify(state)
    }
    function reviewAlbumFilter(text) { albumPage.filterText = text }
    function reviewOnlineAlbum(row) { window.selectSource("netease"); collectionReturnDestination = "new"; music.openDiscoveryAlbum(row); destination = "onlineAlbum" }
    function reviewCollectionSearch(text, kind) { window.selectSource("netease"); destination = "online"; music.onlineSearchKind = kind; onlinePage.queryText = text; music.searchOnline(text) }
    function openCollection(row) { collectionReturnDestination = "online"; music.openOnlineCollection(row); destination = "onlineAlbum" }
    function reviewReleaseScroll(fraction) { return discover.scrollReleaseReview(fraction) }
    function reviewScroll(fraction) {
        const view = window.destination === "new" ? discover.contentItem : window.destination === "onlineAlbum" ? albumPage.reviewList : window.destination === "online" ? onlinePage.reviewList : songsPage.reviewList
        view.contentY = Math.max(0, view.contentHeight - view.height) * Math.max(0, Math.min(1, fraction))
        return JSON.stringify({ contentY: view.contentY, contentHeight: view.contentHeight, viewportHeight: view.height,
            bottomInset: window.playerContentInset })
    }
    function setReviewTheme(theme) { AppTheme.appearanceMode = theme }
    function toggleMaximized() { if (visibility === Window.Maximized) showNormal(); else showMaximized() }
    function toggleFullScreen() { if (visibility === Window.FullScreen) showNormal(); else showFullScreen() }
    function navigate(key, title) {
        destination = key; pageTitle = title || Language.text("Songs", "歌曲")
        music.setSearch(selectedSource === "local" ? savedSourceSearch("local") : "")
        music.setLibraryView("songs")
    }
    Settings {
        id: userPreferences
        category: "UserPreferences"
        property string appearance: "system"
        property bool reducedMotion: false
        property bool rememberWindowSize: true
        property int savedWidth: 1100
        property int savedHeight: 680
        property int lyricFontSize: 25
        property bool centerLyrics: false
        property bool lyricBlur: true
        property bool smoothLyrics: true
        property bool showLyricTranslation: true
        property bool showLyricRomanization: false
        property bool systemTrayEnabled: true
        property bool closeToTray: true
        property bool miniPlayerAlwaysOnTop: true
        property bool hideMainOnMiniPlayer: true
        property bool miniPlayerCompact: false
        property int miniPlayerX: -1
        property int miniPlayerY: -1
    }
    property bool quitting: false
    readonly property bool miniPlayerOpen: miniPlayerLoader.item !== null && miniPlayerLoader.item.visible
    readonly property bool effectiveCloseToTray: userPreferences.systemTrayEnabled && userPreferences.closeToTray && systemTray.registered
    function showMainWindow() {
        window.showNormal()
        window.raise()
        window.requestActivate()
    }
    function hideMainWindow() {
        if (settingsLoader.item) settingsLoader.item.visible = false
        window.visible = false
    }
    function openMiniPlayer() {
        miniPlayerLoader.active = true
        if (miniPlayerLoader.item) miniPlayerLoader.item.open()
        if (userPreferences.hideMainOnMiniPlayer) window.hideMainWindow()
    }
    function closeMiniPlayer(restoreMain) {
        if (miniPlayerLoader.item) miniPlayerLoader.item.visible = false
        if (restoreMain && !window.visible) window.showMainWindow()
    }
    function toggleMiniPlayer() {
        if (window.miniPlayerOpen) window.closeMiniPlayer(true)
        else window.openMiniPlayer()
    }
    function quitApplication() {
        if (window.quitting) return
        window.quitting = true
        if (userPreferences.rememberWindowSize && visibility === Window.Windowed) {
            userPreferences.savedWidth = width; userPreferences.savedHeight = height
        }
        userPreferences.sync()
        systemTray.prepareQuit()
        if (settingsLoader.item) settingsLoader.item.visible = false
        settingsLoader.active = false
        if (miniPlayerLoader.item) miniPlayerLoader.item.visible = false
        miniPlayerLoader.active = false
        Qt.callLater(Qt.quit)
    }
    Binding { target: systemTray; property: "enabled"; value: userPreferences.systemTrayEnabled }
    Binding { target: systemTray; property: "mainWindowVisible"; value: window.visible }
    Binding { target: systemTray; property: "miniPlayerVisible"; value: window.miniPlayerOpen }
    Connections {
        target: systemTray
        function onActivateRequested() {
            if (!window.visible || window.visibility === Window.Minimized) window.showMainWindow()
            else if (window.effectiveCloseToTray) window.hideMainWindow()
            else window.showMainWindow()
        }
        function onToggleMainWindowRequested() {
            if (window.visible) window.hideMainWindow()
            else window.showMainWindow()
        }
        function onToggleMiniPlayerRequested() { window.toggleMiniPlayer() }
        function onOpenSettingsRequested() { window.openSettings() }
        function onQuitRequested() { window.quitApplication() }
    }
    Component.onCompleted: {
        AppTheme.compactDesign = true
        AppTheme.appearanceMode = userPreferences.appearance
        AppTheme.reduceMotion = userPreferences.reducedMotion
        if (userPreferences.rememberWindowSize) {
            width = Math.max(minimumWidth, Math.min(userPreferences.savedWidth, Screen.width))
            height = Math.max(minimumHeight, Math.min(userPreferences.savedHeight, Screen.height))
        }
    }
    Connections {
        target: AppTheme
        function onAppearanceModeChanged() { userPreferences.appearance = AppTheme.appearanceMode }
        function onReduceMotionChanged() { userPreferences.reduceMotion = AppTheme.reduceMotion }
    }
    onClosing: close => {
        if (window.quitting) {
            close.accepted = true
            return
        }
        if (userPreferences.rememberWindowSize && visibility === Window.Windowed) {
            userPreferences.savedWidth = width; userPreferences.savedHeight = height
        }
        userPreferences.sync()
        if (window.effectiveCloseToTray || window.miniPlayerOpen) {
            close.accepted = false
            window.hideMainWindow()
        } else {
            close.accepted = true
            window.quitApplication()
        }
    }
    Shortcut { sequence: "Ctrl+O"; onActivated: { window.selectSource("local"); folderDialog.open() } }
    Shortcut { sequence: "Ctrl+,"; onActivated: window.openSettings() }
    Shortcut { sequence: "Ctrl+M"; onActivated: window.toggleMiniPlayer() }
    Shortcut { sequence: "Ctrl+Q"; onActivated: window.quitApplication() }
    // Controls own Space for activation/editing; the playback shortcut must not
    // steal it from a focused child (for example a dialog button or select).
    function focusConsumesSpace(item) {
        for (let node = item; node; node = node.parent) {
            if (node instanceof TextInput || node instanceof TextEdit
                    || node instanceof AbstractButton || node instanceof ComboBox
                    || node instanceof SpinBox || node instanceof Slider
                    || node instanceof RangeSlider || node instanceof LiquidSelect
                    || node instanceof LiquidSlider)
                return true
        }
        return nowPlaying.ownsControlFocus(item)
    }
    Shortcut { sequence: "Space"; enabled: !window.focusConsumesSpace(window.activeFocusItem); onActivated: music.togglePlayPause() }
    Shortcut {
        sequence: "Escape"
        enabled: queueDrawer.open && window.destination !== "now" && !trackContextMenu.visible && !addDialog.visible && !playlistDialog.visible && !accountDialog.visible && !sourceConnectionDialog.visible && !bilibiliPartsDialog.visible && !lyricMatchDialog.visible
        onActivated: queueDrawer.open = false
    }
    function showToast(message) {
        if (!message || !message.length) return
        toastPill.message = message
        toastPill.shown = true
        toastTimer.restart()
    }
    Timer { id: toastTimer; interval: 2600; onTriggered: toastPill.shown = false }
    Connections {
        target: music
        function onRaiseRequested() { window.showNormal(); window.raise(); window.requestActivate() }
        function onQuitRequested() { window.quitApplication() }
        function onPreparedPlaylistTrackSaved() { addDialog.close() }
        function onDiscoveryCollectionOpened() { window.collectionReturnDestination = "new"; window.destination = "onlineAlbum" }
        function onPersonalCollectionOpened() { window.collectionReturnDestination = "personalHome"; window.destination = "onlineAlbum" }
        function onUserMessage(message) { window.showToast(message) }
    }
    Connections {
        target: music.account
        function onSessionChanged() {
            // The draft belongs to the former account context; never carry it
            // into the new session or into another source's account page.
            window.restoringSourceSearch = true
            window.rememberSourceSearch("netease", "")
            onlinePage.queryText = ""
            window.restoringSourceSearch = false
            if (window.navigationArea === "personal") window.destination = "personalHome"
        }
    }
    readonly property real playerContentInset: player.height + 32 + (music.errorMessage.length > 0 || music.scanning ? 36 : 0)
    readonly property color shellColor: MusicColors.sidebarSurface
    readonly property color contentColor: AppTheme.dark ? "#1c1c1e" : "#ffffff"
    font.family: "Inter"; font.pixelSize: 13
    Item {
        id: appCanvas
        readonly property var toolTipBackdrop: popupBackdrop
        anchors.fill: parent
        Item {
            id: pageScene
            objectName: "musicPageScene"
            visible: window.nowPlayingProgress < 1
            enabled: window.destination !== "now"
            anchors.fill: parent
        Item {
            id: contentScene
            objectName: "realMusicContentScene"
            anchors.fill: parent; clip: true
        // A legal independent colour source for ordinary controls. It does not
        // contain consumers and never supplies desktop or clamped cover imagery.
        Rectangle {
            id: controlUnderlay
            x: 236; y: 0; width: parent.width - x; height: parent.height
            color: window.contentColor
        }
        LiquidBackdrop { id: appBackdrop; sourceItem: controlUnderlay; resolutionScale: 0.1; maximumTextureSize: 64 }
        Rectangle {
            x: 236; y: 0; width: parent.width - x; height: parent.height
            color: window.contentColor
            Item {
                anchors.fill: parent; anchors.topMargin: window.contentDestination === "new" ? 0 : floatingHeader.visible ? 68 : 30
                MediaSourcesPage {
                    anchors.fill: parent; visible: window.contentDestination === "mediaHome"
                    music: window.music; bottomContentInset: window.playerContentInset
                    onSaveToPlaylistRequested: row => window.openPlaylistPicker("media", row)
                    onContextMenuRequested: (anchor, localX, localY, spec) => trackContextMenu.openAt(anchor, localX, localY, spec)
                }
                LocalMusicPage {
                    id: localPage
                    anchors.fill: parent; visible: window.contentDestination === "localHome"
                    music: window.music; bottomContentInset: window.playerContentInset
                    onImportRequested: folderDialog.open()
                    onClearSearchRequested: { window.rememberSourceSearch("local", ""); music.setSearch("") }
                    onAddToPlaylistRequested: trackId => window.openPlaylistPicker("library", trackId)
                    onContextMenuRequested: (anchor, localX, localY, spec) => trackContextMenu.openAt(anchor, localX, localY, spec)
                }
                BilibiliDiscoveryPage {
                    anchors.fill: parent; visible: window.contentDestination === "bilibiliDiscover"
                    backend: music.bilibili; bottomContentInset: window.playerContentInset
                    onSignInRequested: window.openAccount()
                    onSaveToPlaylistRequested: (section, row) => window.openPlaylistPicker("bilibiliDiscovery:" + section, row)
                    onPartsRequested: (source, row) => window.openBilibiliParts(source, row)
                    onContextMenuRequested: (anchor, localX, localY, spec) => trackContextMenu.openAt(anchor, localX, localY, spec)
                }
                BilibiliPage {
                    id: bilibiliPage; anchors.fill: parent; visible: window.contentDestination === "bilibili"
                    backend: music.bilibili; bottomContentInset: window.playerContentInset
                    onDiscoverRequested: { window.selectedSourceEntry = "recommend"; window.destination = "bilibiliDiscover" }
                    onSaveToPlaylistRequested: (source, row) => window.openPlaylistPicker(source, row)
                    onPartsRequested: (source, row) => window.openBilibiliParts(source, row)
                    onDirectPartsDialogRequested: bilibiliPartsDialog.open()
                    onContextMenuRequested: (anchor, localX, localY, spec) => trackContextMenu.openAt(anchor, localX, localY, spec)
                }
                PersonalPage {
                    anchors.fill: parent
                    visible: window.contentDestination === "personalHome" && window.onlineProvider !== "bilibili"
                    music: window.music; provider: window.onlineProvider
                    bottomContentInset: window.playerContentInset
                    onSignInRequested: window.openAccount()
                    onSaveToPlaylistRequested: (section, row) => window.openPlaylistPicker("personal:" + section, row)
                    onContextMenuRequested: (anchor, localX, localY, spec) => trackContextMenu.openAt(anchor, localX, localY, spec)
                }
                BilibiliPersonalPage {
                    anchors.fill: parent; visible: window.contentDestination === "personalHome" && window.onlineProvider === "bilibili"
                    backend: music.bilibili; bottomContentInset: window.playerContentInset
                    onSignInRequested: window.openAccount()
                    onSaveToPlaylistRequested: row => window.openPlaylistPicker("bilibiliLibrary", row)
                    onPartsRequested: row => window.openBilibiliParts("bilibiliLibrary", row)
                    onContextMenuRequested: (anchor, localX, localY, spec) => trackContextMenu.openAt(anchor, localX, localY, spec)
                }
                DiscoveryPage {
                    id: discover
                    showHeading: false; topContentInset: 68
                    bottomContentInset: window.playerContentInset
                    sidebarUnderlap: 236
                    x: -236; y: 0; width: parent.width + 236; height: parent.height
                    visible: window.contentDestination === "new"; music: window.music
                    onImportRequested: { window.selectSource("local"); folderDialog.open() }
                    onOnlineRequested: { window.selectSource("netease"); window.openSourceEntry(SourceCatalog.sections("netease")[0].entries[1]) }
                    onOnlineAlbumRequested: row => window.reviewOnlineAlbum(row)
                    onCollectionRequested: (section, row) => {
                        window.collectionReturnDestination = "new"
                        music.openDiscoveryItem(section, row)
                    }
                    onSaveToPlaylistRequested: (section, row) => window.openPlaylistPicker("discovery:" + section, row)
                    onContextMenuRequested: (anchor, localX, localY, spec) => trackContextMenu.openAt(anchor, localX, localY, spec)
                    onNowPlayingRequested: window.destination = "now"
                    onAlbumRequested: (filter, title) => { window.music.setLibraryView("album", filter); window.pageTitle = title; window.destination = "detail" }
                }
                SongsPage {
                    id: songsPage
                    anchors.fill: parent
                    visible: ["songs", "search", "detail", "queue", "playlist", "favorites", "recent"].indexOf(window.contentDestination) >= 0
                    showHeading: !floatingHeader.visible
                    music: window.music; bottomContentInset: window.playerContentInset; heading: window.pageTitle
                    scopeDescription: recentView ? Language.text("Playback recorded by KMusic on this device, across sources. This is separate from platform account history.", "KMusic 在本机记录的播放历史，与平台账号历史分别保存。")
                        : favoritesView ? Language.text("Favorites saved by KMusic on this device, across sources. This does not change likes in a platform account.", "保存在本机的喜欢，不会修改平台账号的喜欢。")
                        : playlistView ? Language.text("A playlist saved by KMusic on this device. Platform and server playlists are managed in their own source sections.", "保存在本机的歌单。平台和服务器歌单在各自来源中管理。")
                        : queueView ? Language.text("The current playback queue can contain tracks from different sources.", "当前播放队列可包含不同来源的歌曲。")
                        : Language.text("Imported local audio files. Albums, artists and artwork come from file metadata when available.", "已导入的本地音频，专辑、艺术家和封面信息来自文件标签。")
                    emptyMessage: recentView ? Language.text("Your playback history on this device is empty. Played songs will appear here.", "暂无本机播放历史，播放过的歌曲会出现在这里。") : favoritesView ? Language.text("Your favorites on this device are empty. Add songs using the heart button.", "暂无本机喜欢的歌曲，可通过爱心按钮添加。") : queueView ? Language.text("Your queue is empty", "播放队列为空") : playlistView ? Language.text("This device playlist is empty. Add tracks from a song list.", "歌单为空，可从歌曲列表添加。") : Language.text("No local songs match. Import a music folder or change the local search.", "暂无本地歌曲，请导入音乐文件夹。")
                    queueView: window.contentDestination === "queue"; recentView: window.contentDestination === "recent"; favoritesView: window.contentDestination === "favorites"; playlistView: window.contentDestination === "playlist"; playlistId: window.selectedPlaylist
                    trackModel: recentView ? music.recentModel : favoritesView ? music.favoritesModel : queueView ? music.queueModel : playlistView ? music.playlistTracksModel : music.libraryModel
                    onImportRequested: { window.selectSource("local"); folderDialog.open() }
                    onAddToPlaylistRequested: trackId => window.openPlaylistPicker("library", trackId)
                    onContextMenuRequested: (anchor, localX, localY, spec) => trackContextMenu.openAt(anchor, localX, localY, spec)
                }
                ScrollView {
                    id: groupScroll
                    anchors.fill: parent; visible: window.contentDestination === "albums" || window.contentDestination === "artists"; contentWidth: availableWidth; clip: true
                    ColumnLayout {
                        width: groupScroll.availableWidth - 64; x: 32; spacing: 18
                        Label { visible: !floatingHeader.visible; text: window.contentDestination === "artists" ? Language.text("Artists", "艺术家") : Language.text("Albums", "专辑"); color: AppTheme.text; font.pixelSize: 26; font.weight: Font.Bold; Layout.topMargin: 24 }
                        Repeater {
                            model: groupScroll.visible ? (window.contentDestination === "artists" ? music.artists : music.albums) : []
                            delegate: MusicNavigationButton {
                                required property var modelData
                                Layout.fillWidth: true; text: modelData.name + " · " + modelData.count + Language.text(" songs", " 首歌曲")
                                onClicked: { music.setLibraryView(window.contentDestination === "artists" ? "artist" : "album", modelData.filterValue); window.pageTitle = modelData.name; window.destination = "detail" }
                            }
                        }
                        Label { visible: (window.contentDestination === "artists" ? music.artists : music.albums).length === 0; text: Language.text("Import a music folder to get started.", "导入音乐文件夹以开始使用。"); color: AppTheme.mutedText }
                        Item { Layout.preferredHeight: window.playerContentInset; Layout.fillWidth: true }
                    }
                }
                OnlineAlbumPage { id: albumPage; anchors.fill: parent; visible: window.contentDestination === "onlineAlbum"; music: window.music; bottomContentInset: window.playerContentInset; onBackRequested: window.destination = window.collectionReturnDestination; onSaveToPlaylistRequested: row => window.openPlaylistPicker("album", row); onContextMenuRequested: (anchor, localX, localY, spec) => trackContextMenu.openAt(anchor, localX, localY, spec) }
                LocalFoldersPage {
                    showHeading: !floatingHeader.visible
                    anchors.fill: parent; visible: window.contentDestination === "folders"
                    music: window.music; bottomContentInset: window.playerContentInset
                    onImportRequested: folderDialog.open()
                }
                SourceDemoPage {
                    showHeading: !floatingHeader.visible
                    anchors.fill: parent; visible: window.contentDestination === "sourceDemo"
                    sourceId: window.selectedSource
                    instanceName: window.demoMediaAliases[window.selectedSource] || ""
                    entryId: window.selectedSourceEntry
                    requiresLogin: window.sourcePrototypeEntry.login === true
                    authenticated: window.selectedSource === "bilibili" ? music.bilibili.account.authenticated : window.selectedSource === "netease" && music.account.authenticated
                    sourceName: window.sourceLabel(window.activeSource)
                    entryName: window.sourcePrototypeEntry.en ? window.sourceLabel(window.sourcePrototypeEntry) : ""
                    connectionStatus: window.activeSource.status
                    bottomContentInset: window.playerContentInset
                    onAccountRequested: window.openAccount()
                    onConnectionRequested: {
                        sourceConnectionDialog.sourceId = window.selectedSource
                        sourceConnectionDialog.sourceName = window.sourceLabel(window.activeSource)
                        sourceConnectionDialog.open()
                    }
                }
                OnlinePage { id: onlinePage; bottomContentInset: window.playerContentInset; anchors.fill: parent; visible: window.contentDestination === "online"; music: window.music; onCollectionRequested: row => window.openCollection(row); onSaveToPlaylistRequested: row => window.openPlaylistPicker("online", row)
                    onContextMenuRequested: (anchor, localX, localY, spec) => trackContextMenu.openAt(anchor, localX, localY, spec)
                    onQueryTextChanged: {
                        if (window.selectedSource === "netease" && !window.restoringSourceSearch) {
                            window.rememberSourceSearch("netease", queryText)
                        }
                    }
                }
            }
        }
        Rectangle {
            x: 252; y: parent.height - window.playerContentInset - 28
            width: parent.width - x - 16; height: 28
            visible: music.errorMessage.length > 0 || music.scanning
            color: window.shellColor
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 20; anchors.rightMargin: 18
                Label { text: music.errorMessage || music.scanStatus; color: AppTheme.text; Layout.fillWidth: true; elide: Text.ElideRight; font.pixelSize: 11 }
                MusicActionButton { iconOnly: true; iconName: "close"; visible: music.errorMessage.length > 0; implicitWidth: 24; implicitHeight: 24; flat: true; onClicked: music.clearError() }
            }
        }
        }
        // Only the sidebar and toolbar optics share this downsampled texture.
        // The full-resolution crop below owns the page paint, even in fallback.
        LiquidBackdrop {
            id: sidebarBackdrop
            sourceItem: contentScene; hideSource: true; registerAsDefault: false
            active: window.visible && window.visibility !== Window.Minimized && pageScene.visible
                && (sidebarPanel.canShowGlass || floatingHeader.visible)
                && !AppTheme.reduceTransparency && GraphicsInfo.api !== GraphicsInfo.Software
                && GraphicsInfo.api !== GraphicsInfo.Unknown && GraphicsInfo.api !== GraphicsInfo.Null
            resolutionScale: .5
            maximumTextureSize: 1024
            blur: available ? .45 : 0
        }
        // Display the content crop directly, without a full-page optical
        // surface or antialiased material boundary at the sidebar join.
        Item {
            x: 236; y: 0; width: parent.width - x; height: parent.height
            Rectangle { anchors.fill: parent; color: window.contentColor }
            ShaderEffectSource {
                anchors.fill: parent
                sourceItem: contentScene
                sourceRect: Qt.rect(236, 0, parent.width, parent.height)
                hideSource: true
                live: true
                recursive: false
                smooth: true
            }
        }
        Item {
            id: floatingHeader
            x: 236; y: 0; width: parent.width - x; height: 52
            visible: window.contentDestination !== "now" && window.contentDestination !== "onlineAlbum" && window.contentDestination !== "online"
            readonly property string heading: window.contentDestination === "bilibiliDiscover" ? Language.text("Discover", "发现")
                : window.contentDestination === "new" ? Language.text("Discover", "发现")
                : window.contentDestination === "personalHome" ? Language.text("Personal", "个人")
                : window.contentDestination === "localHome" ? Language.text("Local Music", "本地音乐")
                : window.contentDestination === "mediaHome" ? Language.text("Media Sources", "媒体源")
                : window.contentDestination === "folders" ? Language.text("Music folders", "音乐文件夹")
                : window.contentDestination === "sourceDemo" ? window.sourceLabel(window.sourcePrototypeEntry)
                : window.contentDestination === "albums" ? Language.text("Albums", "专辑")
                : window.contentDestination === "artists" ? Language.text("Artists", "艺术家") : window.pageTitle
            Item {
                anchors.fill: parent
                clip: true
                // One continuous material behind the window chrome and toolbar.
                // Crop the sampled surface's antialiased edge at this flush seam.
                // Keep the optical pass; only its transparent perimeter is outside the bar.
                LiquidSurface {
                    anchors.fill: parent; anchors.margins: -2; radius: 0
                    backdrop: sidebarBackdrop
                    tintColor: window.contentColor; tintStrength: .90
                    readability: 0; diffuseStrength: 0
                    blurStrength: .3; refractionStrength: 5; magnification: 1.025
                    reflectionStrength: 0; edgeShadeStrength: 0
                    rimColor: "transparent"
                }
            }
            LiquidOuterShadow {
                parent: appCanvas
                z: 9
                visible: floatingHeader.visible && headerActions.visible
                x: headerActionRow.x + headerActions.x
                y: headerActionRow.y + headerActions.y
                width: headerActions.width; height: headerActions.height
                radius: height / 2
                // Start the outer shadow at the glass silhouette, without a gap.
                outwardOffset: 0
                shadowColor: AppTheme.dark ? "#606064" : "#000000"
                shadowOpacity: .13
                softness: 12; spread: 32
                offset: Qt.vector2d(0, 0)
            }
            RowLayout {
                id: headerActionRow
                parent: appCanvas
                z: 10
                x: floatingHeader.x + 32; y: 0
                width: appCanvas.width - x - 106; height: floatingHeader.height
                visible: pageScene.visible && floatingHeader.visible
                enabled: window.destination !== "now"
                spacing: 24
                LiquidActionButton {
                    id: headerActions
                    shadowEnabled: false
                    Layout.preferredWidth: platformButton.visible ? 72 : 36
                    materialForm: false
                    Layout.preferredHeight: implicitHeight; Layout.alignment: Qt.AlignVCenter
                    topInset: 0; bottomInset: 0; leftInset: 0; rightInset: 0
                    backdrop: sidebarBackdrop; liquidIntensity: "strong"
                    scale: 1; hoverEnabled: false
                    leftPadding: 0; rightPadding: 0; topPadding: 0; bottomPadding: 0
                    visible: window.navigationArea === "discover" || window.navigationArea === "personal" || window.navigationArea === "local"
                    contentItem: RowLayout {
                        spacing: 0
                        Button {
                            id: headerSearchButton
                            Layout.preferredWidth: 36; Layout.minimumWidth: 0; Layout.fillHeight: true
                            padding: 0
                            enabled: window.selectedSource === "netease" || window.selectedSource === "bilibili" || window.selectedSource === "local"
                            Accessible.name: Language.text("Search", "搜索")
                            KosToolTip { target: headerSearchButton; text: Language.text("Search · Ctrl+F", "搜索 · Ctrl+F") }
                            Shortcut {
                                sequences: [StandardKey.Find]
                                enabled: headerSearchButton.visible && headerSearchButton.enabled
                                onActivated: headerSearchButton.clicked()
                            }
                            onClicked: searchPopup.open()
                            background: Rectangle { radius: height / 2; color: parent.hovered ? MusicColors.hoverFill : "transparent" }
                            contentItem: Item {
                                implicitWidth: 14; implicitHeight: 14
                                VectorIcon { anchors.centerIn: parent; width: 14; height: 14; name: "search"; size: 14; color: AppTheme.text }
                            }
                        }
                        Rectangle { visible: platformButton.visible; implicitWidth: 1; Layout.preferredHeight: 16; color: AppTheme.border }
                        Button {
                            id: platformButton
                            Layout.preferredWidth: 35; Layout.minimumWidth: 0; Layout.fillHeight: true
                            padding: 0
                            visible: window.navigationArea === "discover" || window.navigationArea === "personal" || window.navigationArea === "local"
                            enabled: window.navigationArea !== "local" || music.ready
                            Accessible.name: window.navigationArea === "local" ? Language.text("Import music", "导入音乐") : Language.text("Switch platform", "切换平台")
                            onClicked: { if (window.navigationArea === "local") folderDialog.open(); else platformMenu.openAtAnchor() }
                            LiquidPopover {
                                id: platformMenu
                                anchorItem: platformButton
                                sourceItem: window.musicPopupScene
                                LiquidPopoverItem { text: Language.text("NetEase Cloud Music", "网易云音乐"); onTriggered: window.selectSource("netease") }
                                LiquidPopoverItem { text: "Bilibili"; onTriggered: window.selectSource("bilibili") }
                            }
                            background: Rectangle { radius: height / 2; color: parent.hovered ? MusicColors.hoverFill : "transparent" }
                            contentItem: Item {
                                implicitWidth: 14; implicitHeight: 14
                                VectorIcon { anchors.centerIn: parent; width: 14; height: 14; name: window.navigationArea === "local" ? "folder" : "repeat"; size: 14; color: AppTheme.text }
                            }

                        }
                    }
                }
                Label { visible: window.contentDestination !== "new" && window.navigationArea !== "local"; text: floatingHeader.heading; elide: Text.ElideRight; color: AppTheme.text; font.pixelSize: 23; font.weight: Font.Bold }
                Item { Layout.fillWidth: true }
                Button {
                    id: headerAvatar
                    padding: 0
                    Layout.preferredWidth: 24; Layout.preferredHeight: 24
                    Layout.alignment: Qt.AlignVCenter
                    topInset: 0; bottomInset: 0; leftInset: 0; rightInset: 0
                    visible: floatingHeader.visible && (window.navigationArea === "discover" || window.navigationArea === "personal")
                    readonly property var account: window.onlineProvider === "bilibili" ? music.bilibili.account : music.account
                    readonly property bool signedIn: account.authenticated
                    Accessible.name: signedIn ? Language.text("Account", "账号") : Language.text("Sign in", "登录")
                    onClicked: {
                        window.openAccount()
                    }
                    background: Rectangle { radius: width / 2; color: AppTheme.dark ? "#48484a" : "#d4d4d8" }
                    contentItem: Item {
                        VectorIcon { anchors.centerIn: parent; size: 16; name: "person"; color: AppTheme.mutedText; visible: !avatarImage.visible || avatarImage.status !== Image.Ready }
                        Image {
                            id: avatarImage
                            anchors.fill: parent; source: headerAvatar.signedIn ? headerAvatar.account.avatarUrl : ""
                            sourceSize: Qt.size(48, 48)
                            visible: headerAvatar.signedIn && source.toString().length > 0
                            fillMode: Image.PreserveAspectCrop; asynchronous: true
                            layer.enabled: true
                            layer.effect: OpacityMask { maskSource: Rectangle { width: avatarImage.width; height: avatarImage.height; radius: width / 2 } }
                        }
                    }
                }
            }
            SearchDialog {
                id: searchPopup
                anchorItem: headerSearchButton
                sourceItem: window.musicPopupScene
                sourceId: window.selectedSource
                initialQuery: window.savedSourceSearch(window.selectedSource)
                onSearchRequested: query => {
                    window.rememberSourceSearch(window.selectedSource, query)
                    if (window.selectedSource === "local") {
                        music.setSearch(query); localPage.searchLibrary()
                        window.destination = "localHome"
                    } else if (window.selectedSource === "bilibili") {
                        bilibiliPage.queryText = query; music.bilibili.search(query)
                        window.destination = "bilibili"
                    } else if (window.selectedSource === "netease") {
                        onlinePage.queryText = query; music.searchOnline(query)
                        window.destination = "online"; window.selectedSourceEntry = "search"
                    }
                }
            }

        }
        // The compositor sees through this strip only. The full-resolution
        // content crop above stays opaque, including the toolbar.
        LiquidSidebarSurface {
            id: sidebarPanel
            width: 236; height: parent.height
            readonly property bool canShowGlass: visible && discover.sidebarContentVisible
            surfaceColor: window.shellColor
            backdrop: canShowGlass ? sidebarBackdrop : null
            allowUnblurredTint: true
            nativeBlur: KosSidebarBlur { enabled: !nowPlaying.visible }
        }
        // Keep the shared button's plain interaction states and use opaque text
        // for both checked and unchecked sidebar rows.
        component SidebarRow: MusicNavigationButton {
            id: nav
            Layout.fillWidth: true
            contentItem: Text {
                leftPadding: symbol.width + 10
                text: nav.text; font: nav.font; color: MusicColors.sidebarLabelPrimary
                verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight
                VectorIcon {
                    id: symbol
                    anchors.verticalCenter: parent.verticalCenter
                    name: nav.iconName; size: 16; color: nav.iconColor
                }
            }
        }
        // Fixed sidebar title shares the window-chrome row; navigation starts
        // immediately below it instead of carrying a second brand/logo row.
        Label {
            objectName: "musicSidebarTitle"
            x: MusicColors.sidebarPadding + MusicColors.sidebarControlInset
            y: 0; width: sidebarPanel.width - x - MusicColors.sidebarPadding; height: 35
            text: Language.text("Music", "音乐")
            color: MusicColors.sidebarLabelPrimary
            font.pixelSize: 15
            font.weight: Font.DemiBold
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        ColumnLayout {
            id: sidebarShell
            x: 0; y: 35; width: sidebarPanel.width; height: parent.height - y
            spacing: 0
            ScrollView {
                id: sidebar
                Layout.fillWidth: true; Layout.fillHeight: true
                contentWidth: availableWidth; clip: true
                ColumnLayout {
                    width: sidebar.availableWidth - 2 * MusicColors.sidebarPadding
                    x: MusicColors.sidebarPadding; spacing: MusicColors.sidebarRowGap
                    Label { text: Language.text("Online Music", "在线音乐"); color: MusicColors.sidebarLabelSecondary; font.pixelSize: MusicColors.sidebarCaptionSize; font.weight: Font.DemiBold; Layout.topMargin: MusicColors.sidebarGroupGap; Layout.leftMargin: MusicColors.sidebarControlInset }
                    SidebarRow { id: discoverNav; text: Language.text("Discover", "发现"); iconName: "music"; checked: window.navigationArea === "discover"; onClicked: window.openPrimary("discover") }
                    SidebarRow { text: Language.text("Personal", "个人"); iconName: "person"; checked: window.navigationArea === "personal"; onClicked: window.openPrimary("personal") }
                    Label { text: Language.text("Local & Sources", "本地与媒体源"); color: MusicColors.sidebarLabelSecondary; font.pixelSize: MusicColors.sidebarCaptionSize; font.weight: Font.DemiBold; Layout.topMargin: MusicColors.sidebarGroupGap; Layout.leftMargin: MusicColors.sidebarControlInset }
                    SidebarRow { text: Language.text("Local Music", "本地音乐"); iconName: "folder"; checked: window.navigationArea === "local"; onClicked: window.openPrimary("local") }
                    SidebarRow { text: Language.text("Media Sources", "媒体源"); iconName: "music_albums"; checked: window.navigationArea === "media"; onClicked: window.openPrimary("media") }
                    SidebarRow { Layout.topMargin: MusicColors.sidebarGroupGap; text: Language.text("Settings", "设置"); iconName: "settings"; checked: settingsLoader.item !== null && settingsLoader.item.visible; onClicked: window.openPrimary("settings") }
                    Item { implicitHeight: MusicColors.sidebarGroupGap }
                }
            }

        }

        }
        LiquidBackdrop { id: playerBackdrop; sourceItem: pageScene; registerAsDefault: false; active: window.visible && window.visibility !== Window.Minimized && pageScene.visible && !AppTheme.reduceTransparency && GraphicsInfo.api !== GraphicsInfo.Software; resolutionScale: 0.5; blur: available ? .19 : 0; maximumTextureSize: 1024 }
        PlayerBar { id: player; z: 12; visible: window.nowPlayingProgress < 1; opacity: 1 - window.nowPlayingProgress; enabled: window.destination !== "now"; anchors.bottom: parent.bottom; anchors.bottomMargin: 16
            width: Math.min(820, parent.width - 236 - 32); x: 236 + (parent.width - 236 - width) / 2
            backdrop: playerBackdrop; music: window.music; popupScene: window.musicPopupScene; queueDrawerOpen: queueDrawer.open; miniPlayerOpen: window.miniPlayerOpen
            onQueueRequested: queueDrawer.open = !queueDrawer.open; onNowPlayingRequested: window.destination = "now"; onMiniPlayerRequested: window.toggleMiniPlayer() }
        QueueDrawer {
            id: queueDrawer
            anchors.fill: parent
            z: 16
            music: window.music
            bottomClearance: player.height + 24
            onFullQueueRequested: { queueDrawer.open = false; window.navigate("queue", Language.text("Play queue", "播放队列")) }
            onContextMenuRequested: (anchor, localX, localY, spec) => trackContextMenu.openAt(anchor, localX, localY, spec)
        }
        Rectangle {
            id: toastPill
            property bool shown: false
            property string message: ""
            z: 18
            visible: opacity > 0.01 && window.nowPlayingProgress < 1
            opacity: shown ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: AppTheme.reduceMotion ? 0 : 180; easing.type: Easing.OutCubic } }
            x: 236 + (parent.width - 236 - width) / 2
            y: parent.height - window.playerContentInset - height - ((music.errorMessage.length > 0 || music.scanning) ? 38 : 10)
            width: Math.min(440, toastLabel.implicitWidth + 32)
            height: 34; radius: 17
            color: AppTheme.dark ? "#e62c2c2e" : "#e61c1c1e"
            border.width: 1; border.color: AppTheme.withAlpha("#ffffff", 0.14)
            Label {
                id: toastLabel
                anchors.centerIn: parent
                width: Math.min(408, implicitWidth)
                text: toastPill.message; textFormat: Text.PlainText
                elide: Text.ElideRight; color: "#ffffff"
                font.pixelSize: 12; font.weight: Font.Medium
            }
        }
        NowPlaying {
            lyricFontSize: userPreferences.lyricFontSize
            centerLyrics: userPreferences.centerLyrics
            lyricBlur: userPreferences.lyricBlur
            smoothLyrics: userPreferences.smoothLyrics
            showTranslation: userPreferences.showLyricTranslation
            showRomanization: userPreferences.showLyricRomanization
            popupScene: window.musicPopupScene
            id: nowPlaying; anchors.fill: parent
            z: 20
            visible: window.destination === "now" || window.nowPlayingProgress > 0
            enabled: window.destination === "now"
            opacity: window.nowPlayingProgress
            transformOrigin: Item.Bottom
            scale: .94 + .06 * window.nowPlayingProgress
            transform: Translate { y: (1 - window.nowPlayingProgress) * nowPlaying.height * .12 }
            music: window.music
            onCloseRequested: window.closeNowPlaying()
            onSaveToPlaylistRequested: window.openPlaylistPicker("current", 0)
            onMiniPlayerRequested: window.openMiniPlayer()
            onToggleTranslationRequested: userPreferences.showLyricTranslation = !userPreferences.showLyricTranslation
            onToggleRomanizationRequested: userPreferences.showLyricRomanization = !userPreferences.showLyricRomanization
            onMatchLyricsRequested: lyricMatchDialog.open()
        }
        WindowChrome { z: nowPlaying.visible ? 30 : 0; width: parent.width; height: floatingHeader.height; targetWindow: window }

    }
    TrackContextMenu {
        id: trackContextMenu
        music: window.music
        sourceItem: window.musicPopupScene
        onSaveToPlaylistRequested: (source, rowOrId) => window.openPlaylistPicker(source, rowOrId)
        onPartsRequested: (source, row) => window.openBilibiliParts(source, row)
    }
    BilibiliPartsDialog {
        id: bilibiliPartsDialog
        music: window.music
        onSaveToPlaylistRequested: (source, row) => window.openPlaylistPicker(source, row)
        onSignInRequested: { bilibiliPartsDialog.close(); window.openAccount() }
    }
    LyricMatchDialog {
        id: lyricMatchDialog
        music: window.music
    }
    LiquidBackdrop {
        id: popupBackdrop
        sourceItem: appCanvas
        registerAsDefault: false
        active: window.active && window.visible && window.visibility !== Window.Minimized && !AppTheme.reduceTransparency && GraphicsInfo.api !== GraphicsInfo.Software
        resolutionScale: 0.2
        maximumTextureSize: 384
        blur: available ? 0.85 : 0
    }
    SourceConnectionDialog {
        id: sourceConnectionDialog
        onUseExample: alias => {
            const aliases = Object.assign({}, window.demoMediaAliases)
            aliases[sourceId] = alias
            window.demoMediaAliases = aliases
        }
    }
    AccountDialog { id: accountDialog; account: music.account }
    Loader {
        id: settingsLoader
        active: false
        sourceComponent: Component {
            SettingsPage {
                parentWindow: window
                music: window.music
                preferences: userPreferences
                onClearSearchRequested: searchPopup.clearAllHistory()
            }
        }
    }
    Loader {
        id: miniPlayerLoader
        active: false
        sourceComponent: Component {
            MiniPlayer {
                mainWindow: window
                music: window.music
                preferences: userPreferences
                onRestoreMainRequested: if (!window.visible) window.showMainWindow()
                onSaveToPlaylistRequested: { window.showMainWindow(); window.openPlaylistPicker("current", 0) }
                onSettingsRequested: window.openSettings()
                onQuitRequested: window.quitApplication()
            }
        }
    }
    KosWindowResizeHandles { targetWindow: window }
    FolderDialog { id: folderDialog; title: Language.text("Import music folder", "导入音乐文件夹"); onAccepted: { window.openPrimary("local"); music.addLibraryFolder(selectedFolder.toString()) } }
    MusicDialog {
        id: playlistDialog; anchors.centerIn: parent; width: 360; modal: true; title: Language.text("New Playlist", "新建歌单"); standardButtons: Dialog.Ok | Dialog.Cancel
        onOpened: { playlistName.text = ""; playlistName.forceActiveFocus() }
        onClosed: playlistName.text = ""
        contentItem: MusicTextField { id: playlistName; placeholderText: Language.text("Playlist name", "歌单名称"); materialForm: true }
        onAccepted: { if (playlistName.text.trim()) music.createPlaylist(playlistName.text.trim()); playlistName.text = "" }
    }
    MusicDialog {
        id: addDialog; anchors.centerIn: parent; width: Math.min(400, window.width - 48); modal: true; title: Language.text("Save to local playlist", "保存到本机歌单"); standardButtons: Dialog.Close
        onOpened: { newPlaylistName.text = ""; newPlaylistName.forceActiveFocus() }
        onClosed: { newPlaylistName.text = ""; music.clearPreparedPlaylistTrack() }
        contentItem: ColumnLayout {
            spacing: 12
            Label { text: music.preparedPlaylistTitle; textFormat: Text.PlainText; color: AppTheme.text; font.weight: Font.DemiBold; Layout.fillWidth: true; elide: Text.ElideRight }
            RowLayout {
                Layout.fillWidth: true; spacing: 8
                MusicTextField {
                    id: newPlaylistName
                    Layout.fillWidth: true; Layout.minimumWidth: 0; implicitHeight: 30
                    materialForm: true; placeholderText: Language.text("New playlist name", "新歌单名称")
                    onAccepted: { if (text.trim().length > 0) { music.createPlaylist(text.trim()); text = "" } }
                }
                LiquidDialogButton { primaryAction: true; objectName: "reviewCreateLocalPlaylist"; text: Language.text("Create", "创建"); enabled: newPlaylistName.text.trim().length > 0; onClicked: { music.createPlaylist(newPlaylistName.text.trim()); newPlaylistName.text = "" } }
            }
            Label { visible: music.playlists.length === 0; Layout.fillWidth: true; text: Language.text("Create a playlist above, then choose it to save this song.", "先创建歌单，再选择歌单保存歌曲。"); color: AppTheme.mutedText; font.pixelSize: 12; wrapMode: Text.WordWrap }
            ScrollView {
                visible: music.playlists.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(220, playlistChoices.implicitHeight)
                contentWidth: availableWidth; clip: true
                ColumnLayout {
                    id: playlistChoices
                    width: parent.width; spacing: 4
                    Repeater {
                        model: music.playlists
                        delegate: MusicNavigationButton {
                            required property var modelData
                            required property int index
                            objectName: index === 0 ? "reviewSavePlaylistFirst" : ""
                            Layout.fillWidth: true; text: modelData.name
                            onClicked: music.savePreparedPlaylistTrack(modelData.id)
                        }
                    }
                }
            }
        }
    }
}
