#!/bin/sh
# JDK 21 and Android SDK 37. Optional first argument selects a running emulator.
set -eu
repo=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
plugin="$repo/android"
"$plugin/gradlew" -p "$plugin" :testDebugUnitTest :assembleRelease
if [ "${1:-}" ]; then
  export ANDROID_SERIAL="$1"
  if ! "$plugin/gradlew" -p "$plugin" -PnativeUIEngineIntegrationTest :connectedDebugAndroidTest; then
    reports="$plugin/build/reports/androidTests/projection-failure"
    mkdir -p "$reports"
    for image in first-capture baseline actual; do
      adb exec-out run-as dev.rdlabo.capacitor.nativeui.test cat "cache/projection-failure/$image.png" > "$reports/$image.png" || true
    done
    exit 1
  fi
fi
