#!/bin/sh
# Install the Janus `bsk` CLI (macOS arm64) from a 33j33/janus GitHub release.
# Unlike upstream's installer, this one refuses to install unless the archive
# matches the release's SHA256SUMS, and it never edits your shell profile.
#
#   curl -fsSL https://raw.githubusercontent.com/33j33/janus/main/install-janus.sh | sh
#
# Environment:
#   JANUS_VERSION    release tag to install (default: latest), e.g. janus-v0.7.0-j1
#   BSK_INSTALL_DIR  install directory (default: ~/.local/bin)
#   JANUS_REPO       GitHub owner/repo (default: 33j33/janus)
#   JANUS_BASE_URL   download base URL override, e.g. a local mirror for testing
#                    (requires JANUS_VERSION)
set -eu

REPO="${JANUS_REPO:-33j33/janus}"
TAG="${JANUS_VERSION:-latest}"
DIR="${BSK_INSTALL_DIR:-$HOME/.local/bin}"

fail() { echo "install-janus: $*" >&2; exit 1; }

[ "$(uname -s)" = "Darwin" ] && [ "$(uname -m)" = "arm64" ] \
  || fail "Janus releases currently ship bsk for macOS arm64 only; build from source elsewhere (docs/janus.md)"
command -v curl >/dev/null || fail "curl is required"
command -v shasum >/dev/null || fail "shasum is required"

if [ "$TAG" = "latest" ]; then
  [ -z "${JANUS_BASE_URL:-}" ] || fail "JANUS_BASE_URL requires JANUS_VERSION"
  TAG="$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" \
    | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -n 1)"
  [ -n "$TAG" ] || fail "could not find the latest release of $REPO (no published release yet, or the repo is not public)"
fi
case "$TAG" in
  janus-v*-j*) ;;
  *) fail "unexpected release tag: $TAG" ;;
esac

VERSION="${TAG#janus-v}"
BASE="${JANUS_BASE_URL:-https://github.com/$REPO/releases/download/$TAG}"
ASSET="janus-bsk-$VERSION-macos-arm64.tar.gz"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT INT TERM

echo "Downloading $ASSET ($TAG)"
curl -fsSL -o "$TMP/$ASSET" "$BASE/$ASSET" || fail "download failed: $BASE/$ASSET"
curl -fsSL -o "$TMP/SHA256SUMS" "$BASE/SHA256SUMS" || fail "download failed: $BASE/SHA256SUMS"

EXPECTED="$(awk -v f="$ASSET" '$2 == f || $2 == "*" f { print $1 }' "$TMP/SHA256SUMS")"
[ -n "$EXPECTED" ] || fail "SHA256SUMS has no entry for $ASSET; refusing to install"
ACTUAL="$(shasum -a 256 "$TMP/$ASSET" | awk '{ print $1 }')"
[ "$EXPECTED" = "$ACTUAL" ] || fail "checksum mismatch for $ASSET (expected $EXPECTED, got $ACTUAL); refusing to install"
echo "Checksum OK ($ACTUAL)"

tar -xzf "$TMP/$ASSET" -C "$TMP" bsk || fail "archive does not contain bsk"
mkdir -p "$DIR"
install -m 0755 "$TMP/bsk" "$DIR/bsk.tmp"
mv "$DIR/bsk.tmp" "$DIR/bsk"
echo "Installed $("$DIR/bsk" --version) to $DIR/bsk"

case ":$PATH:" in
  *":$DIR:"*) ;;
  *) echo "Note: $DIR is not on your PATH. Add it, e.g.: export PATH=\"$DIR:\$PATH\"" ;;
esac
cat <<EOF

Next steps:
  - If a bsk daemon is already running: bsk daemon restart
  - Install the Janus extension from the same release and pair it: bsk daemon pair
  - Install the agent skill: bsk install-skill
See https://github.com/$REPO/blob/main/docs/janus.md
EOF
