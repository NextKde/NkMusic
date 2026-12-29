import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Kos.Ui
import "UiLanguage.mjs" as Language
Pane {
    id: bar
    required property var music
    property real lastCommittedSeek: -1
    property bool queueDrawerOpen: false
    property bool miniPlayerOpen: false
    property Item popupScene: null
    signal queueRequested()
    signal nowPlayingRequested()
    signal miniPlayerRequested()
    property LiquidBackdrop backdrop: null
    readonly property real radius: height / 2
    readonly property bool sampling: playerSurface.sampling
    function sleepCountdown(sec) {
        const s = Math.max(0, Math.floor(sec))
        const m = Math.floor(s / 60)
        const r = s % 60
        return m + ":" + (r < 10 ? "0" : "") + r
    }
    height: 52; padding: 8
    background: LiquidPanelSurface {
        id: playerSurface
        cornerRadius: bar.radius
        backdrop: bar.backdrop
    }
    function reviewState() {
        return { sampling: bar.sampling, seekValue: seekSlider.value, volume: volumeSlider.value,
            playHovered: playAction.hovered, playDown: playAction.down, playVisualFocus: playAction.visualFocus,
            playContentScale: playAction.scale, playLensExpansion: playAction.opticalExpansion,
            playRefraction: playAction.opticalRefraction, playMagnification: playAction.opticalMagnification,
            lastCommittedSeek: lastCommittedSeek, seekable: bar.music.seekable, volumePopup: volumePopup.opened }
    }
    RowLayout {
        anchors.fill: parent; spacing: 12
        RowLayout {
            Layout.preferredWidth: 164; Layout.maximumWidth: 164
            Layout.alignment: Qt.AlignVCenter; spacing: 5
            MusicActionButton { backdrop: null; iconOnly: true; iconName: "shuffle"; implicitWidth: 24; implicitHeight: 26; flat: true; checked: bar.music.shuffle; onClicked: bar.music.shuffle = !bar.music.shuffle; Accessible.name: Language.text("Shuffle", "随机播放"); hint: Accessible.name }
            MusicActionButton { backdrop: null; iconOnly: true; iconName: "mediaPrevious"; iconFilled: true; iconSize: 20; iconColor: AppTheme.text; implicitWidth: 28; implicitHeight: 26; flat: true; enabled: bar.music.canGoPrevious; onClicked: bar.music.previous(); Accessible.name: Language.text("Previous", "上一首"); hint: Accessible.name }
            MusicActionButton { id: playAction; backdrop: null; objectName: "reviewPlayerPlay"; iconOnly: true; iconName: bar.music.playbackState === "Playing" ? "mediaPause" : "mediaPlay"; iconFilled: true; iconSize: 20; iconColor: AppTheme.text; implicitWidth: 30; implicitHeight: 28; flat: true; enabled: bar.music.currentTrackId > 0; onClicked: bar.music.togglePlayPause(); Accessible.name: Language.text("Play or pause", "播放或暂停"); hint: Accessible.name }
            MusicActionButton { backdrop: null; iconOnly: true; iconName: "mediaNext"; iconFilled: true; iconSize: 20; iconColor: AppTheme.text; implicitWidth: 28; implicitHeight: 26; flat: true; enabled: bar.music.canGoNext; onClicked: bar.music.next(); Accessible.name: Language.text("Next", "下一首"); hint: Accessible.name }
            MusicActionButton { backdrop: null; iconOnly: true; iconName: "repeat"; implicitWidth: 24; implicitHeight: 26; flat: true; checked: bar.music.repeatMode !== "none"; onClicked: bar.music.repeatMode = bar.music.repeatMode === "none" ? "playlist" : bar.music.repeatMode === "playlist" ? "track" : "none"; Accessible.name: Language.text("Repeat mode", "循环模式"); hint: bar.music.repeatMode === "track" ? Language.text("Repeat one", "单曲循环") : bar.music.repeatMode === "playlist" ? Language.text("Repeat all", "列表循环") : Language.text("Repeat off", "关闭循环") }
        }
        Item {
            Layout.fillWidth: true; Layout.minimumWidth: 180; Layout.fillHeight: true
            RowLayout {
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                anchors.topMargin: -2
                height: 30; spacing: 8
                TapHandler { onTapped: bar.nowPlayingRequested() }
                Artwork { source: bar.music.currentArtworkUrl; title: bar.music.currentTitle; Layout.preferredWidth: 30; Layout.preferredHeight: 30; radius: 4 }
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 2
                    Label { textFormat: Text.PlainText; text: bar.music.currentTitle || Language.text("Nothing playing", "暂无播放"); Layout.fillWidth: true; elide: Text.ElideRight; color: AppTheme.text; font.pixelSize: 12; font.weight: Font.DemiBold }
                    Label { textFormat: Text.PlainText; text: bar.music.currentArtist ? bar.music.currentArtist + (bar.music.currentAlbum ? " — " + bar.music.currentAlbum : "") : Language.text("Choose a song to begin", "选择歌曲开始播放"); Layout.fillWidth: true; elide: Text.ElideRight; color: AppTheme.mutedText; font.pixelSize: 11 }
                }
            }
            LiquidSlider {
                id: seekSlider; objectName: "reviewPlayerSeek"
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.bottomMargin: -5
                height: 10; trackHeight: 1.5; thumbWidth: 8; thumbHeight: 8; showThumb: _hovered || _pressed; materialForm: false
                enabled: bar.music.seekable
                property real previewValue: -1
                value: previewValue >= 0 ? previewValue : bar.music.durationMs > 0 ? bar.music.positionMs / bar.music.durationMs : 0
                accentColor: MusicColors.sliderFill
                onPreviewChanged: value => previewValue = value
                onCommitRequested: value => { bar.lastCommittedSeek = value; bar.music.seekFraction(value); previewValue = -1 }
                onCanceled: previewValue = -1
                Accessible.name: Language.text("Playback position", "播放进度")
            }
        }
        RowLayout {
            Layout.alignment: Qt.AlignVCenter; spacing: 6
            Rectangle {
                id: previewBadge
                visible: bar.music.playbackSession.availability === "preview"
                Layout.preferredWidth: 40; Layout.preferredHeight: 20; radius: 10
                color: MusicColors.previewBadgeSurface
                Label { anchors.centerIn: parent; text: Language.text("Preview", "试听"); color: MusicColors.previewBadgeText; font.pixelSize: 9; font.weight: Font.DemiBold }
                KosToolTip { target: previewBadge; text: bar.music.providerStatus; hovered: badgeHover.hovered }
                HoverHandler { id: badgeHover }
            }
            MusicActionButton {
                id: miniPlayerBtn
                objectName: "playerMiniPlayerButton"
                backdrop: null
                iconOnly: true
                iconName: "rectangle_on_rectangle"
                iconColor: bar.miniPlayerOpen ? MusicColors.sidebarAccent : AppTheme.text
                iconSize: 16
                implicitWidth: 26
                implicitHeight: 26
                flat: true
                onClicked: bar.miniPlayerRequested()
                Accessible.name: Language.text("MiniPlayer · Ctrl+M", "迷你播放器 · Ctrl+M")
                hint: Accessible.name
            }
            AbstractButton {
                id: sleepTimerBtn
                objectName: "playerSleepTimerButton"
                Layout.preferredHeight: bar.music.sleepTimerActive ? 24 : 26
                Layout.preferredWidth: bar.music.sleepTimerActive ? activeSleepRow.implicitWidth + 14 : 26
                Layout.alignment: Qt.AlignVCenter
                hoverEnabled: true
                padding: 0
                Accessible.name: bar.music.sleepTimerActive
                    ? (bar.music.sleepTimerMode === "endOfTrack"
                        ? Language.text("Sleep timer: after this track", "定时关闭：播完当前曲")
                        : Language.text("Sleep timer: %1 left", "定时关闭：剩余 %1").arg(bar.sleepCountdown(bar.music.sleepTimerRemainingSec)))
                    : Language.text("Sleep timer", "定时关闭")
                KosToolTip { target: sleepTimerBtn; text: sleepTimerBtn.Accessible.name; hovered: sleepTimerBtn.hovered }
                onClicked: sleepTimerMenu.openAtAnchor()
                background: Rectangle {
                    radius: height / 2
                    color: bar.music.sleepTimerActive
                        ? AppTheme.withAlpha(MusicColors.sidebarAccent, sleepTimerBtn.hovered ? 0.22 : 0.14)
                        : sleepTimerBtn.hovered ? MusicColors.hoverFill : "transparent"
                }
                contentItem: Item {
                    VectorIcon {
                        anchors.centerIn: parent
                        visible: !bar.music.sleepTimerActive
                        name: "moon"; size: 16; color: AppTheme.text
                    }
                    Row {
                        id: activeSleepRow
                        anchors.centerIn: parent
                        visible: bar.music.sleepTimerActive
                        spacing: 4
                        VectorIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "moon_fill"; filled: true; size: 12; color: MusicColors.sidebarAccent
                        }
                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: bar.music.sleepTimerMode === "endOfTrack"
                                ? Language.text("1 track", "本曲后")
                                : bar.sleepCountdown(bar.music.sleepTimerRemainingSec)
                            color: MusicColors.sidebarAccent
                            font.pixelSize: 10; font.weight: Font.DemiBold
                        }
                    }
                }
                LiquidPopover {
                    id: sleepTimerMenu
                    anchorItem: sleepTimerBtn
                    sourceItem: bar.popupScene
                    LiquidPopoverItem { iconName: "clock"; text: Language.text("15 minutes", "15 分钟"); onTriggered: bar.music.setSleepTimerMinutes(15) }
                    LiquidPopoverItem { iconName: "clock"; text: Language.text("30 minutes", "30 分钟"); onTriggered: bar.music.setSleepTimerMinutes(30) }
                    LiquidPopoverItem { iconName: "clock"; text: Language.text("45 minutes", "45 分钟"); onTriggered: bar.music.setSleepTimerMinutes(45) }
                    LiquidPopoverItem { iconName: "clock"; text: Language.text("60 minutes", "60 分钟"); onTriggered: bar.music.setSleepTimerMinutes(60) }
                    MenuSeparator {}
                    LiquidPopoverItem {
                        iconName: bar.music.sleepTimerMode === "endOfTrack" ? "checkmark" : "moon"
                        text: Language.text("After current track", "播完当前曲停止")
                        onTriggered: bar.music.setSleepTimerEndOfTrack()
                    }
                    LiquidPopoverItem {
                        iconName: "xmark"
                        enabled: bar.music.sleepTimerActive
                        text: bar.music.sleepTimerActive && bar.music.sleepTimerMode === "minutes"
                            ? Language.text("Turn off timer (%1)", "关闭定时 (%1)").arg(bar.sleepCountdown(bar.music.sleepTimerRemainingSec))
                            : Language.text("Turn off timer", "关闭定时")
                        onTriggered: bar.music.cancelSleepTimer()
                    }
                }
            }
            Item {
                id: queueButtonWrap
                Layout.preferredWidth: 32; Layout.preferredHeight: 28
                readonly property int queueCount: bar.music.queueModel.count
                MusicActionButton {
                    anchors.centerIn: parent
                    backdrop: null; iconOnly: true; iconName: "queueList"
                    iconColor: bar.queueDrawerOpen ? MusicColors.sidebarAccent : AppTheme.text
                    iconSize: 18
                    implicitWidth: 26; implicitHeight: 26; flat: true
                    onClicked: bar.queueRequested()
                    Accessible.name: queueButtonWrap.queueCount > 0 ? Language.text("Queue (%1)", "播放队列 (%1)").arg(queueButtonWrap.queueCount) : Language.text("Queue", "播放队列")
                    hint: Accessible.name
                }
                Rectangle {
                    visible: queueButtonWrap.queueCount > 0
                    anchors.top: parent.top; anchors.right: parent.right
                    anchors.topMargin: -1; anchors.rightMargin: -3
                    height: 14; width: Math.max(14, badgeLabel.implicitWidth + 6); radius: 7
                    color: MusicColors.sidebarAccent
                    Label {
                        id: badgeLabel
                        anchors.centerIn: parent
                        text: queueButtonWrap.queueCount > 99 ? "99+" : String(queueButtonWrap.queueCount)
                        color: "#ffffff"; font.pixelSize: 9; font.weight: Font.DemiBold
                    }
                }
            }
            MusicActionButton { id: volumeAction; objectName: "reviewPlayerVolumeButton"; backdrop: null; iconOnly: true; iconName: "volume"; iconColor: AppTheme.text; iconSize: 18; implicitWidth: 26; implicitHeight: 26; flat: true; onClicked: volumePopup.opened ? volumePopup.close() : volumePopup.open(); Accessible.name: Language.text("Volume", "音量"); hint: Accessible.name }
        }
    }
    Popup {
        id: volumePopup
        focus: true
        x: bar.width - width - 12; y: -height - 10
        width: 170; height: 48; padding: 12
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
        background: LiquidPanelSurface { cornerRadius: 24; backdrop: bar.backdrop }
        contentItem: LiquidSlider {
            id: volumeSlider; objectName: "reviewPlayerVolume"
            trackHeight: 4; thumbWidth: 22; thumbHeight: 16; materialForm: true
            value: bar.music.volume; accentColor: MusicColors.sliderFill
            onPreviewChanged: value => bar.music.volume = value
            onCommitRequested: value => bar.music.volume = value
            Accessible.name: Language.text("Volume", "音量")
        }
    }
}
