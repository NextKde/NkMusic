#!/usr/bin/env bash
# Single-use handoff. Never replace, delete or retag a release, including a draft.
set -euo pipefail
repo=NextKde/NkMusic
source_rev=b31792308f6c6bdd5dae9585bd0acd04a7989d80
tag=v0.3.2
files="$RUNNER_TEMP/kmusic-032-signed"
test "$GITHUB_REPOSITORY" = "$repo"
test "$GITHUB_REF" = refs/heads/main
test "$GITHUB_EVENT_NAME" = push
test "$(git rev-parse HEAD)" = "$GITHUB_SHA"
test "$(git rev-parse HEAD^1)" = "$source_rev"
git diff --exit-code --quiet "$source_rev" HEAD -- . ':!.github/kmusic-032/' ':!.github/workflows/signed-kmusic-032.yml'

current() {
    local refs
    refs=$(git ls-remote --refs origin refs/heads/main "refs/tags/$tag")
    test "$refs" = "$GITHUB_SHA"$'\trefs/heads/main'
    test "$(gh api "repos/$repo/releases/latest" --jq '[.id,.tag_name]|@tsv')" = $'502501973\tv0.3.0'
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
existing=$(gh api --paginate "repos/$repo/releases" --jq '.[] | select(.tag_name=="v0.3.2") | .id')
test -z "$existing"

# The read-only native jobs have exercised these exact files. Recheck each byte
# against the reviewed digests before staging any public change.
python3 -I - "$files" <<'PY'
import hashlib, pathlib, runpy, sys
root = pathlib.Path(sys.argv[1])
pins = runpy.run_path(".github/kmusic-032/restore.py")["FILES"]
if set(p.name for p in root.iterdir()) != set(pins):
    raise ValueError("Unexpected release files")
for name, (size, digest) in pins.items():
    file = root / name
    if file.is_symlink() or not file.is_file() or file.stat().st_size != size or hashlib.sha256(file.read_bytes()).hexdigest() != digest:
        raise ValueError("Modified release file")
PY
notes="KMusic 0.3.2 uses the shared sidebar material and window controls. Signed Flatpak bundles are available for x86_64 and aarch64 with KDE Platform 6.11.

KMusic 0.3.2 统一了侧栏材质和窗口控制按钮。提供 x86_64 和 aarch64 两种架构的已签名 Flatpak，使用 KDE Platform 6.11。

Source: $source_rev"
gh release create "$tag" "$files"/* --draft --target "$source_rev" --title 'KMusic 0.3.2' --notes "$notes" --repo "$repo"
draft=$(gh api "repos/$repo/releases?per_page=100" --jq '.[] | select(.draft and .tag_name=="v0.3.2") | .id')
[[ "$draft" =~ ^[0-9]+$ ]]
url="repos/$repo/releases/$draft"
gh api "$url" > "$RUNNER_TEMP/draft.json"
jq -e --arg rev "$source_rev" '.draft and (.prerelease|not) and .tag_name=="v0.3.2" and .target_commitish==$rev and (.assets|length)==4' "$RUNNER_TEMP/draft.json"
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
