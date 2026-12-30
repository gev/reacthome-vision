#!/bin/sh
set -eu
package=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
export GLUE_PATH="$package/examples/equipment"
if [ ! -f "$GLUE_PATH/main.glue" ]; then
  echo "Missing shared equipment library at $GLUE_PATH" >&2
  exit 1
fi
cd "$package/../../../apps/vision-3d/macos"
exec ./run.sh "$@"
