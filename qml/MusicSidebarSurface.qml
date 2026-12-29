import QtQuick
import Kos.Ui

// App-owned sidebar surface matching Kos.Ui's LiquidSidebarSurface contract,
// adding composited alpha-window fallback and tuned translucency strengths.
Rectangle {
    id: root
    property LiquidBackdrop backdrop: null
    property color surfaceColor: AppTheme.sidebarSurface
    property Component nativeBlur: null
    property real blurTintStrength: AppTheme.dark ? 0.78 : 0.80
    property real alphaTintStrength: AppTheme.dark ? 0.86 : 0.88
    property real scrollGlassTintStrength: AppTheme.dark ? 0.84 : 0.86

    readonly property bool nativeBlurActive: platform.enabled && platform.item?.active === true
    readonly property bool composited: platform.item?.composited === true
    readonly property bool translucentWindow: _effectsAllowed && (nativeBlurActive || composited)
    readonly property bool sampling: optics.sampling
    readonly property real tintStrength: nativeBlurActive
        ? blurTintStrength
        : translucentWindow ? alphaTintStrength : scrollGlassTintStrength

    readonly property bool _effectsAllowed: visible && enabled && !AppTheme.reduceTransparency
        && GraphicsInfo.api !== GraphicsInfo.Software && GraphicsInfo.api !== GraphicsInfo.Unknown
        && GraphicsInfo.api !== GraphicsInfo.Null
    readonly property real _overlayAlpha: sampling ? optics.opacity * tintStrength : 0

    clip: translucentWindow
    color: translucentWindow && (!backdrop || sampling)
        ? AppTheme.withAlpha(surfaceColor, (tintStrength - _overlayAlpha) / Math.max(0.001, 1 - _overlayAlpha))
        : AppTheme.opaque(surfaceColor)

    Loader {
        id: platform
        anchors.fill: parent
        sourceComponent: root.nativeBlur
        enabled: root._effectsAllowed && (!root.backdrop || root.backdrop.available)
    }

    LiquidSurface {
        id: optics
        anchors.fill: parent
        anchors.margins: root.translucentWindow ? -1 : 0
        radius: 0
        backdrop: root._effectsAllowed ? root.backdrop : null
        visible: sampling
        opacity: 0.95
        tintColor: AppTheme.opaque(root.surfaceColor)
        tintStrength: root.tintStrength
        blurStrength: 0.25
        diffuseStrength: 0
        readability: 0
        refractionStrength: 0.8
        edgeWidth: 10
        magnification: 1
        reflectionStrength: 0
        edgeShadeStrength: 0
        rimColor: "transparent"
    }
}
