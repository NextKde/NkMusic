import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Kos.Ui
LiquidActionButton {
    id: control
    property string hint: iconOnly ? Accessible.name : ""
    KosToolTip { target: control; text: control.hint }
    materialForm: true
    shadowEnabled: false
    shadowOpacity: .06
    iconColor: destructive ? AppTheme.destructive : MusicColors.icon
    // Solid actions must remain visible against the white content canvas.
    surfaceColor: materialForm ? (AppTheme.dark ? "#323236" : "#e9e9ec") : MusicColors.controlSurface
    accentColor: materialForm ? MusicColors.selectedSurface : MusicColors.selectedTint
    keyboardFocusOnly: true
    contentItem: Item {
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
