#!/usr/bin/env bash
# Install or update Zig in ~/opt/zig from the official ziglang.org tarball.
#
# Usage: update-zig [VERSION] [--force]
#   VERSION  a release such as 0.17.1, or "master" for the latest dev build.
#            Defaults to the latest stable release.
#   --force  reinstall even when that version is already installed.
set -euo pipefail

dest="$HOME/opt/zig"
index_url="https://ziglang.org/download/index.json"

want="" force=0
for arg in "$@"; do
	case "$arg" in
	--force) force=1 ;;
	-h|--help) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
	-*) echo "error: unknown option: $arg" >&2; exit 2 ;;
	*) want="$arg" ;;
	esac
done

case "$(uname -m)" in
x86_64) target="x86_64-linux" ;;
aarch64|arm64) target="aarch64-linux" ;;
*) echo "error: unsupported architecture: $(uname -m)" >&2; exit 1 ;;
esac

echo "Fetching release index..."
index=$(curl --fail --silent --show-error --location "$index_url")

if [ -z "$want" ]; then
	# Latest stable: the highest key that is not "master".
	want=$(jq -r 'keys - ["master"] | sort_by(split(".") | map(tonumber)) | last' <<<"$index")
fi

entry=$(jq -c --arg v "$want" --arg t "$target" '.[$v][$t] // empty' <<<"$index")
[ -n "$entry" ] || { echo "error: no $target build for version '$want'" >&2; exit 1; }
[ "$want" = master ] && version=$(jq -r '.master.version' <<<"$index") || version="$want"

url=$(jq -r '.tarball' <<<"$entry")
sha=$(jq -r '.shasum' <<<"$entry")

installed=""
[ -x "$dest/zig" ] && installed=$("$dest/zig" version 2>/dev/null || true)
echo "Installed: ${installed:-none}"
echo "Target:    $version"
if [ "$installed" = "$version" ] && [ "$force" -eq 0 ]; then
	echo "Already up to date."
	exit 0
fi

# Work next to the destination so the final rename stays on one filesystem.
mkdir -p "$(dirname "$dest")"
work=$(mktemp -d "$(dirname "$dest")/.zig-update.XXXXXX")
trap 'rm -rf "$work"' EXIT

tarball="$work/$(basename "$url")"
echo "Downloading $url"
curl --fail --location --progress-bar --output "$tarball" "$url"

echo "Verifying SHA-256..."
echo "$sha  $tarball" | sha256sum --check --quiet

echo "Extracting..."
tar -xJf "$tarball" -C "$work"
new="$work/$(basename "$url" .tar.xz)"
[ -x "$new/zig" ] || { echo "error: extracted archive has no zig binary at $new" >&2; exit 1; }

# Swap in the new version, keeping the old one until the new one runs.
old="$work/zig-old"
[ -e "$dest" ] && mv "$dest" "$old"
mv "$new" "$dest"
got=$("$dest/zig" version 2>/dev/null || true)
if [ "$got" != "$version" ]; then
	echo "error: new zig reports '$got', expected '$version'; restoring previous install" >&2
	rm -rf "$dest"
	[ -e "$old" ] && mv "$old" "$dest"
	exit 1
fi

echo "Zig ${installed:-(none)} -> $got installed at $dest"
