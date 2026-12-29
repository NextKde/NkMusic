import QtQuick
import QtQuick.Controls
import QtQuick.Window
import Kos.Ui

// App supplies the scene; canonical Demo owns all dialog geometry and material.
// Optional configuration properties default to the canonical LiquidDialog contract.
LiquidDialog {
    id: root
    readonly property var hostWindow: parent ? parent.Window.window : null
    sourceItem: hostWindow && hostWindow.musicPopupScene !== undefined ? hostWindow.musicPopupScene : null

    property bool closeOnOutsideClick: false
    property real surfaceTintStrength: -1
    property real surfaceBlurStrength: -1
    property real surfaceRefractionStrength: -1
    property bool showHeader: true
    property bool showFooter: true

    readonly property color sectionCardColor: AppTheme.dark
        ? Qt.rgba(0.16, 0.16, 0.19, 0.86)
        : Qt.rgba(1, 1, 1, 0.82)
    readonly property color sectionCardBorder: AppTheme.dark
        ? Qt.rgba(1, 1, 1, 0.10)
        : Qt.rgba(0, 0, 0, 0.07)
    readonly property int sectionCardRadius: 14

    closePolicy: closeOnOutsideClick
        ? (Popup.CloseOnEscape | Popup.CloseOnPressOutside)
        : Popup.CloseOnEscape

    // Keep optional Bindings out of contentData so subclasses overriding contentItem keep them alive.
    readonly property list<QtObject> _configBindings: [
        Binding {
            target: root.background
            property: "tintStrength"
            value: root.surfaceTintStrength
            when: root.background !== null && ("tintStrength" in root.background) && root.surfaceTintStrength >= 0
            restoreMode: Binding.RestoreBindingOrValue
        },
        Binding {
            target: root.background
            property: "blurStrength"
            value: root.surfaceBlurStrength
            when: root.background !== null && ("blurStrength" in root.background) && root.surfaceBlurStrength >= 0
            restoreMode: Binding.RestoreBindingOrValue
        },
        Binding {
            target: root.background
            property: "refractionStrength"
            value: root.surfaceRefractionStrength
            when: root.background !== null && ("refractionStrength" in root.background) && root.surfaceRefractionStrength >= 0
            restoreMode: Binding.RestoreBindingOrValue
        },
        Binding {
            target: root.header
            property: "visible"
            value: root.showHeader
            when: root.header !== null && !root.showHeader
            restoreMode: Binding.RestoreBindingOrValue
        },
        Binding {
            target: root.footer
            property: "visible"
            value: root.showFooter
            when: root.footer !== null && !root.showFooter
            restoreMode: Binding.RestoreBindingOrValue
        }
    ]
}
