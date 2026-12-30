import QtQuick
import QtQuick.Window
import QtTest
import MusicWindowTests

TestCase {
    id: testCase
    name: "CooperativeControls"
    when: windowShown
    visible: true
    width: 400; height: 200
    QtObject {
        id: windowActions
        property int visibility: Window.Windowed
        property int closes: 0
        function showMaximized() { visibility = Window.Maximized }
        function showNormal() { visibility = Window.Windowed }
        function showMinimized() { visibility = Window.Minimized }
        function close() { ++closes }
    }
    Component {
        id: mock
        Item {
            property Item target
            property var buttons: []
            property bool active: false
            property bool supported: true
            property bool hoverGlyphs: false
        }
    }
    KosWindowControlsHost {
        id: controls
        targetWindow: windowActions
        platformComponent: mock
        anchors.right: parent.right; anchors.rightMargin: 10.5
    }
    function init() {
        failOnWarning(/ReferenceError|TypeError|Binding loop|Unable to assign|Cannot assign/)
        windowActions.visibility = Window.Windowed
        windowActions.closes = 0
        controls.actions = ["maximize", "minimize", "close"]
        controls.maximizeMode = true
        controls.platformComponent = mock
        tryVerify(() => controls.platformReady)
        controls.platformSlot.active = false
        tryCompare(controls, "width", 78)
    }
    function test_layout_and_actions() {
        const slot = controls.platformSlot
        compare(slot.target, controls)
        tryVerify(() => slot.buttons.length === 3 && slot.buttons[2].x === 60)
        compare(controls.height, 22)
        compare(controls.x, 311.5)
        for (let i = 0; i < 3; i++) {
            compare(slot.buttons[i].action, controls.actions[i])
            compare(slot.buttons[i].x, 4 + 28 * i)
            compare(slot.buttons[i].y, 4)
            compare(slot.buttons[i].width, 14)
            compare(slot.buttons[i].height, 14)
        }
        width = 500
        tryCompare(controls, "x", 411.5)
        width = 400
        controls.actions = ["close"]
        tryVerify(() => slot.buttons.length === 1 && slot.buttons[0].action === "close")
        controls.actions = []
        tryVerify(() => slot.buttons.length === 0)
        controls.actions = ["close", "maximize"]
        tryVerify(() => slot.buttons.length === 2 && slot.buttons[0].action === "close" && slot.buttons[1].x === 32)
        controls.maximizeMode = false
        compare(slot.enabled, false)
        controls.actions = ["close"]
        compare(slot.enabled, true)
    }
    function test_takeover_and_fallback() {
        const slot = controls.platformSlot
        compare(controls.hoverGlyphs, false)
        slot.supported = false
        compare(controls.hoverGlyphs, true)
        slot.supported = true
        const maximize = findChild(controls, "windowfullscreenButton")
        verify(maximize !== null)
        verify(!controls.externalDrawing)
        mouseClick(maximize)
        compare(windowActions.visibility, Window.Maximized)
        mouseClick(maximize)
        compare(windowActions.visibility, Window.Windowed)
        slot.active = true
        compare(controls.opacity, 1)
        compare(controls.width, 78)
        compare(controls.externalDrawing, true)
        compare(maximize.opacity, 0)
        compare(maximize.enabled, false)
        mouseClick(maximize)
        compare(windowActions.visibility, Window.Windowed)
        slot.active = false
        compare(maximize.opacity, 1)
        verify(maximize.enabled)
        controls.platformComponent = null
        tryVerify(() => !controls.platformReady && !controls.externalDrawing)
        mouseClick(findChild(controls, "windowminimizeButton"))
        compare(windowActions.visibility, Window.Minimized)
        mouseClick(findChild(controls, "windowcloseButton"))
        compare(windowActions.closes, 1)
    }
}
