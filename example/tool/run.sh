#!/usr/bin/env bash
set -euo pipefail

# Default is a release build (the SDK default). Pass "dev" explicitly for a dev
# build that does not load the white-box library.
#
#   ./example/tool/run.sh
#   ./example/tool/run.sh dev
MODE="release"
if [ "${1:-}" = "dev" ] || [ "${1:-}" = "release" ]; then
  MODE="$1"
  shift
fi

cd "$(dirname "$0")/.."
flutter run -d macos --dart-define=FLY_SDK_MODE="$MODE" "$@"
