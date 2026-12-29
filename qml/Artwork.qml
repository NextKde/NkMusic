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
    readonly property int _rawDecodeSize: Math.ceil(Math.max(root.width, root.height) * Math.max(1, Screen.devicePixelRatio || 1))
    readonly property int maxDecodeSize: _rawDecodeSize <= 128 ? 128 : _rawDecodeSize <= 256 ? 256 : 512
    property bool fallbackRaw: false
    onSourceChanged: fallbackRaw = false
    readonly property url resolvedSource: {
        const raw = root.source ? root.source.toString() : ""
        if (!raw.length || root.fallbackRaw)
            return root.source
        const px = root.maxDecodeSize
        if (/^https?:\/\/p[0-9]+\.music\.126\.net\/[^?]+\.(?:jpg|jpeg|png|webp)$/i.test(raw))
            return raw + "?param=" + px + "y" + px
        if (/^https?:\/\/[^/]*\.hdslb\.com\/[^?@]+\.(?:jpg|jpeg|png|webp)$/i.test(raw))
            return raw + "@" + px + "w.jpg"
        return root.source
    }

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
            source: root.resolvedSource
            sourceSize.width: root.maxDecodeSize
            sourceSize.height: root.maxDecodeSize
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            visible: root.source.toString().length > 0 && (root.useShader || status === Image.Ready)
            onStatusChanged: {
                if (status === Image.Error && !root.fallbackRaw && root.resolvedSource !== root.source)
                    root.fallbackRaw = true
            }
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
