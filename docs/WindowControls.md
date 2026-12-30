# Cooperative window controls

[简体中文](WindowControls.zh-CN.md)

Use one optional `KosWindowControlsHost` on the main surface. KMusic declares
maximize/restore, minimize and close on the right. `KosWindowControls` supplies
the actual circle layout and working client fallback. Its 14 px circles use
22 × 22 logical hit targets with 6 px spacing and a 10.5 px right margin. The
adjacent avatar shares their vertical center. The mini player's restore,
compact and pin actions stay local. In-window dialogs do not own a surface.

The host binds one `Kos.SurfaceShape.WindowControlSlot` to `buttonLayout`.
Only a confirmed takeover sets `externalDrawing`. A supported adapter also
provides `hoverGlyphs`. Missing modules, unsupported compositors and service
loss leave working client controls. Do not discover actions via child names.

Native installs can use a matching protocol module on the QML import path.
The Flatpak manifest builds the pinned NextKde module against the sandbox SDK
and searches the app's QML directories. It does not import host plugins or
request access to the KWin session bus.

In a disposable VM use an empty profile, disconnected networking and
`KMUSIC_REVIEW_DIR`. Send `{"action":"windowControls"}` in `request.json`.
`platformReady` reports the loaded module. Only `compositorActive` with
`externalDrawing` indicates acknowledged ownership. Verify the action list and
geometry before and after resizing. Check the client and composited screen for
double drawing or missing buttons. Also test module absence and bridge loss.
Run the QML regressions with `-DKMUSIC_BUILD_WINDOW_TESTS=ON` and
`ctest -R window-controls --output-on-failure` in the build directory.
