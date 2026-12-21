# Install and run Janus

Janus is an unofficial, security-hardened fork of
[Tencent/BrowserSkill](https://github.com/Tencent/BrowserSkill). It is **not affiliated with
Tencent**. It has two parts: the `bsk` CLI/daemon and the **Janus** browser extension. They talk
only over `127.0.0.1` and must be **paired** before they work together.

You can install from a **release** (no Rust or Node needed) or **build from source**.

## Option A: install a release

Releases currently ship the CLI for **macOS on Apple Silicon (arm64)** and the extension for
**Chrome/Edge** and **Firefox**. On other platforms, use Option B.

### 1. Install the CLI

```sh
curl -fsSL https://raw.githubusercontent.com/33j33/janus/main/install-janus.sh | sh
```

The script downloads `janus-bsk-<version>-macos-arm64.tar.gz` from the latest release, refuses to
install unless it matches the release's `SHA256SUMS`, and installs `bsk` into `~/.local/bin`
(set `BSK_INSTALL_DIR` to change this). It does not edit your shell profile; add `~/.local/bin` to
`PATH` if needed. Settings must be given to `sh`, not `curl`, for example to pin a version:

```sh
curl -fsSL https://raw.githubusercontent.com/33j33/janus/main/install-janus.sh | JANUS_VERSION=janus-v0.7.0-j1 sh
```

Manual alternative: download the tarball and `SHA256SUMS` from the release page, then run
`shasum -a 256 -c SHA256SUMS --ignore-missing` and extract. A tarball downloaded **in a browser**
is quarantined by macOS; clear it with `xattr -d com.apple.quarantine bsk` after verifying the
checksum. Downloads made with `curl` are not quarantined.

### 2. Install the extension

**Chrome / Edge:** download `janus-extension-<version>-chrome.zip`, unzip it into a folder you
will keep (for example `~/Applications/janus-extension`), open `chrome://extensions`, turn on
**Developer mode**, click **Load unpacked** and select that folder. Keep the folder in the same
place: Chrome derives the extension ID from it, and moving it means pairing again.

**Firefox:** download `janus-extension-<version>-firefox.zip`. Janus is not signed by Mozilla. On
Firefox Release, open `about:debugging#/runtime/this-firefox`, choose **Load Temporary Add-on**
and select the zip (or `manifest.json` from the unzipped folder); Firefox removes it on restart,
including the restart done by `bsk browser enhance`. Firefox Developer Edition, Nightly and ESR
can keep it installed if `xpinstall.signatures.required` is `false` in `about:config`.

Continue with [Pair and verify](#pair-and-verify).

## Option B: build from source

Prerequisites (macOS): Xcode Command Line Tools (`xcode-select --install`), Rust via
[rustup](https://rustup.rs) (the repo's `rust-toolchain.toml` selects stable; 1.89+), Node.js
20.19+ or 22.12+, and pnpm 10.17 via Corepack (`corepack enable`). Linux works the same way; on
Windows see [AGENT_INSTALL.md](../AGENT_INSTALL.md#1-install-the-cli).

```sh
git clone https://github.com/33j33/janus.git && cd janus

# CLI
cargo build --release -p bsk --locked
mkdir -p ~/.local/bin
install -m 0755 target/release/bsk ~/.local/bin/bsk

# Extension (install scripts disabled; wxt prepare runs explicitly)
pnpm install --frozen-lockfile --ignore-scripts
pnpm --filter @browser-skill/extension exec wxt prepare
pnpm ext:build             # Chrome/Edge  -> apps/extension/dist/chrome-mv3
pnpm ext:build:firefox     # Firefox      -> apps/extension/dist/firefox-mv3
```

Copy `apps/extension/dist/chrome-mv3` to a folder you will keep and **Load unpacked** it as in
Option A (rebuilding the repo then doesn't change what Chrome loads). For Firefox, load
`apps/extension/dist/firefox-mv3/manifest.json` as a temporary add-on.

## Pair and verify

```sh
bsk daemon pair            # prints a one-time ws://127.0.0.1:52800/#bsk-local.v1... link
```

Click the Janus extension icon, paste the link into **Connection settings → Pairing link** and
save; the popup should show **Verified**. Pairing is required: the daemon and the extension both
refuse unpaired connections. Each browser or profile is paired separately.

```sh
bsk browsers               # your browser should be listed
bsk doctor                 # all checks should pass
```

## Install the agent skill

```sh
bsk install-skill --list            # show supported agent harnesses
bsk install-skill --harness claude-code   # or --all / another harness id
```

Then ask your agent, for example, "open example.com and summarize it".

## Update

`bsk update` is disabled in Janus; nothing updates itself.

- **Release:** run the install script again (or with `JANUS_VERSION=<tag>`), then
  `bsk daemon restart`. Replace the extension folder with the new zip's contents and click
  **reload** on the extension in `chrome://extensions`.
- **Source:** pull and review the new commits, rebuild and reinstall the CLI, run
  `bsk daemon restart`, rebuild the extension, copy it over your kept folder and reload it.

Pairing survives updates as long as the extension folder stays in the same place.

## Publish a release (maintainers)

Releases are built locally on an Apple Silicon Mac from a clean, pushed `main` (GitHub Actions is
off for this repo):

```sh
scripts/janus-release.sh janus-v0.7.0-j1            # build into release/<tag>/
scripts/janus-release.sh janus-v0.7.0-j1 --publish  # also create a DRAFT GitHub release
```

Review the draft on GitHub (assets, `SHA256SUMS`, notes), then publish it.
