#!/usr/bin/env bash
# Build Janus release artifacts locally and (optionally) upload them as a
# DRAFT GitHub release. GitHub Actions is off for this repo, so releases are
# built on a maintainer's machine from a clean, pushed `main`.
#
# Artifacts (in release/<tag>/):
#   janus-bsk-<version>-macos-arm64.tar.gz   bsk CLI for Apple Silicon
#   janus-extension-<version>-chrome.zip     unpacked-loadable Chrome/Edge build
#   janus-extension-<version>-firefox.zip    unsigned Firefox MV3 build
#   SHA256SUMS                               checksums for all of the above
#
# Usage:
#   scripts/janus-release.sh <tag> [--publish]
#     <tag>      janus-v<upstream-version>-j<N>, e.g. janus-v0.7.0-j1
#     --publish  create a DRAFT release in 33j33/janus with the artifacts;
#                review it on GitHub, then publish it by hand.
set -euo pipefail

REPO="33j33/janus"

die() { echo "janus-release: $*" >&2; exit 1; }

tag="${1:-}"
publish="${2:-}"
[[ -n "$tag" ]] || die "usage: $0 <janus-vX.Y.Z-jN> [--publish]"
[[ "$tag" =~ ^janus-v[0-9]+\.[0-9]+\.[0-9]+-j[0-9]+$ ]] || die "tag must look like janus-v0.7.0-j1"
[[ -z "$publish" || "$publish" == "--publish" ]] || die "unknown option: $publish"

root="$(git rev-parse --show-toplevel)"
cd "$root"

[[ "$(uname -s)" == "Darwin" && "$(uname -m)" == "arm64" ]] \
  || die "only macOS arm64 builds are produced; run this on an Apple Silicon Mac"
[[ -z "$(git status --porcelain)" ]] || die "working tree is not clean"
[[ "$(git rev-parse --abbrev-ref HEAD)" == "main" ]] || die "release from main"
git fetch -q origin main
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] \
  || die "local main is not identical to origin/main; push or pull first"

version="${tag#janus-v}"
upstream="${version%-j*}"
cargo_version="$(sed -n '/^\[workspace.package\]/,/^\[/s/^version = "\(.*\)"/\1/p' Cargo.toml)"
ext_version="$(node -p 'require("./apps/extension/package.json").version')"
[[ "$upstream" == "$cargo_version" && "$upstream" == "$ext_version" ]] \
  || die "tag base version $upstream != Cargo $cargo_version / extension $ext_version"
if [[ "$publish" == "--publish" ]]; then
  gh auth status >/dev/null 2>&1 || die "gh is not installed or not logged in"
  if err="$(gh release view "$tag" --repo "$REPO" 2>&1 >/dev/null)"; then
    die "release $tag already exists in $REPO"
  elif [[ "$err" != *"release not found"* ]]; then
    die "gh release view failed: $err"
  fi
fi

commit="$(git rev-parse HEAD)"
out="release/$tag"
rm -rf "$out"
mkdir -p "$out"

echo "==> Building bsk (release, locked) at ${commit:0:8}"
cargo build --release -p bsk --locked

echo "==> Installing locked JS dependencies (no install scripts)"
pnpm install --frozen-lockfile --ignore-scripts
pnpm --filter @browser-skill/extension exec wxt prepare

echo "==> Building extension zips"
pnpm ext:build:zip
pnpm ext:zip:firefox

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
cp target/release/bsk "$stage/bsk"
tar -C "$stage" -czf "$out/janus-bsk-$version-macos-arm64.tar.gz" bsk
cp "apps/extension/dist/browser-skillextension-$ext_version-chrome.zip" \
  "$out/janus-extension-$version-chrome.zip"
cp "apps/extension/dist/browser-skillextension-$ext_version-firefox.zip" \
  "$out/janus-extension-$version-firefox.zip"

# Sanity checks: the packaged extension must be the Janus build.
for zip in "$out"/janus-extension-*.zip; do
  name="$(unzip -p "$zip" manifest.json | node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>console.log(JSON.parse(s).name))')"
  [[ "$name" == "Janus" ]] || die "$zip has manifest name '$name', expected 'Janus'"
done

(cd "$out" && shasum -a 256 janus-* > SHA256SUMS)

cat > "$out/NOTES.md" <<EOF
Unofficial, security-hardened fork of Tencent/BrowserSkill. **Not affiliated with Tencent.**

Built locally on macOS arm64 from \`main\` at \`$commit\` (upstream base $upstream).

| File | What |
|---|---|
| \`janus-bsk-$version-macos-arm64.tar.gz\` | \`bsk\` CLI for Apple Silicon Macs |
| \`janus-extension-$version-chrome.zip\` | Chrome/Edge extension: unzip, then **Load unpacked** |
| \`janus-extension-$version-firefox.zip\` | Firefox extension (unsigned): temporary add-on, or Developer Edition/Nightly/ESR |
| \`SHA256SUMS\` | SHA-256 checksums |

Install and verify: see [docs/janus.md](https://github.com/$REPO/blob/main/docs/janus.md).
Local pairing is required (\`bsk daemon pair\`). \`bsk update\` is disabled; upgrade by installing a newer release.

\`\`\`
$(cat "$out/SHA256SUMS")
\`\`\`
EOF

echo "==> Artifacts in $out:"
ls -l "$out"
cat "$out/SHA256SUMS"

if [[ "$publish" == "--publish" ]]; then
  echo "==> Creating DRAFT release $tag in $REPO"
  gh release create "$tag" --repo "$REPO" --draft --target "$commit" \
    --title "Janus $version" --notes-file "$out/NOTES.md" \
    "$out"/janus-* "$out/SHA256SUMS"
  echo "Draft created. Review it on GitHub, then publish it manually."
fi
