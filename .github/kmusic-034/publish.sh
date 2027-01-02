#!/usr/bin/env bash
# Single-use handoff. Never replace, delete or retag a release, including a draft.
set -euo pipefail
repo=NextKde/NkMusic
source_rev=97d684fdb0f177e5f727c2f10736d53e767c50dd
tag=v0.3.4
files="$RUNNER_TEMP/kmusic-034-signed"
test "$GITHUB_REPOSITORY" = "$repo"
test "$GITHUB_REF" = refs/heads/main
test "$GITHUB_EVENT_NAME" = push
test "$(git rev-parse HEAD)" = "$GITHUB_SHA"
test "$(git rev-parse HEAD^1)" = "$source_rev"
git diff --exit-code --quiet "$source_rev" HEAD -- . ':!.github/kmusic-034/' ':!.github/workflows/signed-kmusic-034.yml'

current() {
    local refs
    refs=$(git ls-remote --refs origin refs/heads/main "refs/tags/$tag")
    test "$refs" = "$GITHUB_SHA"$'\trefs/heads/main'
    test "$(gh api "repos/$repo/releases/latest" --jq '[.id,.tag_name]|@tsv')" = $'506547754\tv0.3.3'
}

# The other main workflow must have passed on this exact revision as well.
for i in {1..75}; do
    status=$(gh api "repos/$repo/actions/workflows/window-controls.yml/runs?event=push&head_sha=$GITHUB_SHA" \
        --jq '.workflow_runs | if length == 0 then "pending" elif length != 1 then "ambiguous" else .[0].conclusion // "pending" end')
    case "$status" in
        success) break ;;
        pending) sleep 15 ;;
        *) echo "Window controls result: $status"; exit 1 ;;
    esac
done
test "$status" = success
current
existing=$(gh api --paginate "repos/$repo/releases" --jq '.[] | select(.tag_name=="v0.3.4") | .id')
test -z "$existing"

# The read-only native jobs have exercised these exact files. Recheck each byte
# against the reviewed digests before staging any public change.
python3 -I - "$files" <<'PY'
import hashlib, pathlib, runpy, sys
root = pathlib.Path(sys.argv[1])
pins = runpy.run_path(".github/kmusic-034/restore.py")["FILES"]
if set(p.name for p in root.iterdir()) != set(pins):
    raise ValueError("Unexpected release files")
for name, (size, digest) in pins.items():
    file = root / name
    if file.is_symlink() or not file.is_file() or file.stat().st_size != size or hashlib.sha256(file.read_bytes()).hexdigest() != digest:
        raise ValueError("Modified release file")
PY
notes="KMusic 0.3.4 keeps artwork colors first. With no artwork under the sidebar, a compatible NextKde desktop can supply two colors from the visible static wallpaper on a single unlocked display. Without that service, including on the older Stable desktop, the sidebar stays neutral. The opaque surface keeps text and window outlines hidden. The only added sandbox permission is talk access to org.nextkde.WallpaperPalette1. KMusic receives no wallpaper path or desktop capture.

KMusic 0.3.4 优先晕染滑入侧栏的封面颜色。没有封面时，支持供色服务的 NextKde 桌面可在单屏、已解锁且静态壁纸显示稳定后提供两种颜色。旧版 Stable 桌面等没有该服务的环境保留中性底色。侧栏保持不透明，后方的文字和窗口轮廓不会透出。沙箱仅新增与 org.nextkde.WallpaperPalette1 通信的权限，应用不接收壁纸路径或桌面截图。

Signed Flatpak bundles for x86_64 and aarch64 use KDE Platform 6.11.

Source commit $source_rev"
gh release create "$tag" "$files"/* --draft --target "$source_rev" --title 'KMusic 0.3.4' --notes "$notes" --repo "$repo"
draft=$(gh api "repos/$repo/releases?per_page=100" --jq '.[] | select(.draft and .tag_name=="v0.3.4") | .id')
[[ "$draft" =~ ^[0-9]+$ ]]
url="repos/$repo/releases/$draft"
gh api "$url" > "$RUNNER_TEMP/draft.json"
jq -e --arg rev "$source_rev" '.draft and (.prerelease|not) and .tag_name=="v0.3.4" and .target_commitish==$rev and (.assets|length)==4' "$RUNNER_TEMP/draft.json"
for asset in "$files"/*; do
    name=$(basename "$asset")
    sha=$(sha256sum "$asset" | cut -d' ' -f1)
    id=$(jq -er --arg n "$name" --arg sha "sha256:$sha" '.assets[]|select(.state=="uploaded" and .name==$n and .digest==$sha)|.id' "$RUNNER_TEMP/draft.json")
    [[ "$id" =~ ^[0-9]+$ ]]
    gh api -H 'Accept: application/octet-stream' "repos/$repo/releases/assets/$id" | cmp "$asset" -
    echo "Staged $name matches $sha"
done
current
gh api -X PATCH "$url" -F draft=false -f make_latest=true --jq .html_url
test "$(git ls-remote --refs origin "refs/tags/$tag" | cut -f1)" = "$source_rev"
