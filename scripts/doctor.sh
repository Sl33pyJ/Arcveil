#!/bin/bash
# Read-only environment check. Does not install packages or change routing.
set -u
missing=0
check() { if command -v "$1" >/dev/null 2>&1; then echo "OK: $1"; else echo "MISSING: $1"; missing=1; fi; }
case "$(uname -s)" in
 Darwin)
  echo "macOS $(sw_vers -productVersion) · $(uname -m)"
  [[ $(uname -m) == arm64 ]] || { echo 'Required: Apple Silicon arm64 for the supported Mac build'; missing=1; }
  version=$(sw_vers -productVersion); [[ ${version%%.*} -ge 15 ]] || { echo "Required: macOS 15 or newer"; missing=1; }
  check swift; check clang; check xcrun; check codesign; check iconutil; check python3
  if xcrun --show-sdk-path >/dev/null 2>&1; then echo 'OK: selected Apple SDK'; else echo 'MISSING: select Xcode or Command Line Tools with a current macOS SDK'; missing=1; fi
  echo 'System audio permission is checked by macOS when a source is linked; it is not inferred here.'
  ;;
 Linux)
  echo "Linux · $(uname -m)"
  check c++;check make;check pkg-config;check python3;check pactl
  if pkg-config --exists Qt5Widgets Qt5Concurrent Qt5DBus libpulse-simple 2>/dev/null; then echo 'OK: Qt 5 and libpulse development files'; else echo 'MISSING: Qt5Widgets Qt5Concurrent Qt5DBus or libpulse-simple'; missing=1; fi
  if pactl info >/dev/null 2>&1; then echo 'OK: desktop PulseAudio interface reachable'; else echo 'NOTE: no desktop audio server available; compilation and isolated tests remain possible'; fi
  [[ $(id -u) != 0 ]] || echo 'NOTE: run the app and routing tests as a desktop/non-root test user.'
  ;;
 *) echo 'Unsupported build host';exit 1;;
esac
exit "$missing"
