#!/bin/bash
set -eu
export XDG_RUNTIME_DIR=$(mktemp -d)
trap 'rm -rf "$XDG_RUNTIME_DIR"' EXIT
export HOME="$XDG_RUNTIME_DIR" PULSE_SERVER="unix:$XDG_RUNTIME_DIR/pulse/native"
unset XDG_CONFIG_HOME PIPEWIRE_REMOTE PIPEWIRE_RUNTIME_DIR PULSE_RUNTIME_PATH
dbus-run-session -- bash -eu -c '
export DBUS_SYSTEM_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS
children=()
cleanup() { kill "${children[@]}" 2>/dev/null || true; wait; }
trap cleanup EXIT
if [[ ${SERVER:-pipewire} == pulse ]]; then
 pulseaudio --exit-idle-time=-1 >"$XDG_RUNTIME_DIR"/av-pulse.log 2>&1 & children+=($!)
else
 pipewire >"$XDG_RUNTIME_DIR"/av-pw.log 2>&1 & children+=($!)
 for n in {1..50}; do [[ -S "$XDG_RUNTIME_DIR/pipewire-0" ]] && break; sleep .1; done
 wireplumber >"$XDG_RUNTIME_DIR"/av-wp.log 2>&1 & children+=($!)
 pipewire-pulse >"$XDG_RUNTIME_DIR"/av-pwp.log 2>&1 & children+=($!)
fi
for n in {1..50}; do pactl info >/dev/null 2>&1 && break; sleep .2; done
pactl info | grep "Server Name"
pactl load-module module-null-sink sink_name=TestOutput sink_properties=device.description=Speakers channels=2 rate=48000
sleep .5
pactl set-default-sink TestOutput
"$@"
' test "$@"
