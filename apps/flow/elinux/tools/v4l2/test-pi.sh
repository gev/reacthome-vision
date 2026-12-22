#!/bin/bash
# Test generated Annex B access units. No camera, credentials or network needed.
set -euo pipefail
binary=${1:?pass the path to v4l2_smoke}
binary=$(realpath "$binary")
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
timeout 20 "$binary" --capacity
for size in 640x360 1280x720; do
  ffmpeg -v error -f lavfi -i "testsrc2=s=$size:r=30" -frames:v 90 \
    -pix_fmt yuv420p -c:v libx264 -preset ultrafast -tune zerolatency \
    -x264-params keyint=30:aud=1:repeat-headers=1 -f h264 "$size.h264"
  timeout 20 "$binary" "$size.h264" "$size.yuv"
  ffmpeg -v error -c:v h264 -i "$size.h264" -fps_mode passthrough \
    -f rawvideo -pix_fmt yuv420p reference.yuv -y
  test "$(stat -c %s reference.yuv)" = "$(stat -c %s "$size.yuv")"
  # Compare raw pictures at matching time bases, independently of parser PTS.
  fmt=(-f rawvideo -pix_fmt yuv420p -video_size "$size")
  ffmpeg -v error "${fmt[@]}" -i reference.yuv "${fmt[@]}" -i "$size.yuv" \
    -lavfi psnr=stats_file=psnr.txt -f null -
  awk '{ if ($3 != "mse_y:0.00" || substr($2,9)+0 > 0.1) exit 1 }
       END { if (NR != 90) exit 1 }' psnr.txt
done
cat 640x360.h264 1280x720.h264 > resize.h264
timeout 30 "$binary" resize.h264 resize.yuv
cat 640x360.yuv 1280x720.yuv | cmp - resize.yuv
timeout 20 "$binary" 640x360.h264 /dev/null &
pid=$!
timeout 20 "$binary" 640x360.h264 /dev/null
wait "$pid"
echo "V4L2 output, timestamps, resize and concurrent decoders passed"
