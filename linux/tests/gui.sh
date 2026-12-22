#!/bin/bash
set -eu
export XDG_CONFIG_HOME=$(mktemp -d)
mkdir -p "$XDG_CONFIG_HOME/sl33py_builds"
printf "[General]\ntheme=Ember\nfrequency=0\n" >"$XDG_CONFIG_HOME/sl33py_builds/Arcveil.conf"
"${APP:-./arcveil}" >"$XDG_CONFIG_HOME/gui.log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; cat "$XDG_CONFIG_HOME/gui.log"; rm -rf "$XDG_CONFIG_HOME"' EXIT
for n in {1..35}; do
 w=$(xdotool search --onlyvisible --name '^Arcveil$'|head -1)
 if [[ -n $w ]]; then break; fi
 sleep .25
done
[[ -n $w ]]
sleep 3
click() { xdotool mousemove --window "$w" "$1" "$2" click 1; sleep 1; }
click 348 194
click 232 261
sleep 1
[[ $(pactl list short sinks | grep -c arcveil_) == 1 ]]
if [[ -n ${SHOTS:-} ]]; then import -window "$w" "$SHOTS/Studio.png"; fi
click 348 405
sleep 1
[[ $(pactl list short sinks | grep -c arcveil_) == 2 ]]
click 48 231
for n in {1..10}; do
  xdotool mousemove --window "$w" 360 28 click 1
  sleep .055
done
sleep .6
click 360 28
if [[ -n ${SHOTS:-} ]]; then import -window "$w" "$SHOTS/Settings.png"; fi
xdotool windowfocus "$w"
xdotool key ctrl+q
wait "$pid"
pactl list short sinks >"$XDG_CONFIG_HOME/sinks"
if grep -q arcveil_ "$XDG_CONFIG_HOME/sinks"; then exit 1; fi
echo 'GUI routing and shutdown passed'
