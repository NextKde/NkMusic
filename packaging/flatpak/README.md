# KMusic Flatpak

The **Build KMusic Flatpak** workflow builds the x86-64 `org.nextkde.KMusic`
stable ref against KDE Platform 6.11. It uploads an unsigned bundle for test
installs and the OSTree repository used to produce the signed release.

On a development VM or the authorized signing machine, extract the
`kmusic-ostree-x86_64` artifact and check out the workflow run's exact source
revision. Export the final bundle and manifest with the existing NextKde
publisher key.

```sh
/usr/bin/python3 packaging/flatpak/export-release.py kmusic-repo dist --sign "$SIGNING_HOME"
```

Verify and install this exact signed bundle in the development VM before
publishing it. Confirm the stable app ID, the exported desktop entry,
application startup, and the in-sandbox Node.js helper.

```sh
flatpak install --user --bundle dist/org.nextkde.KMusic-*.flatpak
flatpak info --user org.nextkde.KMusic
flatpak run --command=node org.nextkde.KMusic --version
flatpak run org.nextkde.KMusic
```

The initial version is read from the CMake project. Publish the bundle,
`flatpak-release.json`, and `flatpak-release.json.sig` as assets on the
matching `vX.Y.Z` GitHub Release, with the tag pointing to the tested
source revision. Submit the exact manifest and detached signature to the
[official catalog](https://github.com/NextKde/appCatalog/blob/main/docs/PinnedReleases.md).
The catalog already has a KMusic entry, an icon, and the publisher key. Its
approved release must be set and a higher signed catalog sequence published
for Settings to offer installation.
