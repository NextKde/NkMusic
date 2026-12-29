import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Kos.Ui

Button {
    id: control
    property string hint: iconOnly ? Accessible.name : ""
    property bool materialForm: true
    property LiquidBackdrop backdrop: null
    property bool darkAppearance: AppTheme.dark
    property bool reduceMotion: AppTheme.reduceMotion
    property bool secondary: false
    property bool destructive: false
    property bool shadowEnabled: false
    property int shadowLevel: LiquidStyle.shadowLevel
    property real shadowOpacity: .06
    property bool iconOnly: false
    property bool hasMenu: false
    property bool toolbarAction: false
    property string iconName: ""
    property bool iconFilled: false
    property real iconSize: toolbarAction ? LiquidStyle.toolbarIconSize : 16
    property real cornerRadius: AppTheme.compactDesign && height < 28 ? 6 : height / 2
    property color textColor: !enabled ? AppTheme.disabledText
        : destructive ? AppTheme.destructive
        : (highlighted || checked) ? "#FFFFFF"
        : (darkAppearance ? AppTheme.text : "#000000")
    property color iconColor: destructive ? AppTheme.destructive : MusicColors.icon
    property color surfaceColor: AppTheme.dark ? "#323236" : "#e9e9ec"
    property color accentColor: MusicColors.selectedSurface
    property color focusRingColor: AppTheme.focusRing
    property bool keyboardFocusOnly: true
    readonly property bool sampling: false
    readonly property real opticalExpansion: 1
    readonly property real opticalRefraction: 0
    readonly property real opticalMagnification: 1
    readonly property real opticalReflection: 0

    hoverEnabled: true
    font.weight: Font.Medium
    font.pixelSize: AppTheme.compactControlFontSize
    implicitHeight: toolbarAction ? LiquidStyle.toolbarButtonHeight : 28
    topPadding: 4
    bottomPadding: 4
    leftPadding: iconOnly ? 0 : 12
    rightPadding: iconOnly ? 0 : 12
    implicitWidth: iconOnly ? implicitHeight
        : Math.max(toolbarAction ? 2 * LiquidStyle.toolbarButtonHeight : 76,
                   contentItem.implicitWidth + leftPadding + rightPadding)
    opacity: 1

    Loader {
        active: control.hint.length > 0 && (control.hovered || (control.activeFocus && control.visualFocus))
        sourceComponent: KosToolTip {
            target: control
            text: control.hint
            hovered: control.hovered
        }
    }

    background: Rectangle {
        radius: control.cornerRadius
        color: control.highlighted || control.checked ? control.accentColor
            : control.flat && !control.hovered && !control.down ? "transparent"
            : control.surfaceColor
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: AppTheme.text
            opacity: control.down ? .13 : control.hovered ? .07 : 0
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: -2
            radius: parent.radius + 2
            color: "transparent"
            border.width: 2
            border.color: control.focusRingColor
            visible: control.visualFocus
        }
    }

    contentItem: Item {
        opacity: control.enabled ? 1 : 0.42
        readonly property bool showBoth: !control.iconOnly && control.iconName.length > 0 && control.text.length > 0
        readonly property bool showIconOnly: control.iconName.length > 0 && !showBoth
        implicitWidth: showBoth ? comboRow.implicitWidth : showIconOnly ? control.iconSize : caption.implicitWidth
        implicitHeight: showBoth ? comboRow.implicitHeight : Math.max(caption.implicitHeight, showIconOnly ? control.iconSize : 0)
        RowLayout {
            id: comboRow
            anchors.centerIn: parent
            visible: parent.showBoth
            spacing: 5
            VectorIcon {
                filled: control.iconFilled
                name: control.iconName
                size: Math.min(control.iconSize, 13)
                color: control.iconColor
            }
            Label {
                text: control.text
                font: control.font
                color: control.textColor
                elide: Text.ElideRight
            }
        }
        Label {
            id: caption
            anchors.fill: parent
            visible: !parent.showBoth && !parent.showIconOnly
            text: control.text
            font: control.font
            color: control.textColor
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            elide: control.iconOnly ? Text.ElideNone : Text.ElideRight
        }
        VectorIcon {
            anchors.centerIn: parent
            visible: parent.showIconOnly
            filled: control.iconFilled
            name: control.iconName
            size: control.iconSize
            color: control.iconColor
        }
    }
}
