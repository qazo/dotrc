#!/usr/bin/env bash
# Install or update Zig in ~/opt/zig from the official ziglang.org tarball.
#
# Usage: update-zig.sh [VERSION] [--force]
#   VERSION  a release such as 0.17.1, or "master" for the latest dev build.
#            Defaults to the latest stable release.
#   --force  reinstall even when that version is already installed.
set -euo pipefail

dest="$HOME/opt/zig"
index_url="https://ziglang.org/download/index.json"

die() { echo "error: $*" >&2; exit 1; }

want="" force=0
for arg in "$@"; do
	case "$arg" in
	--force) force=1 ;;
	-h|--help) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
	-*) echo "error: unknown option: $arg" >&2; exit 2 ;;
	*)
		[ -z "$want" ] || { echo "error: only one VERSION allowed (got '$want' and '$arg')" >&2; exit 2; }
		want="$arg"
		;;
	esac
done

[ "$(uname -s)" = Linux ] || die "only Linux is supported (this is $(uname -s))"
case "$(uname -m)" in
x86_64) target="x86_64-linux" ;;
aarch64|arm64) target="aarch64-linux" ;;
*) die "unsupported architecture: $(uname -m)" ;;
esac

echo "Fetching release index..."
index=$(curl --fail --silent --show-error --location "$index_url")

if [ -z "$want" ]; then
	# Latest stable: the highest purely numeric version key.
	want=$(jq -r '[keys[] | select(test("^[0-9]+(\\.[0-9]+)*$"))]
		| sort_by(split(".") | map(tonumber)) | last // empty' <<<"$index")
	[ -n "$want" ] || die "no stable release found in $index_url"
fi

entry=$(jq -c --arg v "$want" --arg t "$target" '.[$v][$t] // empty' <<<"$index")
[ -n "$entry" ] || die "no $target build for version '$want'"

if [ "$want" = master ]; then
	version=$(jq -r '.master.version // empty' <<<"$index")
	[ -n "$version" ] || die "release index has no version for master"
else
	version="$want"
fi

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
old="$work/zig-old"

# On any exit, put the previous install back if the swap did not finish,
# then remove the work directory.
cleanup() {
	if [ ! -e "$dest" ] && [ -e "$old" ]; then
		echo "Restoring previous install to $dest" >&2
		mv "$old" "$dest"
	fi
	rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

tarball="$work/$(basename "$url")"
echo "Downloading $url"
curl --fail --location --progress-bar --output "$tarball" "$url"

echo "Verifying SHA-256..."
echo "$sha  $tarball" | sha256sum --check --quiet

echo "Extracting..."
tar -xJf "$tarball" -C "$work"
new="$work/$(basename "$url" .tar.xz)"
[ -x "$new/zig" ] || die "extracted archive has no zig binary at $new"

# Swap in the new version. Until the check below passes, cleanup restores
# the old install if anything fails or the script is interrupted.
[ -e "$dest" ] && mv "$dest" "$old"
mv "$new" "$dest"
got=$("$dest/zig" version 2>/dev/null || true)
if [ "$got" != "$version" ]; then
	rm -rf "$dest"
	die "new zig reports '$got', expected '$version'; restoring previous install"
fi

echo "Zig ${installed:-(none)} -> $got installed at $dest"
if [ -z "$installed" ]; then
	echo "First install: open a new login shell, or run: export PATH=\"$dest:\$PATH\""
fi
