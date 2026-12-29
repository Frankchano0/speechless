#!/bin/bash
set -euo pipefail

if [[ $# -lt 2 ]]; then
  echo "Usage: $0 <version-without-v> <path-to-Speechless.app>" >&2
  exit 1
fi

VERSION="${1#v}"
APP_PATH="$2"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="${RELEASE_OUT:-$(mktemp -d "${TMPDIR:-/tmp}/speechless-release-${VERSION}.XXXXXX")}"
WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/speechless-sign-${VERSION}.XXXXXX")"

cleanup() {
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

if [[ ! -d "$APP_PATH/Contents" ]]; then
  echo "Not an app bundle: $APP_PATH" >&2
  exit 1
fi

mkdir -p "$OUT_DIR"
ditto --norsrc --noextattr "$APP_PATH" "$WORK_DIR/Speechless.app"
xattr -cr "$WORK_DIR/Speechless.app"
codesign --force --deep --sign - "$WORK_DIR/Speechless.app"
codesign --verify --deep --strict "$WORK_DIR/Speechless.app"

DMG_PATH="$OUT_DIR/Speechless-v${VERSION}.dmg"
rm -f "$DMG_PATH"
hdiutil create -volname "Speechless" -srcfolder "$WORK_DIR/Speechless.app" -ov -format UDZO "$DMG_PATH" >/dev/null

SUMS_PATH="$OUT_DIR/SHA256SUMS.txt"
(cd "$OUT_DIR" && shasum -a 256 "Speechless-v${VERSION}.dmg" > "$SUMS_PATH")

SOURCE_ZIP="$OUT_DIR/Speechless-v${VERSION}-source.zip"
git -C "$ROOT" archive --format=zip --prefix="speechless-${VERSION}/" -o "$SOURCE_ZIP" HEAD

echo "DMG: $DMG_PATH"
echo "Checksums: $SUMS_PATH"
echo "Source: $SOURCE_ZIP"
