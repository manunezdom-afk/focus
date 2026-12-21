#!/usr/bin/env bash
# Compila Focus y sus pruebas en un simulador sin credenciales de distribución.
# FOCUS_SIMULATOR_UDID permite elegir un simulador ya instalado.
set -euo pipefail
cd "$(dirname "$0")/.."

if ! command -v xcodebuild >/dev/null || ! command -v xcrun >/dev/null; then
  echo "Se necesita macOS con Xcode y un simulador de iPhone instalado." >&2
  exit 1
fi

device="${FOCUS_SIMULATOR_UDID:-}"
if [[ -z "$device" ]]; then
  device="$(xcrun simctl list devices available -j | python3 -c '
import json, sys
choices = []
for runtime, devices in json.load(sys.stdin)["devices"].items():
    if ".iOS-" not in runtime:
        continue
    version = tuple(map(int, runtime.split(".iOS-")[1].split("-")))
    for dev in devices:
        if version[0] >= 17 and dev["name"].startswith("iPhone"):
            choices.append((version, dev["name"] in ("iPhone 17", "iPhone 16"), dev["udid"]))
if not choices:
    sys.exit("Instala un simulador de iPhone con iOS 17 o posterior.")
print(max(choices)[2])
')"
fi

xcodebuild -version
echo "Simulador de Focus: $device"
targets=(
  -only-testing:FocusTests
  -only-testing:FocusUITests/FocusCoreFlowTests/testManualTaskPersistsCanBeEditedCompletedAndReopened
  -only-testing:FocusUITests/FocusCoreFlowTests/testManualEventRoundTripAndEmptyTitleValidation
  -only-testing:FocusUITests/FocusCoreFlowTests/testHomeSwipeDeleteUndoAndRestart
  -only-testing:FocusUITests/FocusCoreFlowTests/testAgendaCanUndoDeletionFromItsMenu
  -only-testing:FocusUITests/HomeReleaseCandidateUITests/testVoiceVisualStatesAndDenial
)
xcodebuild -project ios-native/Focus.xcodeproj -scheme Focus \
  -configuration Debug -destination "platform=iOS Simulator,id=$device" \
  -derivedDataPath ios-native/build/tests -parallel-testing-enabled NO \
  -testLanguage es -testRegion CL "${targets[@]}" test
