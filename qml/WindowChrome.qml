import QtQuick
import QtQuick.Window
import Kos.Ui
Item {
    id: chrome
    required property var targetWindow
    implicitHeight: 30
    MouseArea {
        anchors.left: parent.left; anchors.right: controls.left; anchors.rightMargin: 4
        height: chrome.implicitHeight
        property point pressPosition
        property bool moveArmed: false
        onPressed: mouse => { pressPosition = Qt.point(mouse.x, mouse.y); moveArmed = true }
        onReleased: moveArmed = false
        onCanceled: moveArmed = false
        onPositionChanged: mouse => {
            if (pressed && moveArmed && (Math.abs(mouse.x - pressPosition.x) > 4 || Math.abs(mouse.y - pressPosition.y) > 4)) {
                moveArmed = false; chrome.targetWindow.startSystemMove()
            }
        }
        onDoubleClicked: { moveArmed = false; chrome.targetWindow.toggleMaximized() }
    }
    KosWindowControlsHost {
        id: controls
        targetWindow: chrome.targetWindow
        actions: ["maximize", "minimize", "close"]
        anchors.right: parent.right; anchors.rightMargin: 10.5
        anchors.verticalCenter: parent.verticalCenter
    }
}
