import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Kos.Ui
import "UiLanguage.mjs" as Language

MusicDialog {
    id: dialog
    required property var music
    readonly property var backend: music.bilibili
    property int activeTab: 0
    signal saveToPlaylistRequested(string source, int row)
    signal signInRequested()

    readonly property var activeRows: activeTab === 1 ? backend.collection : backend.parts
    readonly property string activeSourceKey: activeTab === 1 ? "bilibiliCollection" : "bilibiliPart"
    readonly property bool hasRows: !backend.detailLoading && activeRows.length > 0
    readonly property bool isErrorState: !backend.detailLoading && backend.detailError.length > 0
    readonly property bool isEmptyState: !backend.detailLoading && backend.detailError.length === 0 && activeRows.length === 0
    readonly property bool isVerificationError: /verif|352|验证|风控/i.test(backend.detailError)

    readonly property color segTrackBg: AppTheme.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)
    readonly property color segActiveBg: AppTheme.dark ? "#43434a" : "#ffffff"
    readonly property color badgeBg: AppTheme.dark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0, 0, 0, 0.06)
    readonly property real maxListHeight: Math.max(140, Math.min(540, parent ? parent.height - 64 : 540) - 290)

    function formatDuration(ms) {
        const total = Math.max(0, Math.floor(Number(ms || 0) / 1000))
        if (total <= 0) return ""
        const m = Math.floor(total / 60)
        const s = total % 60
        return m + ":" + (s < 10 ? "0" : "") + s
    }

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(540, parent ? parent.width - 48 : 540)
    modal: true
    closeOnOutsideClick: true
    standardButtons: Dialog.Close
    title: backend.collection.length > 0 && backend.parts.length <= 1
        ? Language.text("Collection", "合集")
        : Language.text("Parts & Collection", "分 P 与合集")

    Connections {
        target: dialog.backend
        function onChanged() {
            if (!dialog.backend.detailLoading) {
                if (dialog.backend.parts.length <= 1 && dialog.backend.collection.length > 1)
                    dialog.activeTab = 1
                else if (dialog.activeTab === 1 && dialog.backend.collection.length === 0)
                    dialog.activeTab = 0
            }
        }
    }

    onOpened: {
        activeTab = (backend.parts.length <= 1 && backend.collection.length > 1) ? 1 : 0
    }

    contentItem: ColumnLayout {
        spacing: 12

        // Video metadata hero card.
        Rectangle {
            Layout.fillWidth: true
            radius: dialog.sectionCardRadius
            color: dialog.sectionCardColor
            border.width: 1
            border.color: dialog.sectionCardBorder
            implicitHeight: heroRow.implicitHeight + 24

            RowLayout {
                id: heroRow
                anchors.fill: parent
                anchors.margins: 12
                spacing: 12

                Item {
                    Layout.preferredWidth: 84
                    Layout.preferredHeight: 56
                    Layout.alignment: Qt.AlignVCenter
                    Artwork {
                        anchors.fill: parent
                        radius: 8
                        source: dialog.backend.detailArtwork
                        title: dialog.backend.detailTitle || dialog.backend.detailBvid
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: 8
                        color: "transparent"
                        border.width: 1
                        border.color: AppTheme.dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.08)
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 4

                    Label {
                        Layout.fillWidth: true
                        text: dialog.backend.detailTitle || dialog.backend.detailBvid
                        textFormat: Text.PlainText
                        color: AppTheme.text
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        maximumLineCount: 2
                        wrapMode: Text.Wrap
                        elide: Text.ElideRight
                    }

                    RowLayout {
                        id: heroMetaRow
                        Layout.fillWidth: true
                        spacing: 6
                        visible: dialog.backend.detailCreator.length > 0 || dialog.backend.detailBvid.length > 0

                        Label {
                            Layout.maximumWidth: Math.max(40, heroMetaRow.width - (bvidBadge.visible ? bvidBadge.width + 6 : 0))
                            visible: text.length > 0
                            text: dialog.backend.detailCreator
                            textFormat: Text.PlainText
                            color: AppTheme.mutedText
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }

                        Rectangle {
                            id: bvidBadge
                            visible: dialog.backend.detailBvid.length > 0
                            radius: 5
                            color: dialog.badgeBg
                            implicitWidth: bvidLabel.implicitWidth + 10
                            implicitHeight: 18
                            Label {
                                id: bvidLabel
                                anchors.centerIn: parent
                                text: dialog.backend.detailBvid
                                textFormat: Text.PlainText
                                color: AppTheme.mutedText
                                font.pixelSize: 11
                                font.weight: Font.Medium
                            }
                        }

                        Item { Layout.fillWidth: true }
                    }

                    Label {
                        Layout.fillWidth: true
                        visible: dialog.backend.detailLoading || dialog.backend.parts.length > 0 || dialog.backend.collection.length > 0
                        color: AppTheme.mutedText
                        font.pixelSize: 11
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        text: dialog.backend.detailLoading
                            ? Language.text("Loading details…", "正在读取分 P 与合集…")
                            : (dialog.backend.collectionTitle.length > 0
                                ? Language.text("%1 parts · Collection: %2", "%1 个分 P · 合集：%2")
                                    .arg(dialog.backend.parts.length).arg(dialog.backend.collectionTitle)
                                : Language.text("%1 parts", "%1 个分 P").arg(dialog.backend.parts.length))
                    }
                }
            }
        }

        // Segmented control for Parts / Collection.
        Rectangle {
            visible: dialog.backend.collection.length > 0
            Layout.fillWidth: true
            implicitHeight: 32
            radius: 9
            color: dialog.segTrackBg

            RowLayout {
                anchors.fill: parent
                anchors.margins: 3
                spacing: 2

                Repeater {
                    model: [
                        Language.text("Parts (%1)", "分 P (%1)").arg(dialog.backend.parts.length),
                        Language.text("Collection (%1)", "合集 (%1)").arg(dialog.backend.collection.length)
                    ]
                    delegate: Rectangle {
                        id: segItem
                        required property string modelData
                        required property int index
                        readonly property bool selected: dialog.activeTab === index
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 7
                        color: selected ? dialog.segActiveBg : (segHover.hovered ? MusicColors.hoverFill : "transparent")
                        border.width: selected && !AppTheme.dark ? 1 : 0
                        border.color: Qt.rgba(0, 0, 0, 0.06)

                        HoverHandler { id: segHover }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: dialog.activeTab = segItem.index
                        }

                        Label {
                            anchors.centerIn: parent
                            width: parent.width - 12
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: segItem.modelData
                            color: segItem.selected ? AppTheme.text : AppTheme.mutedText
                            font.pixelSize: 12
                            font.weight: segItem.selected ? Font.DemiBold : Font.Medium
                        }
                    }
                }
            }
        }

        // Batch actions bar using canonical LiquidDialogButton.
        RowLayout {
            visible: dialog.hasRows
            Layout.fillWidth: true
            spacing: 8

            LiquidDialogButton {
                primaryAction: true
                text: Language.text("Play all", "播放全部")
                onClicked: {
                    if (dialog.activeTab === 1) dialog.backend.playAllCollection()
                    else dialog.backend.playAllParts()
                    dialog.close()
                }
            }

            LiquidDialogButton {
                text: Language.text("Add all to queue", "全部加入队列")
                onClicked: {
                    if (dialog.activeTab === 1) dialog.backend.enqueueAllCollection()
                    else dialog.backend.enqueueAllParts()
                }
            }

            LiquidDialogButton {
                text: Language.text("Save as playlist", "存为本机歌单")
                onClicked: dialog.music.saveBilibiliDetailAsPlaylist(dialog.activeTab === 1)
            }

            Item { Layout.fillWidth: true }

            Label {
                text: dialog.activeRows.length === 1
                    ? Language.text("1 item", "共 1 项")
                    : Language.text("%1 items", "共 %1 项").arg(dialog.activeRows.length)
                color: AppTheme.mutedText
                font.pixelSize: 11
            }
        }

        // Grouped episode list card.
        Rectangle {
            visible: dialog.hasRows
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(dialog.maxListHeight, Math.max(54, dialog.activeRows.length * 46 + 10))
            radius: dialog.sectionCardRadius
            color: dialog.sectionCardColor
            border.width: 1
            border.color: dialog.sectionCardBorder

            ListView {
                id: epList
                anchors.fill: parent
                anchors.margins: 5
                clip: true
                spacing: 2
                model: dialog.activeRows
                ScrollBar.vertical: ScrollBar {}

                delegate: Item {
                    id: epRow
                    required property var modelData
                    required property int index
                    width: epList.width - (epList.contentHeight > epList.height ? 8 : 0)
                    height: 44

                    HoverHandler { id: epHover }

                    Rectangle {
                        anchors.fill: parent
                        radius: 8
                        color: epHover.hovered ? MusicColors.hoverFill : "transparent"
                    }

                    Rectangle {
                        visible: epRow.index < epList.count - 1 && !epHover.hovered
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: 50
                        anchors.rightMargin: 10
                        height: 1
                        color: AppTheme.dark ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0, 0, 0, 0.05)
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (dialog.activeTab === 1) dialog.backend.playCollectionItem(epRow.index)
                            else dialog.backend.playPart(epRow.index)
                            dialog.close()
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 6
                        spacing: 8

                        Rectangle {
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 22
                            radius: 6
                            color: dialog.badgeBg
                            Label {
                                anchors.centerIn: parent
                                text: dialog.activeTab === 1 ? String(epRow.index + 1) : ("P" + (epRow.index + 1))
                                color: AppTheme.mutedText
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                            }
                        }

                        Label {
                            Layout.fillWidth: true
                            text: epRow.modelData.title || ""
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: AppTheme.text
                            font.pixelSize: 13
                        }

                        Label {
                            visible: text.length > 0
                            text: dialog.formatDuration(epRow.modelData.durationMs)
                            color: AppTheme.mutedText
                            font.pixelSize: 11
                        }

                        RowLayout {
                            spacing: 2
                            opacity: epHover.hovered ? 1 : 0.65
                            MusicActionButton {
                                flat: true; iconOnly: true; iconName: "text_insert"; iconSize: 13
                                implicitWidth: 26; implicitHeight: 26
                                Accessible.name: Language.text("Play next", "下一首播放"); hint: Accessible.name
                                onClicked: dialog.backend.playSourceNext(dialog.activeSourceKey, epRow.index)
                            }
                            MusicActionButton {
                                flat: true; iconOnly: true; iconName: "plus"; iconSize: 13
                                implicitWidth: 26; implicitHeight: 26
                                Accessible.name: Language.text("Add to queue", "加入队列"); hint: Accessible.name
                                onClicked: {
                                    if (dialog.activeTab === 1) dialog.backend.enqueueCollectionItem(epRow.index)
                                    else dialog.backend.enqueuePart(epRow.index)
                                }
                            }
                            MusicActionButton {
                                flat: true; iconOnly: true; iconName: "playlist"; iconSize: 13
                                implicitWidth: 26; implicitHeight: 26
                                Accessible.name: Language.text("Save to local playlist", "保存到本机歌单"); hint: Accessible.name
                                onClicked: dialog.saveToPlaylistRequested(dialog.activeSourceKey, epRow.index)
                            }
                        }
                    }
                }
            }
        }

        // Dedicated centered Loading / Error & Retry / Empty state card.
        Rectangle {
            visible: !dialog.hasRows
            Layout.fillWidth: true
            radius: dialog.sectionCardRadius
            color: dialog.sectionCardColor
            border.width: 1
            border.color: dialog.sectionCardBorder
            implicitHeight: stateCol.implicitHeight + 40

            ColumnLayout {
                id: stateCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 24
                anchors.rightMargin: 24
                spacing: 8

                // Loading state
                BusyIndicator {
                    visible: dialog.backend.detailLoading
                    running: visible
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                }
                Label {
                    visible: dialog.backend.detailLoading
                    Layout.alignment: Qt.AlignHCenter
                    text: Language.text("Loading parts & collection…", "正在加载分 P 与合集…")
                    color: AppTheme.mutedText
                    font.pixelSize: 12
                }

                // Error & Retry state
                Rectangle {
                    visible: dialog.isErrorState
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 42
                    Layout.preferredHeight: 42
                    Layout.bottomMargin: 2
                    radius: 21
                    color: dialog.isVerificationError
                        ? (AppTheme.dark ? "#28fbbf24" : "#1cf59e0b")
                        : (AppTheme.dark ? "#26ff453a" : "#18fa233b")
                    VectorIcon {
                        anchors.centerIn: parent
                        name: dialog.isVerificationError ? "exclamationmark_shield_fill" : "exclamationmark_triangle_fill"
                        size: 20
                        color: dialog.isVerificationError
                            ? (AppTheme.dark ? "#fbbf24" : "#d97706")
                            : MusicColors.sidebarAccent
                    }
                }

                Label {
                    visible: dialog.isErrorState
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: dialog.isVerificationError
                        ? Language.text("Bilibili Verification Required", "需要完成 Bilibili 安全验证")
                        : Language.text("Couldn't Load Parts & Collection", "无法加载分 P 与合集")
                    color: AppTheme.text
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                }

                Label {
                    visible: dialog.isErrorState
                    Layout.alignment: Qt.AlignHCenter
                    Layout.fillWidth: true
                    Layout.maximumWidth: 420
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                    lineHeight: 1.35
                    text: dialog.isVerificationError
                        ? Language.text(
                            "Bilibili requested a security check before returning parts and collection details. Open the video on bilibili.com or sign in, then try again.",
                            "Bilibili 要求完成安全验证后才能读取分 P 与合集详情。请在网页打开该视频或登录账号后重试。")
                        : dialog.backend.detailError
                    color: AppTheme.mutedText
                    font.pixelSize: 12
                }

                RowLayout {
                    visible: dialog.isErrorState
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 6
                    spacing: 8

                    LiquidDialogButton {
                        primaryAction: true
                        text: Language.text("Retry", "重试")
                        onClicked: dialog.backend.retryParts()
                    }

                    LiquidDialogButton {
                        visible: dialog.isVerificationError && !dialog.backend.account.authenticated
                        text: Language.text("Sign in", "登录账号")
                        onClicked: dialog.signInRequested()
                    }

                    LiquidDialogButton {
                        visible: dialog.backend.detailBvid.length > 0
                        text: Language.text("Open on Bilibili", "在网页打开")
                        onClicked: Qt.openUrlExternally("https://www.bilibili.com/video/" + dialog.backend.detailBvid)
                    }
                }

                // Empty state
                Rectangle {
                    visible: dialog.isEmptyState
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 40
                    Layout.preferredHeight: 40
                    Layout.bottomMargin: 2
                    radius: 20
                    color: dialog.badgeBg
                    VectorIcon {
                        anchors.centerIn: parent
                        name: "music_note_list"
                        size: 18
                        color: AppTheme.mutedText
                    }
                }

                Label {
                    visible: dialog.isEmptyState
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: Language.text("No playable parts or episodes found.", "未找到可播放的分 P 或合集内容。")
                    color: AppTheme.mutedText
                    font.pixelSize: 12
                }

                LiquidDialogButton {
                    visible: dialog.isEmptyState
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 4
                    text: Language.text("Retry", "重试")
                    onClicked: dialog.backend.retryParts()
                }
            }
        }
    }
}
