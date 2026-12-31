#!/bin/bash
set -eu
cd "$(dirname "$0")"
export GLUE_PATH="${GLUE_PATH:-$PWD/examples/korolab-equipment}"
if [[ ! -f "$GLUE_PATH/main.glue" ]]; then
  echo "Missing Glue entry point at $GLUE_PATH/main.glue" >&2
  exit 1
fi
exec flutter run -d macos --enable-impeller --enable-flutter-gpu "$@"
