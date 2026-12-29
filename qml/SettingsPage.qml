import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import Kos.Ui
import "UiLanguage.mjs" as Language

ApplicationWindow {
    id: settingsWindow
    required property var music
    required property var preferences
    property var parentWindow: null
    property int activeTab: 0
    signal clearSearchRequested()

    readonly property Item musicPopupScene: settingsRoot
    readonly property bool dark: AppTheme.dark
    readonly property color toolbarTop: dark ? "#2F2F33" : "#F3F3F7"
    readonly property color toolbarBottom: dark ? "#27272A" : "#EAEAEF"
    readonly property color toolbarBorder: dark ? "#3E3E42" : "#D5D5DC"
    readonly property color canvasBg: dark ? "#1E1E1E" : "#F2F2F7"
    readonly property color cardBg: dark ? "#28282B" : "#FFFFFF"
    readonly property color rowSeparator: dark ? "#38383C" : "#E5E5EA"
    readonly property color outerBorder: dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.16)

    readonly property var tabs: [
        { id: "appearance", icon: "gear_alt", iconFilled: "gear_alt_fill", label: Language.text("Appearance", "外观") },
        { id: "playback", icon: "play_circle", iconFilled: "play_circle_fill", label: Language.text("Playback", "播放") },
        { id: "lyrics", icon: "quote_bubble", iconFilled: "quote_bubble_fill", label: Language.text("Lyrics", "歌词") },
        { id: "storage", icon: "archivebox", iconFilled: "archivebox_fill", label: Language.text("Storage", "存储") },
        { id: "about", icon: "info_circle", iconFilled: "info_circle_fill", label: Language.text("About", "关于") }
    ]

    readonly property int activePaneHeight: {
        switch (activeTab) {
        case 0: return appearancePane.implicitHeight
        case 1: return playbackPane.implicitHeight
        case 2: return lyricsPane.implicitHeight
        case 3: return storagePane.implicitHeight
        case 4: return aboutPane.implicitHeight
        default: return appearancePane.implicitHeight
        }
    }
    readonly property int maxWindowHeight: Math.max(420, Math.min(660, (Screen.height > 0 ? Screen.height : 900) - 80))
    readonly property int targetHeight: Math.max(300, Math.min(maxWindowHeight, Math.ceil(macToolbar.implicitHeight + activePaneHeight)))

    function open() {
        music.refreshAudioCache()
        if (!visible && parentWindow) {
            const screenX = Screen.virtualX !== undefined ? Screen.virtualX : 0
            const screenY = Screen.virtualY !== undefined ? Screen.virtualY : 0
            const maxX = screenX + Math.max(0, Screen.width - width)
            const maxY = screenY + Math.max(0, Screen.height - targetHeight)
            const centeredX = Math.round(parentWindow.x + (parentWindow.width - width) / 2)
            const centeredY = Math.round(parentWindow.y + (parentWindow.height - targetHeight) / 2)
            x = Math.max(screenX, Math.min(maxX, centeredX))
            y = Math.max(screenY, Math.min(maxY, centeredY))
        }
        show()
        raise()
        requestActivate()
    }

    function openTab(index) {
        activeTab = Math.max(0, Math.min(tabs.length - 1, index))
        open()
    }

    visible: false
    transientParent: parentWindow
    flags: Qt.Window | Qt.FramelessWindowHint
    title: Language.text("Settings — KMusic", "设置 — KMusic")
    font.family: "Inter"
    font.pixelSize: 13
    width: 560
    height: targetHeight
    minimumWidth: 500
    minimumHeight: 320
    color: canvasBg

    Behavior on height {
        enabled: settingsWindow.visible && !AppTheme.reduceMotion
        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
    }

    onClosing: close => {
        close.accepted = false
        visible = false
    }

    Shortcut { sequences: [StandardKey.Cancel, StandardKey.Close]; onActivated: settingsWindow.visible = false }
    Shortcut { sequence: "Ctrl+1"; onActivated: settingsWindow.activeTab = 0 }
    Shortcut { sequence: "Ctrl+2"; onActivated: settingsWindow.activeTab = 1 }
    Shortcut { sequence: "Ctrl+3"; onActivated: settingsWindow.activeTab = 2 }
    Shortcut { sequence: "Ctrl+4"; onActivated: settingsWindow.activeTab = 3 }
    Shortcut { sequence: "Ctrl+5"; onActivated: settingsWindow.activeTab = 4 }

    component MacSettingsGroup: SettingsGroup {
        backgroundColor: settingsWindow.cardBg
        titleColor: AppTheme.mutedText
        titleSpacing: 6
        cornerRadius: 10
        verticalPadding: 2
        titleFont.pixelSize: 12
        titleFont.weight: Font.DemiBold
        Component.onCompleted: {
            background.border.width = 1
            background.border.color = Qt.binding(() => settingsWindow.rowSeparator)
        }
    }

    component MacSettingsItem: SettingsItem {
        titleColor: AppTheme.text
        descriptionColor: AppTheme.mutedText
        separatorColor: settingsWindow.rowSeparator
        minimumRowHeight: 34
        horizontalPadding: 14
        verticalPadding: 6
    }

    component CompactActionButton: MusicActionButton {
        implicitHeight: 24
        cornerRadius: 6
        leftPadding: 10
        rightPadding: 10
        topPadding: 0
        bottomPadding: 0
        font.pixelSize: 12
    }

    component Note: Label {
        Layout.fillWidth: true
        Layout.leftMargin: 6
        Layout.rightMargin: 6
        wrapMode: Text.WordWrap
        font.pixelSize: 12
        color: AppTheme.mutedText
    }

    component TopTabButton: Item {
        id: tabItem
        required property int tabIndex
        required property var tabData
        readonly property bool selected: settingsWindow.activeTab === tabIndex

        implicitWidth: Math.max(76, tabLabel.implicitWidth + 24)
        implicitHeight: 50
        activeFocusOnTab: true
        Accessible.role: Accessible.PageTab
        Accessible.name: tabData.label

        // Subtle bottom contact shadow for the elevated active pill in light mode
        Rectangle {
            visible: tabItem.selected && !settingsWindow.dark
            x: 1; y: 2
            width: parent.width - 2
            height: parent.height - 1
            radius: 10
            color: Qt.rgba(0, 0, 0, 0.06)
        }

        Rectangle {
            anchors.fill: parent
            radius: 10
            color: tabItem.selected
                ? (settingsWindow.dark ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(1, 1, 1, 0.92))
                : tabArea.containsMouse
                    ? (settingsWindow.dark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.045))
                    : "transparent"
            border.width: tabItem.activeFocus ? 2 : (tabItem.selected ? 1 : 0)
            border.color: tabItem.activeFocus
                ? AppTheme.focusRing
                : (settingsWindow.dark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.08))
        }

        Column {
            anchors.centerIn: parent
            spacing: 3
            VectorIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: tabItem.selected ? tabItem.tabData.iconFilled : tabItem.tabData.icon
                size: 19
                color: tabItem.selected ? MusicColors.sidebarAccent : AppTheme.mutedText
            }
            Label {
                id: tabLabel
                anchors.horizontalCenter: parent.horizontalCenter
                text: tabItem.tabData.label
                font.pixelSize: 11
                font.weight: tabItem.selected ? Font.DemiBold : Font.Normal
                color: tabItem.selected ? AppTheme.text : AppTheme.mutedText
            }
        }

        MouseArea {
            id: tabArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                settingsWindow.activeTab = tabItem.tabIndex
                tabItem.forceActiveFocus(Qt.MouseFocusReason)
            }
        }

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                settingsWindow.activeTab = tabItem.tabIndex
                event.accepted = true
            }
        }
    }

    Item {
        id: settingsRoot
        anchors.fill: parent

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // Unified macOS 27 toolbar with centered title, right traffic lights, and elevated tab pills
            Rectangle {
                id: macToolbar
                objectName: "kmusicSettingsToolbar"
                Layout.fillWidth: true
                implicitHeight: 88
                gradient: Gradient {
                    GradientStop { position: 0.0; color: settingsWindow.toolbarTop }
                    GradientStop { position: 1.0; color: settingsWindow.toolbarBottom }
                }

                // Top inner specular highlight
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: 1
                    color: Qt.rgba(1, 1, 1, settingsWindow.dark ? 0.08 : 0.85)
                }

                // Drag handle behind toolbar controls
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton
                    onPressed: settingsWindow.startSystemMove()
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    anchors.topMargin: 6
                    anchors.bottomMargin: 8
                    spacing: 4

                    // Row 1: Titlebar strip
                    RowLayout {
                        Layout.fillWidth: true
                        implicitHeight: 24
                        spacing: 8

                        // Balancing left spacer to keep the title optically centered
                        Item {
                            implicitWidth: trafficLights.implicitWidth
                            implicitHeight: 1
                        }

                        Label {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: settingsWindow.tabs[settingsWindow.activeTab].label
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: AppTheme.text
                            elide: Text.ElideRight
                        }

                        Row {
                            id: trafficLights
                            spacing: 8
                            Layout.alignment: Qt.AlignVCenter
                            HoverHandler { id: trafficHover }

                            Repeater {
                                model: [
                                    { action: "minimize", fill: "#ffbf18", icon: "minus", name: Language.text("Minimize", "最小化") },
                                    { action: "close", fill: "#ff5f57", icon: "xmark", name: Language.text("Close", "关闭") }
                                ]
                                delegate: AbstractButton {
                                    id: lightBtn
                                    required property var modelData
                                    implicitWidth: 13
                                    implicitHeight: 13
                                    hoverEnabled: true
                                    focusPolicy: Qt.StrongFocus
                                    Accessible.name: modelData.name
                                    onClicked: {
                                        if (modelData.action === "minimize") settingsWindow.showMinimized()
                                        else settingsWindow.visible = false
                                    }
                                    background: Rectangle {
                                        anchors.centerIn: parent
                                        width: 13; height: 13; radius: 6.5
                                        color: lightBtn.modelData.fill
                                        border.width: lightBtn.activeFocus ? 2 : 1
                                        border.color: lightBtn.activeFocus ? AppTheme.focusRing : Qt.darker(color, 1.24)
                                        scale: lightBtn.down ? 0.90 : 1.0
                                        Behavior on scale { NumberAnimation { duration: AppTheme.reduceMotion ? 0 : 90 } }
                                        VectorIcon {
                                            anchors.centerIn: parent
                                            size: 8
                                            name: lightBtn.modelData.icon
                                            color: "#2b1a00"
                                            opacity: trafficHover.hovered || lightBtn.activeFocus ? 0.72 : 0
                                            Behavior on opacity { NumberAnimation { duration: AppTheme.reduceMotion ? 0 : 100 } }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Row 2: Centered macOS 27 preference tabs
                    Row {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 6

                        Repeater {
                            model: settingsWindow.tabs
                            delegate: TopTabButton {
                                required property var modelData
                                required property int index
                                objectName: "kmusicSettingsTab_" + modelData.id
                                tabIndex: index
                                tabData: modelData
                            }
                        }
                    }
                }

                // Bottom hairline separator
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 1
                    color: settingsWindow.toolbarBorder
                }
            }

            // Grouped Settings content area
            ScrollView {
                id: contentScroll
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: availableWidth
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                StackLayout {
                    width: contentScroll.availableWidth
                    currentIndex: settingsWindow.activeTab

                    // Tab 0: Appearance
                    Item {
                        id: appearancePane
                        Layout.fillWidth: true
                        implicitHeight: appearanceCol.implicitHeight + 36

                        ColumnLayout {
                            id: appearanceCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 18
                            spacing: 14

                            MacSettingsGroup {
                                title: Language.text("Interface", "界面与主题")
                                MacSettingsItem {
                                    title: Language.text("Language", "语言")
                                    MusicSelect {
                                        model: [Language.text("Follow system", "跟随系统"), "English", "简体中文"]
                                        currentIndex: Math.max(0, ["system", "en", "zh_CN"].indexOf(languagePreferences.selection))
                                        onActivated: index => languagePreferences.selection = ["system", "en", "zh_CN"][index]
                                    }
                                }
                                MacSettingsItem {
                                    title: Language.text("Appearance", "外观")
                                    MusicSelect {
                                        model: [Language.text("System", "跟随系统"), Language.text("Light", "浅色"), Language.text("Dark", "深色")]
                                        currentIndex: Math.max(0, ["system", "light", "dark"].indexOf(AppTheme.appearanceMode))
                                        onActivated: index => AppTheme.appearanceMode = ["system", "light", "dark"][index]
                                    }
                                }
                            }

                            MacSettingsGroup {
                                title: Language.text("Window & Motion", "窗口与动效")
                                MacSettingsItem {
                                    title: Language.text("Reduce motion", "减少动画")
                                    MusicSettingsSwitch {
                                        checked: AppTheme.reduceMotion
                                        onToggled: checked => AppTheme.reduceMotion = checked
                                    }
                                }
                                MacSettingsItem {
                                    title: Language.text("Remember window size", "记住窗口大小")
                                    MusicSettingsSwitch {
                                        checked: settingsWindow.preferences.rememberWindowSize
                                        onToggled: checked => settingsWindow.preferences.rememberWindowSize = checked
                                    }
                                }
                            }

                            MacSettingsGroup {
                                title: Language.text("System Tray & MiniPlayer", "系统托盘与迷你播放器")
                                MacSettingsItem {
                                    title: Language.text("Show system tray icon", "显示系统托盘图标")
                                    MusicSettingsSwitch {
                                        checked: settingsWindow.preferences.systemTrayEnabled
                                        onToggled: checked => settingsWindow.preferences.systemTrayEnabled = checked
                                    }
                                }
                                MacSettingsItem {
                                    title: Language.text("Close window to system tray", "关闭窗口时最小化到托盘")
                                    description: Language.text("Keep playback running in the background when closing the main window.", "关闭主窗口时保持后台播放，可从系统托盘重新打开。")
                                    MusicSettingsSwitch {
                                        enabled: settingsWindow.preferences.systemTrayEnabled
                                        checked: settingsWindow.preferences.closeToTray
                                        onToggled: checked => settingsWindow.preferences.closeToTray = checked
                                    }
                                }
                                MacSettingsItem {
                                    title: Language.text("MiniPlayer always on top", "迷你播放器窗口置顶")
                                    MusicSettingsSwitch {
                                        checked: settingsWindow.preferences.miniPlayerAlwaysOnTop
                                        onToggled: checked => settingsWindow.preferences.miniPlayerAlwaysOnTop = checked
                                    }
                                }
                                MacSettingsItem {
                                    title: Language.text("Hide main window in MiniPlayer", "开启迷你播放器时隐藏主窗口")
                                    MusicSettingsSwitch {
                                        checked: settingsWindow.preferences.hideMainOnMiniPlayer
                                        onToggled: checked => settingsWindow.preferences.hideMainOnMiniPlayer = checked
                                    }
                                }
                            }
                        }
                    }

                    // Tab 1: Playback
                    Item {
                        id: playbackPane
                        Layout.fillWidth: true
                        implicitHeight: playbackCol.implicitHeight + 36

                        ColumnLayout {
                            id: playbackCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 18
                            spacing: 14

                            MacSettingsGroup {
                                title: Language.text("Streaming & Audio", "在线音质")
                                MacSettingsItem {
                                    title: Language.text("NetEase streaming quality", "网易云播放音质")
                                    description: Language.text("Subject to track availability and your NetEase account permissions.", "实际音质取决于歌曲和网易云账号权限。")
                                    MusicSelect {
                                        readonly property var qualities: ["128k", "320k", "flac", "flac24bit"]
                                        model: ["128 kbps", "320 kbps", Language.text("Lossless", "无损"), "Hi-Res"]
                                        currentIndex: Math.max(0, qualities.indexOf(settingsWindow.music.onlineQuality))
                                        onActivated: index => settingsWindow.music.onlineQuality = qualities[index]
                                    }
                                }
                            }

                            MacSettingsGroup {
                                title: Language.text("Startup", "启动行为")
                                MacSettingsItem {
                                    title: Language.text("Restore last playback", "恢复上次播放")
                                    description: Language.text("Restore the queue, track and position on next launch, without playing automatically.", "下次启动恢复队列、歌曲和进度，默认不自动播放。")
                                    MusicSettingsSwitch {
                                        checked: settingsWindow.music.restorePlayback
                                        onToggled: checked => settingsWindow.music.restorePlayback = checked
                                    }
                                }
                                MacSettingsItem {
                                    title: Language.text("Play automatically on startup", "启动时自动播放")
                                    MusicSettingsSwitch {
                                        enabled: settingsWindow.music.restorePlayback
                                        checked: settingsWindow.music.startupAutoplay
                                        onToggled: checked => settingsWindow.music.startupAutoplay = checked
                                    }
                                }
                            }
                        }
                    }

                    // Tab 2: Lyrics
                    Item {
                        id: lyricsPane
                        Layout.fillWidth: true
                        implicitHeight: lyricsCol.implicitHeight + 36

                        ColumnLayout {
                            id: lyricsCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 18
                            spacing: 14

                            MacSettingsGroup {
                                title: Language.text("Typography", "排版")
                                MacSettingsItem {
                                    title: Language.text("Font size", "字体大小")
                                    MusicSelect {
                                        readonly property var sizes: [21, 25, 29, 33]
                                        model: ["21 px", "25 px", "29 px", "33 px"]
                                        currentIndex: Math.max(0, sizes.indexOf(settingsWindow.preferences.lyricFontSize))
                                        onActivated: index => settingsWindow.preferences.lyricFontSize = sizes[index]
                                    }
                                }
                                MacSettingsItem {
                                    title: Language.text("Alignment", "对齐方式")
                                    MusicSelect {
                                        model: [Language.text("Left", "左对齐"), Language.text("Center", "居中")]
                                        currentIndex: settingsWindow.preferences.centerLyrics ? 1 : 0
                                        onActivated: index => settingsWindow.preferences.centerLyrics = index === 1
                                    }
                                }
                            }

                            MacSettingsGroup {
                                title: Language.text("Effects", "视觉效果")
                                MacSettingsItem {
                                    title: Language.text("Blur inactive lines", "模糊非当前歌词")
                                    MusicSettingsSwitch {
                                        checked: settingsWindow.preferences.lyricBlur
                                        onToggled: checked => settingsWindow.preferences.lyricBlur = checked
                                    }
                                }
                                MacSettingsItem {
                                    title: Language.text("Smooth lyric scrolling", "平滑滚动歌词")
                                    description: Language.text("Reduce motion takes priority when enabled.", "开启减少动画时优先遵循减少动画设置。")
                                    MusicSettingsSwitch {
                                        checked: settingsWindow.preferences.smoothLyrics
                                        onToggled: checked => settingsWindow.preferences.smoothLyrics = checked
                                    }
                                }
                            }

                            MacSettingsGroup {
                                title: Language.text("Translation & Matching", "双语与匹配")
                                MacSettingsItem {
                                    title: Language.text("Show lyric translation", "显示歌词翻译")
                                    MusicSettingsSwitch {
                                        checked: settingsWindow.preferences.showLyricTranslation
                                        onToggled: checked => settingsWindow.preferences.showLyricTranslation = checked
                                    }
                                }
                                MacSettingsItem {
                                    title: Language.text("Show pronunciation / romaji", "显示音译 / 罗马音")
                                    MusicSettingsSwitch {
                                        checked: settingsWindow.preferences.showLyricRomanization
                                        onToggled: checked => settingsWindow.preferences.showLyricRomanization = checked
                                    }
                                }
                                MacSettingsItem {
                                    title: Language.text("Auto-match lyrics for Bilibili & local tracks", "自动为 Bilibili 与本地歌曲匹配歌词")
                                    description: Language.text("Cleans upload tags and searches NetEase when no local or embedded lyrics exist.", "当无本地或内嵌歌词时，清理标题噪音并自动从网易云匹配歌词。")
                                    MusicSettingsSwitch {
                                        checked: settingsWindow.music.autoMatchLyrics
                                        onToggled: checked => settingsWindow.music.autoMatchLyrics = checked
                                    }
                                }
                            }
                        }
                    }

                    // Tab 3: Storage
                    Item {
                        id: storagePane
                        Layout.fillWidth: true
                        implicitHeight: storageCol.implicitHeight + 36

                        ColumnLayout {
                            id: storageCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 18
                            spacing: 14

                            MacSettingsGroup {
                                title: Language.text("Local Data", "本机数据")
                                MacSettingsItem {
                                    title: Language.text("Search history", "搜索历史")
                                    description: Language.text("Saved on this device, separately for each source.", "保存在本机，各来源分别记录。")
                                    CompactActionButton {
                                        text: Language.text("Clear", "清空")
                                        onClicked: clearHistory.open()
                                    }
                                }
                                MacSettingsItem {
                                    title: Language.text("Completed audio cache", "已完成的音频缓存")
                                    description: (settingsWindow.music.audioCacheBytes / 1048576).toFixed(1) + " MB · " + Language.text("Local music, artwork and playlists are kept.", "保留本地音乐、封面和歌单。")
                                    CompactActionButton {
                                        text: Language.text("Clear", "清理")
                                        enabled: settingsWindow.music.audioCacheBytes > 0
                                        onClicked: clearCache.open()
                                    }
                                }
                            }

                            Note {
                                text: settingsWindow.music.cacheCleanupMessage
                                visible: text.length > 0
                            }
                        }
                    }

                    // Tab 4: About
                    Item {
                        id: aboutPane
                        Layout.fillWidth: true
                        implicitHeight: aboutCol.implicitHeight + 36

                        ColumnLayout {
                            id: aboutCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 18
                            spacing: 14

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: aboutCardInner.implicitHeight + 40
                                radius: 10
                                color: settingsWindow.cardBg
                                border.width: 1
                                border.color: settingsWindow.rowSeparator

                                ColumnLayout {
                                    id: aboutCardInner
                                    anchors.centerIn: parent
                                    spacing: 6

                                    Rectangle {
                                        Layout.alignment: Qt.AlignHCenter
                                        Layout.preferredWidth: 48
                                        Layout.preferredHeight: 48
                                        radius: 12
                                        color: "#fa233b"

                                        VectorIcon {
                                            anchors.centerIn: parent
                                            name: "music_note_2"
                                            size: 26
                                            color: "#ffffff"
                                        }
                                    }

                                    Label {
                                        Layout.alignment: Qt.AlignHCenter
                                        Layout.topMargin: 4
                                        text: "KMusic"
                                        font.pixelSize: 17
                                        font.weight: Font.Bold
                                        color: AppTheme.text
                                    }

                                    Label {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: Language.text("Version %1", "版本 %1").arg(Qt.application.version)
                                        font.pixelSize: 12
                                        color: AppTheme.mutedText
                                    }

                                    Label {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: Language.text("Native NextKde Music Player", "NextKde 原生音乐播放器")
                                        font.pixelSize: 12
                                        color: AppTheme.mutedText
                                    }
                                }
                            }

                            MacSettingsGroup {
                                title: Language.text("Links", "相关链接")
                                MacSettingsItem {
                                    title: Language.text("Project repository", "项目仓库")
                                    CompactActionButton {
                                        text: Language.text("Open", "打开")
                                        onClicked: Qt.openUrlExternally("https://github.com/NextKde/NkMusic")
                                    }
                                }
                                MacSettingsItem {
                                    title: Language.text("License", "开源许可证")
                                    CompactActionButton {
                                        text: Language.text("View", "查看")
                                        onClicked: Qt.openUrlExternally("https://github.com/NextKde/NkMusic/blob/main/LICENSE")
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Crisp 1px outer window frame
        Rectangle {
            anchors.fill: parent
            color: "transparent"
            border.width: 1
            border.color: settingsWindow.outerBorder
            z: 100
        }

        KosWindowResizeHandles {
            targetWindow: settingsWindow
            z: 101
        }
    }

    MusicDialog {
        id: clearCache
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: 380
        modal: true
        dim: true
        standardButtons: Dialog.Ok | Dialog.Cancel
        title: Language.text("Clear audio cache?", "清理音频缓存？")
        contentItem: Label {
            text: Language.text("Only completed audio cache is removed. Active files and downloads are kept; songs may need to download again.", "仅删除已完成的音频缓存，保留正在使用和下载中的文件；之后播放可能需要重新下载。")
            wrapMode: Text.WordWrap
            color: AppTheme.text
        }
        onAccepted: settingsWindow.music.clearAudioCache()
    }

    MusicDialog {
        id: clearHistory
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: 380
        modal: true
        dim: true
        standardButtons: Dialog.Ok | Dialog.Cancel
        title: Language.text("Clear search history?", "清空搜索历史？")
        contentItem: Label {
            text: Language.text("Clears local and online search history on this device. Music and playlists are kept.", "清空此设备的本地及在线搜索历史，保留音乐和歌单。")
            wrapMode: Text.WordWrap
            color: AppTheme.text
        }
        onAccepted: settingsWindow.clearSearchRequested()
    }
}
