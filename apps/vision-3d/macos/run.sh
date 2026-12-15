#!/bin/bash
GLUE_PATH="${GLUE_PATH:-$PWD/../../../packages/apps/vision-3d/examples/korolab}" \
  flutter run -d macos --enable-impeller --enable-flutter-gpu "$@"
