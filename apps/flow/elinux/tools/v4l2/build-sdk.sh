#!/bin/bash
# Cross-compile the WebRTC wrapper on Linux x86-64, as in the upstream build.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=${1:?pass a dedicated build directory}
mkdir -p "$root"
cd "$root"
root=$PWD
checkout() {
  local repo=$1 commit=$2 dir=$3
  if [[ ! -d $dir/.git ]]; then
    git init -q "$dir"
    git -C "$dir" fetch --depth=1 "https://github.com/webrtc-sdk/$repo.git" "$commit"
    git -C "$dir" checkout --detach FETCH_HEAD
  fi
  test "$(git -C "$dir" rev-parse HEAD)" = "$commit"
}
checkout webrtc-build 53945b3410b403cdcd1a96cd691102932d94fae6 driver
checkout libwebrtc 584149477d9c9232fc4ea47229d88a69e8201d10 upstream
wrapper=$(mktemp -d "$root/wrapper.XXXXXXXX")
git -C upstream archive HEAD | tar -xf - -C "$wrapper"
python3 "$here/prepare.py" "$wrapper"
if [[ ${PREPARE_ONLY:-0} == 1 ]]; then
  echo "Prepared $wrapper"
  exit 0
fi
python3 driver/scripts/build.py build libwebrtc_linux_arm64 \
  --no-history --jobs "${JOBS:-3}" --work-dir "$root/build" --libwebrtc-dir "$wrapper" \
  --commit 45da21b2e48019b9b7c4ef158e73aad7cfb7793e
zipfile=$root/build/_package/libwebrtc-linux-arm64-release.zip
sdk=$(mktemp -d "$root/sdk.XXXXXXXX")
unzip -q "$zipfile" -d "$sdk"
library=$(find "$sdk" -name libwebrtc.so -print -quit)
test -f "$library"
readelf -h "$library" | grep -q AArch64
strings "$library" | grep -F 'VISION_WEBRTC_V4L2' >/dev/null
echo "SDK root: $(dirname "$(dirname "$library")")"
