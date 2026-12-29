# Source provenance

The native KMusic application is distributed under GNU GPL version 3; see LICENSE.
All bundled sources remain under their stated notices below.

- `src/` music backend and `qml/Artwork.qml`, `data/kmusic.svg` originate from
  [NextKde/NextKde](https://github.com/NextKde/NextKde), revision
  `38f3fb88e1ed6c0a44ca4188b694859aca29381c`, `apps/music/`. Existing source comments
  are retained. KMusic replaces the application entry and UI, isolates data/cache
  defaults and MPRIS identity, and adapts provider integration.
- `vendor/nextkdeAppDemo` is a vendored fixed-revision source snapshot, preserving its LICENSE and
  NOTICE. Portable controls are linked from that source, not copied privately.
- Apple Music supplies layout inspiration. Discovery metadata/artwork are fetched
  from NetEase's anonymous new-album API; they are source-provided catalogue data,
  not original art, personalized recommendations or a playback entitlement.
- Forma source-5bdb550 is a visual reference; its source is not copied here.
- `src/providers/netease/` is a clean-room native C++20/Qt/OpenSSL/zlib client
  for KMusic's NetEase endpoints, replacing the former external Node.js helper
  process. No third-party source code is copied; credentials stay strictly in
  process memory and system keychain storage with automatic cookie jars disabled.

- Convex button/input material is implemented by the pinned bundled Kos.Ui snapshot.
  Its native QML/GLSL derivation references mkj0kjay/vue-web-liquid-glass revision
  `934404c05167417945e73a36388c20cc201b5a55`; see the component NOTICE. No Vue UI,
  displacement-map code, website image or external desktop pixels are imported.

The bundled component file list, SHA-256 hashes and full upstream commit are recorded in
`vendor/nextkdeAppDemo/vendor-manifest.json`. Only `shared/qml`, LICENSE and NOTICE.md
are imported. Gallery examples and their assets are excluded. See `docs/SharedUi.zh-CN.md`.
