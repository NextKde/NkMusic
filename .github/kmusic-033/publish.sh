#!/usr/bin/env bash
# Single-use handoff. Never replace, delete or retag a release, including a draft.
set -euo pipefail
repo=NextKde/NkMusic
source_rev=35f9f7f94ecc527bed03910489f00fd91d1bba0d
tag=v0.3.3
files="$RUNNER_TEMP/kmusic-033-signed"
test "$GITHUB_REPOSITORY" = "$repo"
test "$GITHUB_REF" = refs/heads/main
test "$GITHUB_EVENT_NAME" = push
test "$(git rev-parse HEAD)" = "$GITHUB_SHA"
test "$(git rev-parse HEAD^1)" = "$source_rev"
git diff --exit-code --quiet "$source_rev" HEAD -- . ':!.github/kmusic-033/' ':!.github/workflows/signed-kmusic-033.yml'

current() {
    local refs
    refs=$(git ls-remote --refs origin refs/heads/main "refs/tags/$tag")
    test "$refs" = "$GITHUB_SHA"$'\trefs/heads/main'
    test "$(gh api "repos/$repo/releases/latest" --jq '[.id,.tag_name]|@tsv')" = $'505175493\tv0.3.2'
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
existing=$(gh api --paginate "repos/$repo/releases" --jq '.[] | select(.tag_name=="v0.3.3") | .id')
test -z "$existing"

# The read-only native jobs have exercised these exact files. Recheck each byte
# against the reviewed digests before staging any public change.
python3 -I - "$files" <<'PY'
import hashlib, pathlib, runpy, sys
root = pathlib.Path(sys.argv[1])
pins = runpy.run_path(".github/kmusic-033/restore.py")["FILES"]
if set(p.name for p in root.iterdir()) != set(pins):
    raise ValueError("Unexpected release files")
for name, (size, digest) in pins.items():
    file = root / name
    if file.is_symlink() or not file.is_file() or file.stat().st_size != size or hashlib.sha256(file.read_bytes()).hexdigest() != digest:
        raise ValueError("Modified release file")
PY
notes="KMusic 0.3.3 softly blends colors from artwork as it moves beneath the sidebar. The opaque base keeps desktop text, icons and window edges out of view. Without artwork the sidebar stays neutral. Signed Flatpak bundles for x86_64 and aarch64 use KDE Platform 6.11.

KMusic 0.3.3 在封面滑入侧栏时柔和地晕开画面中的颜色，底层保持不透明，桌面的文字、图标和窗口边缘不会透出。没有封面时，侧栏保持中性底色。提供 x86_64 和 aarch64 两种架构的已签名 Flatpak，使用 KDE Platform 6.11。

Source commit $source_rev"
gh release create "$tag" "$files"/* --draft --target "$source_rev" --title 'KMusic 0.3.3' --notes "$notes" --repo "$repo"
draft=$(gh api "repos/$repo/releases?per_page=100" --jq '.[] | select(.draft and .tag_name=="v0.3.3") | .id')
[[ "$draft" =~ ^[0-9]+$ ]]
url="repos/$repo/releases/$draft"
gh api "$url" > "$RUNNER_TEMP/draft.json"
jq -e --arg rev "$source_rev" '.draft and (.prerelease|not) and .tag_name=="v0.3.3" and .target_commitish==$rev and (.assets|length)==4' "$RUNNER_TEMP/draft.json"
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
