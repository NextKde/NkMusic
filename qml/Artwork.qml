import QtQuick
import QtQuick.Controls
import QtQuick.Window
import Kos.Ui

Item {
    id: root

    property url source
    property string title: ""
    property int radius: AppTheme.smallRadius
    readonly property bool useShader: GraphicsInfo.api !== GraphicsInfo.Software
    readonly property int maxDecodeSize: Math.min(512, Math.max(64, Math.ceil(Math.max(root.width, root.height) * Math.max(1, Screen.devicePixelRatio || 1))))

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: MusicColors.placeholder
        border.width: 1
        border.color: AppTheme.border

        Image {
            id: image
            x: root.useShader ? parent.width / 2 : 0
            y: root.useShader ? parent.height / 2 : 0
            width: root.useShader ? 1 : parent.width
            height: root.useShader ? 1 : parent.height
            opacity: root.useShader ? 0.001 : 1
            source: root.source
            sourceSize.width: root.maxDecodeSize
            sourceSize.height: root.maxDecodeSize
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            visible: root.source.toString().length > 0 && (root.useShader || status === Image.Ready)
        }

        ShaderEffect {
            anchors.fill: parent
            visible: root.useShader && image.status === Image.Ready
            property var source: image
            property vector2d itemSize: Qt.vector2d(Math.max(1, width), Math.max(1, height))
            property vector2d imageSize: Qt.vector2d(Math.max(1, image.implicitWidth), Math.max(1, image.implicitHeight))
            property real radius: Math.min(root.radius, width / 2, height / 2)
            vertexShader: Qt.resolvedUrl("shaders/rounded_artwork.vert.qsb")
            fragmentShader: Qt.resolvedUrl("shaders/rounded_artwork.frag.qsb")
        }

        VectorIcon { anchors.centerIn: parent; name: "music"; color: AppTheme.mutedText; size: Math.min(parent.width, parent.height) * .4; visible: image.status !== Image.Ready && !root.title.trim().length }
        Label {
            anchors.centerIn: parent
            text: root.title.trim().length > 0
                ? root.title.trim().charAt(0).toUpperCase() : ""
            color: MusicColors.icon
            font.pixelSize: Math.max(18, Math.min(parent.width, parent.height) * 0.36)
            font.weight: Font.DemiBold
            visible: image.status !== Image.Ready
        }
    }
}
