#!/bin/bash
# Regenerate <device>.json after a release build.
# Run from the android tree root, cwd of this repo checked out elsewhere:
#   /path/to/ota/gen_ota_json.sh <device> <version> <tag> <repo-dir>
# e.g.: /path/to/ota/gen_ota_json.sh gts7xllite 23.2 20261025 /path/to/ota
set -euo pipefail
DEVICE="${1:?usage: gen_ota_json.sh <device> <version> <tag> <repo-dir>}"
VERSION="${2:?}"
TAG="${3:?}"
REPO="${4:?}"
OUT="out/target/product/$DEVICE"
ZIP="lineage-$VERSION-$TAG-UNOFFICIAL-$DEVICE.zip"
[ -f "$OUT/$ZIP" ] || { echo "missing $OUT/$ZIP"; exit 1; }

DATETIME=$(grep -oP '^ro\.build\.date\.utc=\K\d+' "$OUT/system/build.prop")
INCR=$(grep -oP '^ro\.build\.version\.incremental=\K\S+' "$OUT/system/build.prop")
SDK=$(grep -oP '^ro\.build\.version\.sdk=\K\d+' "$OUT/system/build.prop")
SPL=$(grep -oP '^ro\.build\.version\.security_patch=\K\S+' "$OUT/system/build.prop")
SIZE=$(stat -c%s "$OUT/$ZIP")
ID=$(sha256sum "$OUT/$ZIP" | cut -d' ' -f1)
URL="https://github.com/Blitzhagen/android_device_samsung_${DEVICE}/releases/download/lineage-$VERSION-$TAG/$ZIP"

gen_json() {
python3 - "$DATETIME" "$ZIP" "$ID" "$SIZE" "$1" "$VERSION" "$SDK" "$SPL" <<'PY'
import json, sys
dt, fn, sid, size, url, ver, sdk, spl = sys.argv[1:9]
# Updater (packages/apps/Updater, Android 17+) expects a bare array with
# files[] entries — the old {"response": [...]} wrapper was the v1 schema.
# os_sdk_level is required: missing/older values get filtered as
# "older than current Android version".
print(json.dumps([{"datetime": int(dt), "type": "UNOFFICIAL",
    "version": ver, "files": [{"filename": fn, "sha256": sid,
    "size": int(size), "url": url, "os_sdk_level": int(sdk),
    "os_patch_level": spl}]}], indent=2))
PY
}

# Legacy entry point: devices on builds predating the {incr} URI scheme
# fetch <device>.json — always points to the newest full zip.
gen_json "$URL" > "$REPO/$DEVICE.json"
echo "wrote $REPO/$DEVICE.json for $ZIP"

# Per-source-build feed: devices on a {incr}-scheme build fetch
# <device>-<their_incr>.json. Emit one per previously published incr file
# (each points at the new release — delta URL can replace full later),
# plus a self-entry for this build's own incr.
for f in "$REPO/$DEVICE"-*.json; do
    [ -e "$f" ] || continue
    gen_json "$URL" > "$f"
    echo "updated $f -> $ZIP"
done
gen_json "$URL" > "$REPO/$DEVICE-$INCR.json"
echo "wrote $REPO/$DEVICE-$INCR.json (self) for $ZIP"
