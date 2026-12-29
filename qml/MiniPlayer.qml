import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import Kos.Ui
import "UiLanguage.mjs" as Language

ApplicationWindow {
    id: miniWindow
    required property var music
    required property var preferences
    property var mainWindow: null
    property bool queueExpanded: false
    property bool volumeExpanded: false
    property bool restoringPosition: false

    readonly property bool compactMode: preferences ? preferences.miniPlayerCompact : false
    readonly property bool alwaysOnTop: preferences ? preferences.miniPlayerAlwaysOnTop : true
    readonly property bool dark: AppTheme.dark
    readonly property color surfaceBg: dark ? "#1e1e22" : "#f5f5f7"
    readonly property color deckBg: dark ? "#242429" : "#ffffff"
    readonly property color queueBg: dark ? "#19191d" : "#f2f2f7"
    readonly property color hairline: dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.08)
    readonly property color outerBorder: dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.15)
    readonly property int targetWidth: compactMode ? 380 : 300
    readonly property int baseHeight: compactMode ? 84 : 384
    readonly property int queueHeight: queueExpanded ? 216 : 0
    readonly property int targetHeight: baseHeight + queueHeight

    signal restoreMainRequested()
    signal saveToPlaylistRequested()
    signal settingsRequested()
    signal quitRequested()

    function formatClock(ms) {
        const total = Math.max(0, Math.floor(Number(ms || 0) / 1000))
        const m = Math.floor(total / 60)
        const s = total % 60
        return m + ":" + (s < 10 ? "0" : "") + s
    }

    function open() {
        restoringPosition = true
        const sx = Screen.virtualX !== undefined ? Screen.virtualX : 0
        const sy = Screen.virtualY !== undefined ? Screen.virtualY : 0
        const maxX = sx + Math.max(0, Screen.width - targetWidth)
        const maxY = sy + Math.max(0, Screen.height - targetHeight)
        let nx = preferences && preferences.miniPlayerX >= 0
            ? preferences.miniPlayerX
            : sx + Screen.width - targetWidth - 36
        let ny = preferences && preferences.miniPlayerY >= 0
            ? preferences.miniPlayerY
            : sy + Math.max(40, Screen.height - 460)
        x = Math.max(sx, Math.min(maxX, nx))
        y = Math.max(sy, Math.min(maxY, ny))
        show()
        raise()
        requestActivate()
        Qt.callLater(() => { miniWindow.restoringPosition = false })
    }

    function focusConsumesSpace(item) {
        for (let node = item; node; node = node.parent) {
            if (node instanceof TextInput || node instanceof TextEdit
                    || node instanceof AbstractButton || node instanceof ComboBox
                    || node instanceof Slider || node instanceof LiquidSlider)
                return true
        }
        return false
    }

    onXChanged: {
        if (visible && !restoringPosition && preferences)
            preferences.miniPlayerX = Math.round(x)
    }
    onYChanged: {
        if (visible && !restoringPosition && preferences)
            preferences.miniPlayerY = Math.round(y)
    }

    onQueueExpandedChanged: {
        if (queueExpanded && music.queueIndex >= 0 && music.queueIndex < miniQueueList.count)
            Qt.callLater(() => miniQueueList.positionViewAtIndex(music.queueIndex, ListView.Center))
    }

    component OverlayCircleButton: AbstractButton {
        id: oBtn
        property string iconName: ""
        property bool iconFilled: false
        property int iconSize: 13
        property color iconColor: "#ffffff"
        property bool activeHighlight: false
        property string hint: Accessible.name
        implicitWidth: 26
        implicitHeight: 26
        hoverEnabled: true
        padding: 0
        KosToolTip { target: oBtn; text: oBtn.hint; hovered: oBtn.hovered }
        background: Rectangle {
            radius: height / 2
            color: oBtn.activeHighlight
                ? AppTheme.withAlpha(MusicColors.sidebarAccent, oBtn.hovered ? 0.96 : 0.85)
                : Qt.rgba(0, 0, 0, oBtn.down ? 0.62 : oBtn.hovered ? 0.50 : 0.34)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, oBtn.activeHighlight ? 0.28 : 0.16)
        }
        contentItem: Item {
            VectorIcon {
                anchors.centerIn: parent
                name: oBtn.iconName
                filled: oBtn.iconFilled
                size: oBtn.iconSize
                color: oBtn.iconColor
            }
        }
    }

    component MiniIconButton: AbstractButton {
        id: mBtn
        property string iconName: ""
        property bool iconFilled: false
        property int iconSize: 15
        property color iconColor: AppTheme.text
        property string hint: Accessible.name
        implicitWidth: 26
        implicitHeight: 26
        hoverEnabled: true
        padding: 0
        opacity: enabled ? 1 : 0.38
        KosToolTip { target: mBtn; text: mBtn.hint; hovered: mBtn.hovered }
        background: Rectangle {
            radius: height / 2
            color: mBtn.down
                ? AppTheme.withAlpha(AppTheme.text, 0.14)
                : mBtn.hovered ? MusicColors.hoverFill : "transparent"
        }
        contentItem: Item {
            VectorIcon {
                anchors.centerIn: parent
                name: mBtn.iconName
                filled: mBtn.iconFilled
                size: mBtn.iconSize
                color: mBtn.iconColor
            }
        }
    }

    visible: false
    transientParent: null
    flags: Qt.Window | Qt.FramelessWindowHint | (alwaysOnTop ? Qt.WindowStaysOnTopHint : 0)
    title: Language.text("KMusic MiniPlayer", "KMusic 迷你播放器")
    font.family: "Inter"
    font.pixelSize: 12
    color: surfaceBg
    width: targetWidth
    minimumWidth: targetWidth
    maximumWidth: targetWidth
    height: targetHeight
    minimumHeight: targetHeight
    maximumHeight: targetHeight

    onClosing: close => {
        if (mainWindow && mainWindow.quitting) {
            close.accepted = true
            return
        }
        close.accepted = false
        miniWindow.visible = false
        miniWindow.restoreMainRequested()
    }

    Shortcut {
        sequence: "Space"
        enabled: miniWindow.visible && !miniWindow.focusConsumesSpace(miniWindow.activeFocusItem)
        onActivated: miniWindow.music.togglePlayPause()
    }
    Shortcut {
        sequences: [StandardKey.Cancel, "Ctrl+Shift+M"]
        enabled: miniWindow.visible
        onActivated: {
            miniWindow.visible = false
            miniWindow.restoreMainRequested()
        }
    }

    Rectangle {
        id: frame
        anchors.fill: parent
        color: miniWindow.surfaceBg
        clip: true

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // ================================================================
            // Mode A: Cover Art MiniPlayer (300 x 384 base)
            // ================================================================
            Item {
                visible: !miniWindow.compactMode
                Layout.fillWidth: true
                Layout.preferredHeight: 384

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    // Top full-bleed draggable artwork stage (300 x 256)
                    Item {
                        id: artworkStage
                        Layout.fillWidth: true
                        Layout.preferredHeight: 256
                        clip: true

                        Rectangle {
                            anchors.fill: parent
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: miniWindow.dark ? "#2c2c34" : "#e7e7ee" }
                                GradientStop { position: 1.0; color: miniWindow.dark ? "#1f1f26" : "#d8d8e2" }
                            }
                            visible: miniWindow.music.currentArtworkUrl.length === 0
                            VectorIcon {
                                anchors.centerIn: parent
                                name: "music_note"
                                size: 64
                                color: miniWindow.dark ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0, 0, 0, 0.16)
                            }
                        }

                        Artwork {
                            anchors.fill: parent
                            visible: miniWindow.music.currentArtworkUrl.length > 0
                            source: miniWindow.music.currentArtworkUrl
                            title: miniWindow.music.currentTitle
                            radius: 0
                        }

                        DragHandler {
                            target: null
                            onActiveChanged: if (active) miniWindow.startSystemMove()
                        }

                        // Subtle top gradient scrim for legible floating action pills.
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            height: 44
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.42) }
                                GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.0) }
                            }
                        }

                        RowLayout {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 9
                            spacing: 6

                            OverlayCircleButton {
                                iconName: "arrow_up_left_arrow_down_right"
                                iconSize: 12
                                Accessible.name: Language.text("Return to KMusic", "返回主窗口")
                                onClicked: {
                                    miniWindow.visible = false
                                    miniWindow.restoreMainRequested()
                                }
                            }

                            OverlayCircleButton {
                                iconName: "rectangle_on_rectangle"
                                iconSize: 12
                                Accessible.name: Language.text("Compact mode", "精简条模式")
                                onClicked: miniWindow.preferences.miniPlayerCompact = true
                            }

                            OverlayCircleButton {
                                iconName: miniWindow.alwaysOnTop ? "pin_fill" : "pin"
                                iconFilled: miniWindow.alwaysOnTop
                                iconSize: 12
                                activeHighlight: miniWindow.alwaysOnTop
                                Accessible.name: miniWindow.alwaysOnTop
                                    ? Language.text("Unpin window", "取消置顶")
                                    : Language.text("Pin on top", "窗口置顶")
                                onClicked: miniWindow.preferences.miniPlayerAlwaysOnTop = !miniWindow.preferences.miniPlayerAlwaysOnTop
                            }

                            Item { Layout.fillWidth: true }

                            OverlayCircleButton {
                                iconName: "xmark"
                                iconSize: 10
                                Accessible.name: Language.text("Close MiniPlayer", "关闭迷你播放器")
                                onClicked: {
                                    miniWindow.visible = false
                                    miniWindow.restoreMainRequested()
                                }
                            }
                        }

                        // Subtle live lyric pill at bottom of artwork (supports bilingual line).
                        Rectangle {
                            id: lyricPill
                            readonly property bool hasTrans: miniWindow.preferences
                                && miniWindow.preferences.showLyricTranslation
                                && miniWindow.music.currentLyricTranslation.length > 0
                            visible: miniWindow.music.currentLyric.length > 0
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 10
                            width: Math.min(parent.width - 24, lyricPillCol.implicitWidth + 22)
                            height: hasTrans ? 38 : 24
                            radius: 12
                            color: Qt.rgba(0, 0, 0, 0.58)
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.14)
                            ColumnLayout {
                                id: lyricPillCol
                                anchors.centerIn: parent
                                spacing: 1
                                Label {
                                    Layout.maximumWidth: artworkStage.width - 46
                                    Layout.alignment: Qt.AlignHCenter
                                    text: miniWindow.music.currentLyric
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    horizontalAlignment: Text.AlignHCenter
                                    color: "#ffffff"
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                }
                                Label {
                                    visible: lyricPill.hasTrans
                                    Layout.maximumWidth: artworkStage.width - 46
                                    Layout.alignment: Qt.AlignHCenter
                                    text: miniWindow.music.currentLyricTranslation
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    horizontalAlignment: Text.AlignHCenter
                                    color: Qt.rgba(1, 1, 1, 0.78)
                                    font.pixelSize: 10
                                }
                            }
                        }
                    }

                    // Bottom control deck (300 x 128)
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 128
                        color: miniWindow.deckBg

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            height: 1
                            color: miniWindow.hairline
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            anchors.topMargin: 8
                            anchors.bottomMargin: 10
                            spacing: 4

                            // Interactive scrubber + elapsed / remaining clocks.
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                LiquidSlider {
                                    id: coverSeek
                                    Layout.fillWidth: true
                                    implicitHeight: 12
                                    trackHeight: 3
                                    thumbWidth: 10
                                    thumbHeight: 10
                                    showThumb: _hovered || _pressed
                                    materialForm: true
                                    enabled: miniWindow.music.seekable
                                    property real previewValue: -1
                                    value: previewValue >= 0 ? previewValue
                                        : (miniWindow.music.durationMs > 0 ? miniWindow.music.positionMs / miniWindow.music.durationMs : 0)
                                    accentColor: MusicColors.sidebarAccent
                                    onPreviewChanged: value => previewValue = value
                                    onCommitRequested: value => { miniWindow.music.seekFraction(value); previewValue = -1 }
                                    onCanceled: previewValue = -1
                                    Accessible.name: Language.text("Playback position", "播放进度")
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    Label {
                                        text: miniWindow.formatClock(miniWindow.music.positionMs)
                                        color: AppTheme.mutedText
                                        font.pixelSize: 10
                                    }
                                    Item { Layout.fillWidth: true }
                                    Label {
                                        text: miniWindow.music.durationMs > 0
                                            ? "−" + miniWindow.formatClock(miniWindow.music.durationMs - miniWindow.music.positionMs)
                                            : "—"
                                        color: AppTheme.mutedText
                                        font.pixelSize: 10
                                    }
                                }
                            }

                            // Track title, artist, favorite, and queue toggle.
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1
                                    Label {
                                        Layout.fillWidth: true
                                        text: miniWindow.music.currentTitle || Language.text("Nothing playing", "暂无播放")
                                        textFormat: Text.PlainText
                                        color: AppTheme.text
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }
                                    Label {
                                        Layout.fillWidth: true
                                        text: miniWindow.music.currentArtist || Language.text("Choose a song to begin", "选择歌曲开始播放")
                                        textFormat: Text.PlainText
                                        color: AppTheme.mutedText
                                        font.pixelSize: 11
                                        elide: Text.ElideRight
                                    }
                                }

                                MiniIconButton {
                                    iconName: "heart"
                                    iconFilled: miniWindow.music.currentFavorite
                                    iconColor: miniWindow.music.currentFavorite ? MusicColors.sidebarAccent : AppTheme.mutedText
                                    iconSize: 15
                                    enabled: miniWindow.music.currentTrackId > 0
                                    Accessible.name: miniWindow.music.currentFavorite
                                        ? Language.text("Remove favorite", "取消收藏")
                                        : Language.text("Add favorite", "加入收藏")
                                    onClicked: miniWindow.music.toggleTrackFavorite("current", 0)
                                }

                                Item {
                                    Layout.preferredWidth: 28
                                    Layout.preferredHeight: 26
                                    MiniIconButton {
                                        anchors.centerIn: parent
                                        iconName: "queueList"
                                        iconColor: miniWindow.queueExpanded ? MusicColors.sidebarAccent : AppTheme.text
                                        iconSize: 16
                                        Accessible.name: Language.text("Up Next", "待播清单")
                                        onClicked: miniWindow.queueExpanded = !miniWindow.queueExpanded
                                    }
                                    Rectangle {
                                        visible: miniWindow.music.queueModel.count > 0
                                        anchors.top: parent.top
                                        anchors.right: parent.right
                                        anchors.topMargin: -1
                                        anchors.rightMargin: -2
                                        height: 13
                                        width: Math.max(13, coverQBadge.implicitWidth + 5)
                                        radius: 7
                                        color: MusicColors.sidebarAccent
                                        Label {
                                            id: coverQBadge
                                            anchors.centerIn: parent
                                            text: miniWindow.music.queueModel.count > 99 ? "99+" : String(miniWindow.music.queueModel.count)
                                            color: "#ffffff"
                                            font.pixelSize: 9
                                            font.weight: Font.DemiBold
                                        }
                                    }
                                }
                            }

                            Item { Layout.fillHeight: true }

                            // Transport row (switches cleanly to inline volume strip when volumeExpanded).
                            RowLayout {
                                visible: !miniWindow.volumeExpanded
                                Layout.fillWidth: true
                                spacing: 6

                                MiniIconButton {
                                    iconName: "shuffle"
                                    iconSize: 14
                                    iconColor: miniWindow.music.shuffle ? MusicColors.sidebarAccent : AppTheme.mutedText
                                    Accessible.name: Language.text("Shuffle", "随机播放")
                                    onClicked: miniWindow.music.shuffle = !miniWindow.music.shuffle
                                }

                                Item { Layout.fillWidth: true }

                                MiniIconButton {
                                    iconName: "mediaPrevious"
                                    iconFilled: true
                                    iconSize: 18
                                    implicitWidth: 30
                                    implicitHeight: 30
                                    enabled: miniWindow.music.canGoPrevious
                                    Accessible.name: Language.text("Previous", "上一首")
                                    onClicked: miniWindow.music.previous()
                                }

                                AbstractButton {
                                    id: coverPlayBtn
                                    implicitWidth: 34
                                    implicitHeight: 34
                                    hoverEnabled: true
                                    enabled: miniWindow.music.currentTrackId > 0
                                    Accessible.name: Language.text("Play or pause", "播放或暂停")
                                    onClicked: miniWindow.music.togglePlayPause()
                                    background: Rectangle {
                                        radius: 17
                                        color: coverPlayBtn.enabled
                                            ? (coverPlayBtn.down ? Qt.darker(MusicColors.sidebarAccent, 1.15)
                                                : coverPlayBtn.hovered ? Qt.lighter(MusicColors.sidebarAccent, 1.07)
                                                : MusicColors.sidebarAccent)
                                            : (miniWindow.dark ? "#35353c" : "#dcdce2")
                                    }
                                    contentItem: Item {
                                        VectorIcon {
                                            anchors.centerIn: parent
                                            anchors.horizontalCenterOffset: miniWindow.music.playbackState === "Playing" ? 0 : 1
                                            name: miniWindow.music.playbackState === "Playing" ? "mediaPause" : "mediaPlay"
                                            filled: true
                                            size: 16
                                            color: coverPlayBtn.enabled ? "#ffffff" : AppTheme.mutedText
                                        }
                                    }
                                }

                                MiniIconButton {
                                    iconName: "mediaNext"
                                    iconFilled: true
                                    iconSize: 18
                                    implicitWidth: 30
                                    implicitHeight: 30
                                    enabled: miniWindow.music.canGoNext
                                    Accessible.name: Language.text("Next", "下一首")
                                    onClicked: miniWindow.music.next()
                                }

                                Item { Layout.fillWidth: true }

                                MiniIconButton {
                                    iconName: "repeat"
                                    iconSize: 14
                                    iconColor: miniWindow.music.repeatMode !== "none" ? MusicColors.sidebarAccent : AppTheme.mutedText
                                    Accessible.name: Language.text("Repeat mode", "循环模式")
                                    onClicked: miniWindow.music.repeatMode = miniWindow.music.repeatMode === "none"
                                        ? "playlist"
                                        : (miniWindow.music.repeatMode === "playlist" ? "track" : "none")
                                }

                                MiniIconButton {
                                    iconName: "volume"
                                    iconSize: 15
                                    iconColor: AppTheme.mutedText
                                    Accessible.name: Language.text("Volume", "音量")
                                    onClicked: miniWindow.volumeExpanded = true
                                }
                            }

                            // Inline collapsible volume strip inside control deck.
                            Rectangle {
                                visible: miniWindow.volumeExpanded
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                radius: 10
                                color: miniWindow.dark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.045)

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 6
                                    spacing: 6

                                    VectorIcon {
                                        name: "speaker_1"
                                        size: 13
                                        color: AppTheme.mutedText
                                    }
                                    LiquidSlider {
                                        Layout.fillWidth: true
                                        implicitHeight: 20
                                        trackHeight: 3
                                        thumbWidth: 14
                                        thumbHeight: 14
                                        materialForm: true
                                        value: miniWindow.music.volume
                                        accentColor: MusicColors.sidebarAccent
                                        onPreviewChanged: value => miniWindow.music.volume = value
                                        onCommitRequested: value => miniWindow.music.volume = value
                                        Accessible.name: Language.text("Volume", "音量")
                                    }
                                    VectorIcon {
                                        name: "speaker_3"
                                        size: 13
                                        color: AppTheme.mutedText
                                    }
                                    MiniIconButton {
                                        iconName: "xmark"
                                        iconSize: 10
                                        implicitWidth: 22
                                        implicitHeight: 22
                                        Accessible.name: Language.text("Done", "完成")
                                        onClicked: miniWindow.volumeExpanded = false
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ================================================================
            // Mode B: Compact Strip MiniPlayer (380 x 84 base)
            // ================================================================
            Item {
                visible: miniWindow.compactMode
                Layout.fillWidth: true
                Layout.preferredHeight: 84

                Rectangle {
                    anchors.fill: parent
                    color: miniWindow.deckBg
                }

                DragHandler {
                    target: null
                    onActiveChanged: if (active) miniWindow.startSystemMove()
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 10
                    anchors.topMargin: 10
                    anchors.bottomMargin: 12
                    spacing: 11

                    Item {
                        Layout.preferredWidth: 56
                        Layout.preferredHeight: 56
                        Artwork {
                            anchors.fill: parent
                            radius: 8
                            source: miniWindow.music.currentArtworkUrl
                            title: miniWindow.music.currentTitle
                        }
                        Rectangle {
                            anchors.fill: parent
                            radius: 8
                            color: "transparent"
                            border.width: 1
                            border.color: miniWindow.hairline
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: miniWindow.preferences.miniPlayerCompact = false
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Label {
                                    Layout.fillWidth: true
                                    text: miniWindow.music.currentTitle || Language.text("Nothing playing", "暂无播放")
                                    textFormat: Text.PlainText
                                    color: AppTheme.text
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                                Label {
                                    Layout.fillWidth: true
                                    text: miniWindow.music.currentArtist || Language.text("Choose a song to begin", "选择歌曲开始播放")
                                    textFormat: Text.PlainText
                                    color: AppTheme.mutedText
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }
                            }
                            MiniIconButton {
                                iconName: miniWindow.alwaysOnTop ? "pin_fill" : "pin"
                                iconFilled: miniWindow.alwaysOnTop
                                iconSize: 12
                                implicitWidth: 22
                                implicitHeight: 22
                                iconColor: miniWindow.alwaysOnTop ? MusicColors.sidebarAccent : AppTheme.mutedText
                                Accessible.name: miniWindow.alwaysOnTop
                                    ? Language.text("Unpin window", "取消置顶")
                                    : Language.text("Pin on top", "窗口置顶")
                                onClicked: miniWindow.preferences.miniPlayerAlwaysOnTop = !miniWindow.preferences.miniPlayerAlwaysOnTop
                            }
                            MiniIconButton {
                                iconName: "arrow_up_left_arrow_down_right"
                                iconSize: 12
                                implicitWidth: 22
                                implicitHeight: 22
                                Accessible.name: Language.text("Return to KMusic", "返回主窗口")
                                onClicked: {
                                    miniWindow.visible = false
                                    miniWindow.restoreMainRequested()
                                }
                            }
                            MiniIconButton {
                                iconName: "xmark"
                                iconSize: 10
                                implicitWidth: 22
                                implicitHeight: 22
                                Accessible.name: Language.text("Close MiniPlayer", "关闭迷你播放器")
                                onClicked: {
                                    miniWindow.visible = false
                                    miniWindow.restoreMainRequested()
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            MiniIconButton {
                                iconName: "mediaPrevious"
                                iconFilled: true
                                iconSize: 15
                                implicitWidth: 24
                                implicitHeight: 24
                                enabled: miniWindow.music.canGoPrevious
                                Accessible.name: Language.text("Previous", "上一首")
                                onClicked: miniWindow.music.previous()
                            }
                            MiniIconButton {
                                iconName: miniWindow.music.playbackState === "Playing" ? "mediaPause" : "mediaPlay"
                                iconFilled: true
                                iconSize: 16
                                implicitWidth: 26
                                implicitHeight: 24
                                iconColor: miniWindow.music.currentTrackId > 0 ? MusicColors.sidebarAccent : AppTheme.mutedText
                                enabled: miniWindow.music.currentTrackId > 0
                                Accessible.name: Language.text("Play or pause", "播放或暂停")
                                onClicked: miniWindow.music.togglePlayPause()
                            }
                            MiniIconButton {
                                iconName: "mediaNext"
                                iconFilled: true
                                iconSize: 15
                                implicitWidth: 24
                                implicitHeight: 24
                                enabled: miniWindow.music.canGoNext
                                Accessible.name: Language.text("Next", "下一首")
                                onClicked: miniWindow.music.next()
                            }
                            Item { Layout.fillWidth: true }
                            MiniIconButton {
                                iconName: "heart"
                                iconFilled: miniWindow.music.currentFavorite
                                iconSize: 13
                                implicitWidth: 24
                                implicitHeight: 24
                                iconColor: miniWindow.music.currentFavorite ? MusicColors.sidebarAccent : AppTheme.mutedText
                                enabled: miniWindow.music.currentTrackId > 0
                                Accessible.name: miniWindow.music.currentFavorite
                                    ? Language.text("Remove favorite", "取消收藏")
                                    : Language.text("Add favorite", "加入收藏")
                                onClicked: miniWindow.music.toggleTrackFavorite("current", 0)
                            }
                            MiniIconButton {
                                iconName: "queueList"
                                iconSize: 14
                                implicitWidth: 24
                                implicitHeight: 24
                                iconColor: miniWindow.queueExpanded ? MusicColors.sidebarAccent : AppTheme.text
                                Accessible.name: Language.text("Up Next", "待播清单")
                                onClicked: miniWindow.queueExpanded = !miniWindow.queueExpanded
                            }
                            MiniIconButton {
                                iconName: "rectangle_on_rectangle"
                                iconSize: 13
                                implicitWidth: 24
                                implicitHeight: 24
                                Accessible.name: Language.text("Cover art mode", "封面模式")
                                onClicked: miniWindow.preferences.miniPlayerCompact = false
                            }
                        }
                    }
                }

                // Ultra-slim interactive scrubber pinned to bottom edge.
                LiquidSlider {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: 4
                    anchors.rightMargin: 4
                    height: 8
                    trackHeight: 2
                    thumbWidth: 8
                    thumbHeight: 8
                    showThumb: _hovered || _pressed
                    materialForm: true
                    enabled: miniWindow.music.seekable
                    property real previewValue: -1
                    value: previewValue >= 0 ? previewValue
                        : (miniWindow.music.durationMs > 0 ? miniWindow.music.positionMs / miniWindow.music.durationMs : 0)
                    accentColor: MusicColors.sidebarAccent
                    onPreviewChanged: value => previewValue = value
                    onCommitRequested: value => { miniWindow.music.seekFraction(value); previewValue = -1 }
                    onCanceled: previewValue = -1
                    Accessible.name: Language.text("Playback position", "播放进度")
                }
            }

            // ================================================================
            // Shared Expandable Up Next Queue (height: 216)
            // ================================================================
            Rectangle {
                visible: miniWindow.queueExpanded
                Layout.fillWidth: true
                Layout.preferredHeight: 216
                color: miniWindow.queueBg

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: 1
                    color: miniWindow.hairline
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.topMargin: 1
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 12
                        Layout.rightMargin: 8
                        Layout.topMargin: 8
                        Layout.bottomMargin: 6
                        spacing: 6

                        Label {
                            text: Language.text("Up Next", "待播清单")
                            color: AppTheme.text
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }

                        Label {
                            Layout.fillWidth: true
                            text: miniWindow.music.queueModel.count > 0
                                ? Language.text("%1 songs", "%1 首").arg(miniWindow.music.queueModel.count)
                                : Language.text("Empty", "空")
                            color: AppTheme.mutedText
                            font.pixelSize: 11
                        }

                        MiniIconButton {
                            iconName: "trash"
                            iconSize: 12
                            implicitWidth: 24
                            implicitHeight: 24
                            enabled: miniWindow.music.queueModel.count > 0
                            iconColor: AppTheme.mutedText
                            Accessible.name: Language.text("Clear queue", "清空队列")
                            onClicked: miniWindow.music.clearQueue()
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.leftMargin: 12
                        Layout.rightMargin: 12
                        implicitHeight: 1
                        color: miniWindow.hairline
                    }

                    ListView {
                        id: miniQueueList
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        topMargin: 4
                        bottomMargin: 6
                        model: miniWindow.music.queueModel
                        ScrollBar.vertical: ScrollBar {}

                        delegate: Item {
                            id: mqRow
                            required property int index
                            required property double trackId
                            required property string title
                            required property string artist
                            required property string artworkUrl
                            required property string durationText
                            readonly property bool isCurrent: mqRow.index === miniWindow.music.queueIndex
                            width: miniQueueList.width
                            height: 42

                            HoverHandler { id: mqHover }

                            Rectangle {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                anchors.topMargin: 1
                                anchors.bottomMargin: 1
                                radius: 7
                                color: mqRow.isCurrent
                                    ? AppTheme.withAlpha(MusicColors.sidebarAccent, 0.13)
                                    : (mqHover.hovered ? MusicColors.hoverFill : "transparent")
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: miniWindow.music.playQueueRow(mqRow.index)
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 14
                                spacing: 8

                                Item {
                                    Layout.preferredWidth: 28
                                    Layout.preferredHeight: 28
                                    Artwork {
                                        anchors.fill: parent
                                        source: mqRow.artworkUrl
                                        title: mqRow.title
                                        radius: 5
                                    }
                                    Rectangle {
                                        visible: mqRow.isCurrent
                                        anchors.fill: parent
                                        radius: 5
                                        color: Qt.rgba(0, 0, 0, 0.36)
                                        VectorIcon {
                                            anchors.centerIn: parent
                                            name: "play_fill"
                                            filled: true
                                            size: 11
                                            color: "#ffffff"
                                        }
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1
                                    Label {
                                        Layout.fillWidth: true
                                        text: mqRow.title
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        font.pixelSize: 12
                                        font.weight: mqRow.isCurrent ? Font.DemiBold : Font.Medium
                                        color: mqRow.isCurrent ? MusicColors.sidebarAccent : AppTheme.text
                                    }
                                    Label {
                                        Layout.fillWidth: true
                                        text: mqRow.artist
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        font.pixelSize: 10
                                        color: AppTheme.mutedText
                                    }
                                }

                                Label {
                                    text: mqRow.durationText
                                    color: AppTheme.mutedText
                                    font.pixelSize: 10
                                }
                            }
                        }

                        Label {
                            anchors.centerIn: parent
                            visible: miniQueueList.count === 0
                            text: Language.text("Queue is empty", "队列为空")
                            color: AppTheme.mutedText
                            font.pixelSize: 12
                        }
                    }
                }
            }
        }

        // Crisp 1px outer frame border over non-composited X11 surfaces.
        Rectangle {
            anchors.fill: parent
            color: "transparent"
            border.width: 1
            border.color: miniWindow.outerBorder
        }
    }
}
