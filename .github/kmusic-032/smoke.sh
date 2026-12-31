#!/usr/bin/env bash
# Two matched client stacks, one disposable user installation. Never mix their helpers.
set -euo pipefail
test "$RUNNER_ENVIRONMENT" = github-hosted
test "$(uname -m)" = "$ARCH"
test -z "${FLATPAK_BWRAP:-}"
test -z "${LD_LIBRARY_PATH:-}"
app=org.nextkde.KMusic
dir="$RUNNER_TEMP/kmusic-032-signed"
key="$PWD/catalog/catalog-public.gpg"
bundle="$dir/$app-0.3.2-$ARCH.flatpak"
marker="$HOME/.var/app/$app/data/reinstall-test"
system_fp() { /usr/bin/flatpak --user "$@"; }
deploy() {
    local path="$1" plan="$2" digest commit
    digest=$(jq -er --arg a "$ARCH" '.bundles[$a].sha256' "$plan")
    commit=$(jq -er --arg a "$ARCH" '.bundles[$a].commit' "$plan")
    test "$(sha256sum "$path" | cut -d' ' -f1)" = "$digest"
    # Explicit-key transactions require the fixed library. Keep its own bundled helper.
    LD_LIBRARY_PATH="$RUNNER_TEMP/fp/lib" "$RUNNER_TEMP/fp/bin/flatpak" --user install \
        --noninteractive --assumeyes --no-deps --bundle --gpg-file="$key" "$path"
    test "$(system_fp info --show-ref "$app")" = "app/$app/$ARCH/stable"
    test "$(system_fp info --show-commit "$app")" = "$commit"
    /usr/bin/python3 -I catalog/tools/kmusic032/release.py installed "$commit"
    echo "Installed and verified $ARCH $commit $digest"
}
case "$1" in
  runtime)
    dpkg-query -W flatpak bubblewrap
    /usr/bin/flatpak --version
    /usr/bin/bwrap --version
    test "$(/usr/bin/flatpak --default-arch)" = "$ARCH"
    test ! -e "$HOME/.var/app/$app"
    test -z "$(system_fp list --app --columns=application | grep -Fx "$app" || true)"
    system_fp remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
    system_fp install --noninteractive --assumeyes flathub org.kde.Platform//6.11
    # Exercise the stock distro's complete sandbox stack before the first deployment.
    timeout 90 /usr/bin/flatpak run --unshare=network --command=sh org.kde.Platform//6.11 \
        -ec 'test -f /.flatpak-info && grep -q "lo:" /proc/net/dev && test "$(grep -c ":" /proc/net/dev)" = 1'
    echo "Offline sandbox probe passed on $ARCH"
    ;;
  install)
    if [[ "$ARCH" == x86_64 ]]; then
        curl -fsSL --proto '=https' --retry 2 --max-time 90 --max-filesize 2243560 \
            https://github.com/NextKde/NkMusic/releases/download/v0.3.0/org.nextkde.KMusic-0.3.0-x86_64.flatpak \
            -o "$RUNNER_TEMP/old.flatpak"
        echo "704e664686bea0b8a1a20146a397108e59ad51fd7a0bd7d8166cf11c33246f16  $RUNNER_TEMP/old.flatpak" | sha256sum -c -
        /usr/bin/python3 -I catalog/tools/kmusic032/release.py previous
        deploy "$RUNNER_TEMP/old.flatpak" "catalog/releases/$app.flatpak-release.json"
    fi
    mkdir -p "$(dirname "$marker")"
    echo disposable-fixture > "$marker"
    deploy "$bundle" "$dir/flatpak-release.json"
    grep -Fx disposable-fixture "$marker"
    files="$(system_fp info --show-location "$app")/files"
    test -s "$files/share/applications/$app.desktop"
    test -s "$HOME/.local/share/flatpak/exports/share/applications/$app.desktop"
    echo "Exported desktop entry present on $ARCH"
    python3 -I - "$files/bin/kmusic" "$ARCH" <<'PY'
import struct, sys
with open(sys.argv[1], 'rb') as stream:
    header = stream.read(20)
if header[:6] != b'\x7fELF\x02\x01' or struct.unpack_from('<H', header, 18)[0] != {'x86_64': 62, 'aarch64': 183}[sys.argv[2]]:
    raise SystemExit("ELF architecture mismatch")
PY
    ;;
  launch)
    test "$(system_fp info --show-commit "$app")" = "$(jq -er --arg a "$ARCH" '.bundles[$a].commit' "$dir/flatpak-release.json")"
    # Use the same distro Flatpak + Bubblewrap pair and restrictions as KMusic CI.
    /usr/bin/flatpak run --unshare=network --nofilesystem=xdg-music --env=QT_QPA_PLATFORM=xcb \
        --env=QT_QUICK_BACKEND=software "$app" &
    pid=$!
    trap '/usr/bin/flatpak kill "$app" || true; wait "$pid" || true' EXIT
    timeout 60 xdotool search --sync --onlyvisible --name '^KMusic$'
    sleep 3
    kill -0 "$pid"
    xdotool search --onlyvisible --name '^KMusic$'
    echo "Signed KMusic window visible offline on $ARCH (Xvfb, Qt software)"
    ;;
  reinstall)
    system_fp uninstall --assumeyes --noninteractive "$app"
    grep -Fx disposable-fixture "$marker"
    deploy "$bundle" "$dir/flatpak-release.json"
    system_fp uninstall --assumeyes --noninteractive "$app"
    grep -Fx disposable-fixture "$marker"
    system_fp info org.kde.Platform//6.11 >/dev/null
    test -z "$(system_fp list --app --columns=application | grep -Fx "$app" || true)"
    echo "Verified clean reinstall, removal and retained data on $ARCH"
    ;;
  *) exit 2 ;;
esac
