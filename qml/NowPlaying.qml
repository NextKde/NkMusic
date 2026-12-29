import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import Kos.Ui
import "UiLanguage.mjs" as Language
Item {
    id: page
    required property var music
    property int lyricFontSize: 25
    property bool centerLyrics: false
    property bool lyricBlur: true
    property bool smoothLyrics: true
    property bool showTranslation: true
    property bool showRomanization: false
    property Item popupScene: null
    signal closeRequested()
    signal saveToPlaylistRequested()
    signal miniPlayerRequested()
    signal toggleTranslationRequested()
    signal toggleRomanizationRequested()
    signal matchLyricsRequested()
    onVisibleChanged: if (visible) {
        presentationMode = 1
        music.lyricsEnabled = true
        forceActiveFocus(Qt.OtherFocusReason)
    }
    Keys.onEscapePressed: event => { page.closeRequested(); event.accepted = true }
    property int presentationMode: 1
    readonly property color foreground: "#f5f7fa"
    readonly property color secondary: "#b9c5d2"
    function clock(milliseconds) {
        const seconds = Math.max(0, Math.floor(milliseconds / 1000))
        return Math.floor(seconds / 60) + ":" + (seconds % 60 < 10 ? "0" : "") + seconds % 60
    }
    function formatOffset(ms) {
        const sec = ms / 1000.0
        return (sec > 0 ? "+" : "") + sec.toFixed(1) + "s"
    }
    clip: true
    function ownsControlFocus(item) {
        for (let node = item; node; node = node.parent)
            if (node === modeButtons || node === lyricControlsBar) return true
        return false
    }
    function reviewMaterialAction(action, index) {
        if (action === "segmentRelease") page.presentationMode = index === 0 ? 0 : 1
    }
    function materialReviewState() {
        return JSON.stringify({ lyricsEnabled: music.lyricsEnabled, mode: presentationMode })
    }
    Connections {
        target: page.music
        function onReadyChanged() { if (page.visible && page.music.ready) page.music.lyricsEnabled = true }
    }
    Item {
        id: ambientScene
        anchors.fill: parent
        Rectangle { anchors.fill: parent; color: "#192432" }
        Image { id: ambientCover; anchors.fill: parent; source: page.visible ? page.music.currentArtworkUrl : ""; asynchronous: true; cache: false; sourceSize: Qt.size(256, 256); fillMode: Image.PreserveAspectCrop; visible: false }
        MultiEffect { anchors.fill: parent; source: ambientCover; visible: page.visible && ambientCover.status === Image.Ready; blurEnabled: true; blurMax: 64; blur: 1; saturation: -.2; opacity: .50; autoPaddingEnabled: false }
        Rectangle { anchors.fill: parent; color: "#45111b2a" }
    }
    LiquidBackdrop { id: ambientBackdrop; sourceItem: ambientScene; registerAsDefault: false; active: page.visible && GraphicsInfo.api !== GraphicsInfo.Software; resolutionScale: 0.5; maximumTextureSize: 1024; blur: 0 }
    LiquidActionButton { surfaceColor: "#33485f"; textColor: page.foreground;
        x: 16; y: 16; implicitWidth: 34; implicitHeight: 34
        materialForm: false; shadowEnabled: false; backdrop: ambientBackdrop
        iconOnly: true; iconName: "close"; iconColor: page.foreground
        onClicked: page.closeRequested(); Accessible.name: Language.text("Close now playing", "关闭正在播放")
    }
    LiquidCard {
        anchors.right: parent.right; anchors.rightMargin: 32; y: 40
        width: 180; height: 36; radius: 18; padding: 8
        backdrop: ambientBackdrop; tintColor: "#8393a6"; tintStrength: .18; readability: 0; blurStrength: 0
        RowLayout {
            anchors.fill: parent; spacing: 9
            VectorIcon { name: "volume"; color: page.foreground; size: 16 }
            LiquidSlider {
                Layout.fillWidth: true; Layout.fillHeight: true
                value: page.music.volume; accentColor: page.foreground; trackColor: "#668c9bab"
                trackHeight: 3; thumbWidth: 20; thumbHeight: 12; appearanceMode: "dark"
                onPreviewChanged: value => page.music.volume = value
                onCommitRequested: value => page.music.volume = value
                Accessible.name: Language.text("Volume", "音量")
            }
        }
    }
    RowLayout {
        id: contentRow
        anchors.fill: parent; anchors.leftMargin: 52; anchors.rightMargin: 52; anchors.topMargin: 92; anchors.bottomMargin: 30
        spacing: 64
        ColumnLayout {
            id: playbackColumn
            Layout.preferredWidth: Math.min(380, page.width * .38); Layout.maximumWidth: 380
            Layout.minimumWidth: 270; Layout.fillHeight: true
            spacing: 12
            Artwork {
                readonly property real coverExtent: Math.min(playbackColumn.width, Math.max(180, contentRow.height - 230))
                Layout.preferredWidth: coverExtent; Layout.preferredHeight: coverExtent
                Layout.alignment: Qt.AlignHCenter
                source: page.music.currentArtworkUrl; title: page.music.currentTitle; radius: 9
            }
            Item { Layout.fillHeight: true; Layout.maximumHeight: 16 }
            RowLayout {
                Layout.fillWidth: true
                Label { text: page.music.currentTitle || Language.text("Nothing playing", "暂无播放"); color: page.foreground; font.pixelSize: 22; font.weight: Font.DemiBold; Layout.fillWidth: true; elide: Text.ElideRight }
                MusicActionButton {
                    objectName: "reviewCurrentFavorite"; flat: true; iconOnly: true; iconName: "heart"; iconFilled: page.music.currentFavorite
                    iconColor: page.music.currentFavorite ? MusicColors.sidebarAccent : page.foreground
                    implicitWidth: 30; implicitHeight: 30; enabled: page.music.currentTrackId > 0
                    Accessible.name: page.music.currentFavorite ? Language.text("Remove local favorite", "取消本机收藏") : Language.text("Add local favorite", "加入本机收藏")
                    hint: Accessible.name
                    onClicked: page.music.toggleTrackFavorite("current", 0)
                }
                MusicActionButton {
                    flat: true; iconOnly: true; iconName: "playlist"
                    iconColor: page.foreground
                    implicitWidth: 30; implicitHeight: 30; enabled: page.music.currentTrackId > 0
                    Accessible.name: Language.text("Save to local playlist", "保存到本机歌单")
                    hint: Accessible.name
                    onClicked: page.saveToPlaylistRequested()
                }
                MusicActionButton {
                    id: npSleepBtn
                    flat: true; iconOnly: true
                    iconName: page.music.sleepTimerActive ? "moon_fill" : "moon"
                    iconFilled: page.music.sleepTimerActive
                    iconColor: page.music.sleepTimerActive ? MusicColors.sidebarAccent : page.foreground
                    implicitWidth: 30; implicitHeight: 30
                    Accessible.name: page.music.sleepTimerActive
                        ? (page.music.sleepTimerMode === "endOfTrack"
                            ? Language.text("Sleep timer: after this track", "定时关闭：播完当前曲")
                            : Language.text("Sleep timer: %1:%2 left", "定时关闭：剩余 %1:%2")
                                .arg(Math.floor(page.music.sleepTimerRemainingSec / 60))
                                .arg((page.music.sleepTimerRemainingSec % 60 < 10 ? "0" : "") + (page.music.sleepTimerRemainingSec % 60)))
                        : Language.text("Sleep timer", "定时关闭")
                    hint: Accessible.name
                    onClicked: npSleepMenu.openAtAnchor()
                    LiquidPopover {
                        id: npSleepMenu
                        anchorItem: npSleepBtn
                        sourceItem: page.popupScene
                        LiquidPopoverItem { iconName: "clock"; text: Language.text("15 minutes", "15 分钟"); onTriggered: page.music.setSleepTimerMinutes(15) }
                        LiquidPopoverItem { iconName: "clock"; text: Language.text("30 minutes", "30 分钟"); onTriggered: page.music.setSleepTimerMinutes(30) }
                        LiquidPopoverItem { iconName: "clock"; text: Language.text("45 minutes", "45 分钟"); onTriggered: page.music.setSleepTimerMinutes(45) }
                        LiquidPopoverItem { iconName: "clock"; text: Language.text("60 minutes", "60 分钟"); onTriggered: page.music.setSleepTimerMinutes(60) }
                        MenuSeparator {}
                        LiquidPopoverItem {
                            iconName: page.music.sleepTimerMode === "endOfTrack" ? "checkmark" : "moon"
                            text: Language.text("After current track", "播完当前曲停止")
                            onTriggered: page.music.setSleepTimerEndOfTrack()
                        }
                        LiquidPopoverItem {
                            iconName: "xmark"
                            enabled: page.music.sleepTimerActive
                            text: Language.text("Turn off timer", "关闭定时")
                            onTriggered: page.music.cancelSleepTimer()
                        }
                    }
                }
                MusicActionButton {
                    flat: true; iconOnly: true; iconName: "rectangle_on_rectangle"
                    iconColor: page.foreground
                    implicitWidth: 30; implicitHeight: 30
                    Accessible.name: Language.text("MiniPlayer · Ctrl+M", "迷你播放器 · Ctrl+M")
                    hint: Accessible.name
                    onClicked: page.miniPlayerRequested()
                }
            }
            Label { text: page.music.currentArtist + (page.music.currentAlbum ? " — " + page.music.currentAlbum : ""); color: page.secondary; font.pixelSize: 13; Layout.fillWidth: true; elide: Text.ElideRight }
            ColumnLayout {
                Layout.fillWidth: true; spacing: 0
                LiquidSlider {
                    id: immersiveSeek; objectName: "reviewImmersiveSeek"
                    Layout.fillWidth: true; implicitHeight: 24
                    property real previewValue: -1
                    value: previewValue >= 0 ? previewValue : page.music.durationMs > 0 ? page.music.positionMs / page.music.durationMs : 0
                    enabled: page.music.seekable
                    accentColor: page.foreground; trackColor: "#668c9bab"; appearanceMode: "dark"
                    trackHeight: 3; thumbWidth: 12; thumbHeight: 12; showThumb: _hovered || _pressed
                    onPreviewChanged: value => previewValue = value
                    onCommitRequested: value => { page.music.seekFraction(value); previewValue = -1 }
                    onCanceled: previewValue = -1
                    Accessible.name: Language.text("Playback position", "播放进度")
                }
                RowLayout {
                    Layout.fillWidth: true
                    Label { text: page.clock(page.music.positionMs); color: page.secondary; font.pixelSize: 10 }
                    Item { Layout.fillWidth: true }
                    Label { text: page.music.durationMs > 0 ? "−" + page.clock(page.music.durationMs - page.music.positionMs) : "—"; color: page.secondary; font.pixelSize: 10 }
                }
            }
            RowLayout {
                Layout.fillWidth: true; spacing: 14
                MusicActionButton { surfaceColor: "#33485f"; textColor: page.foreground; flat: true; iconOnly: true; iconName: "shuffle"; iconColor: checked ? "#ffffff" : page.secondary; checked: page.music.shuffle; onClicked: page.music.shuffle = !page.music.shuffle; Accessible.name: Language.text("Shuffle", "随机播放") }
                Item { Layout.fillWidth: true }
                MusicActionButton { surfaceColor: "#33485f"; textColor: page.foreground; flat: true; iconOnly: true; iconName: "mediaPrevious"; iconFilled: true; iconSize: 28; iconColor: page.foreground; enabled: page.music.canGoPrevious; onClicked: page.music.previous(); Accessible.name: Language.text("Previous", "上一首") }
                MusicActionButton { surfaceColor: "#33485f"; textColor: page.foreground; objectName: "reviewImmersivePlay"; flat: true; iconOnly: true; implicitWidth: 54; implicitHeight: 48; iconName: page.music.playbackState === "Playing" ? "mediaPause" : "mediaPlay"; iconFilled: true; iconSize: 32; iconColor: page.foreground; enabled: page.music.currentTrackId > 0; onClicked: page.music.togglePlayPause(); Accessible.name: Language.text("Play or pause", "播放或暂停") }
                MusicActionButton { surfaceColor: "#33485f"; textColor: page.foreground; flat: true; iconOnly: true; iconName: "mediaNext"; iconFilled: true; iconSize: 28; iconColor: page.foreground; enabled: page.music.canGoNext; onClicked: page.music.next(); Accessible.name: Language.text("Next", "下一首") }
                Item { Layout.fillWidth: true }
                MusicActionButton { surfaceColor: "#33485f"; textColor: page.foreground; flat: true; iconOnly: true; iconName: "repeat"; iconColor: checked ? "#ffffff" : page.secondary; checked: page.music.repeatMode !== "none"; onClicked: page.music.repeatMode = page.music.repeatMode === "none" ? "playlist" : page.music.repeatMode === "playlist" ? "track" : "none"; Accessible.name: Language.text("Repeat mode", "循环模式"); hint: page.music.repeatMode === "track" ? Language.text("Repeat one", "单曲循环") : page.music.repeatMode === "playlist" ? Language.text("Repeat all", "列表循环") : Language.text("Repeat off", "关闭循环") }
            }
            Label { id: providerStatusLabel; Layout.fillWidth: true; elide: Text.ElideRight; text: page.music.providerStatus; color: page.secondary; font.pixelSize: 11; KosToolTip { target: providerStatusLabel; text: providerStatusLabel.text; hovered: statusHover.hovered; onlyWhenTruncated: true; truncated: providerStatusLabel.truncated } HoverHandler { id: statusHover } }
        }
        ColumnLayout {
            Layout.fillWidth: true; Layout.fillHeight: true; Layout.minimumWidth: 240; Layout.bottomMargin: 46; spacing: 18
            Label { visible: page.presentationMode === 0; text: Language.text("Queue · %1 remaining", "队列 · 剩余 %1 首").arg(Math.max(0, page.music.queueModel.count - page.music.queueIndex - 1)); color: page.foreground; font.pixelSize: 14; font.weight: Font.DemiBold }
            ListView {
                id: upcoming
                visible: page.presentationMode === 0
                Layout.fillWidth: true; Layout.fillHeight: true; clip: true
                model: (page.visible && page.presentationMode === 0) ? page.music.queueModel : null
                ScrollBar.vertical: ScrollBar {}
                delegate: ItemDelegate {
                    id: queueRow
                    required property int index
                    objectName: index === page.music.queueIndex + 1 ? "reviewNextQueued" : ""
                    required property string title
                    required property string artist
                    required property string album
                    required property string artworkUrl
                    width: upcoming.width; height: index > page.music.queueIndex ? 60 : 0
                    visible: height > 0
                    hoverEnabled: true
                    onClicked: page.music.playQueueRow(index)
                    background: Rectangle { color: queueRow.hovered ? "#19ffffff" : "transparent"; radius: 5 }
                    contentItem: RowLayout {
                        spacing: 10
                        Artwork { source: queueRow.artworkUrl; title: queueRow.title; Layout.preferredWidth: 42; Layout.preferredHeight: 42; radius: 4 }
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 4
                            Label { text: queueRow.title; Layout.fillWidth: true; elide: Text.ElideRight; color: page.foreground; font.pixelSize: 13 }
                            Label { text: queueRow.artist + (queueRow.album ? " — " + queueRow.album : ""); Layout.fillWidth: true; elide: Text.ElideRight; color: page.secondary; font.pixelSize: 11 }
                        }
                        MusicActionButton { surfaceColor: "#33485f"; textColor: page.foreground; flat: true; iconOnly: true; iconName: "close"; iconSize: 13; iconColor: page.secondary; implicitWidth: 28; onClicked: page.music.removeQueueRow(queueRow.index); Accessible.name: Language.text("Remove from queue", "移出队列") }
                    }
                }
                Label { anchors.centerIn: parent; visible: page.music.queueModel.count <= page.music.queueIndex + 1; width: parent.width - 32; text: Language.text("No more songs queued. Add music from an album or search.", "队列中没有更多歌曲，可从专辑或搜索中添加。"); wrapMode: Text.WordWrap; horizontalAlignment: Text.AlignHCenter; color: page.secondary }
            }
            Flickable {
                id: lyricsView
                Layout.fillWidth: true; Layout.fillHeight: true; visible: page.presentationMode === 1
                clip: true
                contentWidth: width
                contentHeight: lyricColumn.height
                boundsBehavior: Flickable.StopAtBounds
                readonly property int currentIndex: page.music.currentLyricIndex
                readonly property int count: lyricRepeater.count
                property bool browsing: false
                function followCurrent() {
                    if (!visible || !page.visible || browsing) return
                    const line = lyricRepeater.itemAt(currentIndex)
                    if (!line) return
                    const target = Math.max(0, Math.min(contentHeight - height,
                        line.y + line.height / 2 - height * .44))
                    if (AppTheme.reduceMotion || !page.smoothLyrics) { followAnimation.stop(); contentY = target }
                    else { followAnimation.to = target; followAnimation.running = true }
                }
                onCurrentIndexChanged: Qt.callLater(followCurrent)
                onHeightChanged: Qt.callLater(followCurrent)
                onVisibleChanged: if (visible) Qt.callLater(followCurrent)
                onMovementStarted: {
                    browsing = true
                    followAnimation.stop()
                    resumeFollowing.stop()
                }
                onMovementEnded: resumeFollowing.restart()
                Connections {
                    target: page
                    function onVisibleChanged() {
                        if (page.visible) {
                            lyricsView.browsing = false
                            Qt.callLater(lyricsView.followCurrent)
                        }
                    }
                }
                Timer {
                    id: resumeFollowing; interval: 3000
                    onTriggered: { lyricsView.browsing = false; lyricsView.followCurrent() }
                }
                // One scroll owner; retargeting preserves velocity instead of restarting each line.
                SmoothedAnimation {
                    id: followAnimation; target: lyricsView; property: "contentY"
                    duration: 900; velocity: -1
                }
                Column {
                    id: lyricColumn
                    width: lyricsView.width; spacing: 8
                    onHeightChanged: Qt.callLater(lyricsView.followCurrent)
                    Item { width: 1; height: page.music.lyricsSynced ? lyricsView.height * .44 : 24 }
                    Label {
                        visible: lyricsView.count > 0 && !page.music.lyricsSynced
                        width: lyricsView.width - 24
                        x: 12
                        bottomPadding: 8
                        horizontalAlignment: page.centerLyrics ? Text.AlignHCenter : Text.AlignLeft
                        text: Language.text("Plain text lyrics (no timestamps)", "纯文本歌词（无时间轴）")
                        color: page.secondary
                        font.pixelSize: 11
                    }
                    Repeater {
                        id: lyricRepeater
                        model: page.visible ? page.music.lyrics : []
                        onItemAdded: Qt.callLater(lyricsView.followCurrent)
                        delegate: Item {
                            id: lyricLine
                            required property var modelData
                            required property int index
                            readonly property bool isSynced: modelData.synced !== false && Number(modelData.timeMs) >= 0
                            readonly property bool hasTrans: page.showTranslation && (modelData.translation || "").length > 0
                            readonly property bool hasRoma: page.showRomanization && (modelData.romanization || "").length > 0
                            width: lyricsView.width
                            height: lyricContent.implicitHeight + 20
                            readonly property int distance: Math.abs(index - lyricsView.currentIndex)
                            readonly property bool active: isSynced && index === lyricsView.currentIndex
                            // Each line trails the common scroll slightly, without changing its layout slot.
                            property real followedY: lyricsView.contentY
                            Behavior on followedY {
                                enabled: page.smoothLyrics && !AppTheme.reduceMotion && !lyricsView.browsing && page.visible && lyricLine.isSynced
                                SmoothedAnimation { duration: 90 + Math.min(lyricLine.distance, 5) * 30; velocity: -1 }
                            }
                            readonly property real lag: (lyricsView.browsing || !isSynced) ? 0 : lyricsView.contentY - followedY
                            readonly property real screenCenter: y + height / 2 - lyricsView.contentY + lag
                            readonly property real edgeFade: Math.max(0, Math.min(1, screenCenter / 48, (lyricsView.height - screenCenter) / 48))
                            property real emphasis: !isSynced ? .94 : active ? 1 : .84
                            property real lineOpacity: !isSynced ? .90 : active ? 1 : lyricHover.hovered ? .90 : Math.max(.28, .64 - distance * .07)
                            property real softness: !page.lyricBlur || active || lyricsView.browsing || !isSynced || lyricHover.hovered ? 0 : Math.min(.42, distance * .085)
                            Behavior on emphasis { NumberAnimation { duration: AppTheme.reduceMotion ? 0 : 380; easing.type: Easing.OutCubic } }
                            Behavior on lineOpacity { NumberAnimation { duration: AppTheme.reduceMotion ? 0 : 300 } }
                            Behavior on softness { NumberAnimation { duration: AppTheme.reduceMotion ? 0 : 450 } }
                            transform: Translate { y: lyricLine.lag }
                            opacity: edgeFade * lineOpacity

                            HoverHandler { id: lyricHover }

                            Rectangle {
                                anchors.fill: parent
                                anchors.leftMargin: 2
                                anchors.rightMargin: 2
                                radius: 12
                                color: "#18ffffff"
                                opacity: lyricLine.isSynced && lyricHover.hovered ? 1 : 0
                                Behavior on opacity { NumberAnimation { duration: AppTheme.reduceMotion ? 0 : 140 } }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: lyricLine.isSynced && page.music.seekable ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: {
                                    if (!lyricLine.isSynced) return
                                    lyricsView.browsing = false
                                    page.music.seekToLyricLine(lyricLine.index)
                                }
                            }

                            Column {
                                id: lyricContent
                                x: 14
                                y: 10
                                width: parent.width - (lyricTimeBadge.visible ? 78 : 28)
                                spacing: 5
                                scale: lyricLine.emphasis
                                transformOrigin: page.centerLyrics ? Item.Center : Item.Left
                                layer.enabled: page.visible && lyricLine.softness > .001 && lyricLine.screenCenter > -lyricLine.height && lyricLine.screenCenter < lyricsView.height + lyricLine.height
                                layer.effect: MultiEffect {
                                    blurEnabled: true; blurMax: 16; blur: lyricLine.softness
                                }

                                Label {
                                    width: parent.width
                                    text: lyricLine.modelData.text || ""
                                    textFormat: Text.PlainText
                                    wrapMode: Text.WordWrap
                                    font.pixelSize: page.lyricFontSize
                                    font.weight: lyricLine.active ? Font.Bold : Font.DemiBold
                                    horizontalAlignment: page.centerLyrics ? Text.AlignHCenter : Text.AlignLeft
                                    color: page.foreground
                                }
                                Label {
                                    visible: lyricLine.hasTrans
                                    width: parent.width
                                    text: lyricLine.modelData.translation || ""
                                    textFormat: Text.PlainText
                                    wrapMode: Text.WordWrap
                                    font.pixelSize: Math.max(13, Math.round(page.lyricFontSize * 0.65))
                                    font.weight: Font.Medium
                                    horizontalAlignment: page.centerLyrics ? Text.AlignHCenter : Text.AlignLeft
                                    color: lyricLine.active ? Qt.rgba(0.96, 0.97, 0.99, 0.84) : Qt.rgba(0.84, 0.88, 0.93, 0.72)
                                }
                                Label {
                                    visible: lyricLine.hasRoma
                                    width: parent.width
                                    text: lyricLine.modelData.romanization || ""
                                    textFormat: Text.PlainText
                                    wrapMode: Text.WordWrap
                                    font.pixelSize: Math.max(12, Math.round(page.lyricFontSize * 0.54))
                                    font.weight: Font.Normal
                                    horizontalAlignment: page.centerLyrics ? Text.AlignHCenter : Text.AlignLeft
                                    color: Qt.rgba(0.76, 0.82, 0.89, 0.68)
                                }
                            }

                            Label {
                                id: lyricTimeBadge
                                visible: lyricLine.isSynced && lyricHover.hovered
                                anchors.right: parent.right
                                anchors.rightMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                text: page.clock(Number(lyricLine.modelData.timeMs))
                                color: Qt.rgba(0.95, 0.97, 0.99, 0.72)
                                font.pixelSize: 11
                                font.weight: Font.Medium
                            }
                        }
                    }
                    Item { width: 1; height: page.music.lyricsSynced ? lyricsView.height * .56 : 72 }
                }
                ColumnLayout {
                    anchors.centerIn: parent; width: parent.width - 32; visible: parent.count === 0; spacing: 12
                    Label { Layout.fillWidth: true; wrapMode: Text.WordWrap; horizontalAlignment: Text.AlignHCenter; text: page.music.lyricsLoading ? Language.text("Loading lyrics…", "正在加载歌词…") : page.music.lyricsError || Language.text("Lyrics unavailable", "暂无歌词"); color: page.secondary }
                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 8
                        visible: page.music.lyricsEnabled && !page.music.lyricsLoading && page.music.currentTrackId > 0
                        MusicActionButton { surfaceColor: "#33485f"; textColor: page.foreground; text: Language.text("Retry lyrics", "重试加载歌词"); onClicked: page.music.reloadLyrics() }
                        MusicActionButton { surfaceColor: "#33485f"; textColor: page.foreground; text: Language.text("Match lyrics…", "匹配歌词…"); onClicked: page.matchLyricsRequested() }
                    }
                }
            }
        }
    }
    LiquidCard {
        id: lyricControlsBar
        visible: page.presentationMode === 1
        anchors.right: modeButtons.left
        anchors.rightMargin: 10
        anchors.verticalCenter: modeButtons.verticalCenter
        width: lyricBarRow.implicitWidth + 6
        height: 38
        radius: 19
        padding: 3
        backdrop: ambientBackdrop
        tintColor: "#8393a6"; tintStrength: .18; readability: 0
        RowLayout {
            id: lyricBarRow
            anchors.centerIn: parent
            height: 32
            spacing: 2
            Button {
                id: transToggleBtn
                visible: page.music.hasLyricTranslation
                Layout.preferredWidth: 34
                Layout.fillHeight: true
                padding: 0
                checked: page.showTranslation
                Accessible.name: Language.text("Toggle translation", "显示/隐藏翻译")
                KosToolTip { target: transToggleBtn; text: transToggleBtn.Accessible.name }
                onClicked: page.toggleTranslationRequested()
                background: Rectangle { radius: height / 2; color: parent.checked ? "#30ffffff" : parent.hovered ? "#15ffffff" : "transparent" }
                contentItem: Label {
                    text: Language.text("译", "译")
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    color: parent.checked ? "#ffffff" : page.secondary
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }
            }
            Button {
                id: romaToggleBtn
                visible: page.music.hasLyricRomanization
                Layout.preferredWidth: 34
                Layout.fillHeight: true
                padding: 0
                checked: page.showRomanization
                Accessible.name: Language.text("Toggle pronunciation", "显示/隐藏音译")
                KosToolTip { target: romaToggleBtn; text: romaToggleBtn.Accessible.name }
                onClicked: page.toggleRomanizationRequested()
                background: Rectangle { radius: height / 2; color: parent.checked ? "#30ffffff" : parent.hovered ? "#15ffffff" : "transparent" }
                contentItem: Label {
                    text: Language.text("音", "音")
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    color: parent.checked ? "#ffffff" : page.secondary
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }
            }
            Button {
                id: lyricOffsetBtn
                Layout.preferredWidth: page.music.lyricOffsetMs !== 0 ? offsetBtnRow.implicitWidth + 18 : 34
                Layout.fillHeight: true
                padding: 0
                Accessible.name: Language.text("Lyric timing & match", "歌词时间轴与匹配")
                KosToolTip { target: lyricOffsetBtn; text: lyricOffsetBtn.Accessible.name }
                onClicked: lyricOffsetMenu.openAtAnchor()
                background: Rectangle { radius: height / 2; color: page.music.lyricOffsetMs !== 0 ? "#28ffffff" : parent.hovered ? "#15ffffff" : "transparent" }
                contentItem: Item {
                    Row {
                        id: offsetBtnRow
                        anchors.centerIn: parent
                        spacing: 4
                        VectorIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            size: 16
                            name: "timer"
                            color: page.music.lyricOffsetMs !== 0 ? "#ffffff" : page.foreground
                        }
                        Label {
                            visible: page.music.lyricOffsetMs !== 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: page.formatOffset(page.music.lyricOffsetMs)
                            color: "#ffffff"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }
                    }
                }
                LiquidPopover {
                    id: lyricOffsetMenu
                    anchorItem: lyricOffsetBtn
                    sourceItem: page.popupScene
                    LiquidPopoverItem {
                        id: lyricSourceHeader
                        enabled: false
                        implicitHeight: 24
                        text: page.music.lyricSourceLabel.length > 0
                            ? Language.text("Source: %1", "来源：%1").arg(page.music.lyricSourceLabel)
                            : Language.text("Lyrics timing (%1)", "时间轴偏移 (%1)").arg(page.formatOffset(page.music.lyricOffsetMs))
                        contentItem: Text {
                            text: lyricSourceHeader.text
                            color: AppTheme.mutedText
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                        }
                    }
                    MenuSeparator {}
                    LiquidPopoverItem { iconName: "plus"; text: Language.text("Earlier +0.5s", "提前 0.5 秒 (+0.5s)"); onTriggered: page.music.adjustLyricOffset(500) }
                    LiquidPopoverItem { iconName: "plus"; text: Language.text("Earlier +0.1s", "提前 0.1 秒 (+0.1s)"); onTriggered: page.music.adjustLyricOffset(100) }
                    LiquidPopoverItem {
                        iconName: "arrow_counterclockwise"
                        enabled: page.music.lyricOffsetMs !== 0
                        text: Language.text("Reset offset (0.0s)", "重置偏移 (0.0s)")
                        onTriggered: page.music.lyricOffsetMs = 0
                    }
                    LiquidPopoverItem { iconName: "minus"; text: Language.text("Later -0.1s", "延后 0.1 秒 (-0.1s)"); onTriggered: page.music.adjustLyricOffset(-100) }
                    LiquidPopoverItem { iconName: "minus"; text: Language.text("Later -0.5s", "延后 0.5 秒 (-0.5s)"); onTriggered: page.music.adjustLyricOffset(-500) }
                    MenuSeparator {}
                    LiquidPopoverItem { iconName: "search"; text: Language.text("Match lyrics…", "手动匹配歌词…"); onTriggered: page.matchLyricsRequested() }
                }
            }
        }
    }
    LiquidCard {
        id: modeButtons
        anchors.right: parent.right; anchors.rightMargin: 32
        anchors.bottom: parent.bottom; anchors.bottomMargin: 24
        width: 88; height: 38; radius: 19; padding: 3
        backdrop: ambientBackdrop
        tintColor: "#8393a6"; tintStrength: .18; readability: 0
        RowLayout {
            anchors.fill: parent; spacing: 2
            Button {
                id: lyricsModeButton
                Layout.fillWidth: true; Layout.fillHeight: true
                padding: 0
                Accessible.name: Language.text("Lyrics", "歌词")
                checked: page.presentationMode === 1
                onClicked: { page.music.lyricsEnabled = true; page.presentationMode = 1 }
                KosToolTip { target: lyricsModeButton; text: lyricsModeButton.Accessible.name }
                background: Rectangle { radius: height / 2; color: parent.checked ? "#30ffffff" : parent.hovered ? "#15ffffff" : "transparent" }
                contentItem: Item {
                    VectorIcon { anchors.centerIn: parent; size: 17; name: "captions_bubble"; color: "#f5f7fa" }
                }
            }
            Button {
                id: queueModeButton
                Layout.fillWidth: true; Layout.fillHeight: true
                padding: 0
                Accessible.name: Language.text("Queue", "播放队列")
                checked: page.presentationMode === 0
                onClicked: page.presentationMode = 0
                KosToolTip { target: queueModeButton; text: queueModeButton.Accessible.name }
                background: Rectangle { radius: height / 2; color: parent.checked ? "#30ffffff" : parent.hovered ? "#15ffffff" : "transparent" }
                contentItem: Item { VectorIcon { anchors.centerIn: parent; width: 17; height: 17; name: "queueList"; size: 17; color: page.foreground } }
            }
        }
    }

}
