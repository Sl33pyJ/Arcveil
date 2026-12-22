#!/bin/bash
set -eu
export XDG_CONFIG_HOME=$(mktemp -d)
trap 'rm -rf "$XDG_CONFIG_HOME"' EXIT
./utility-test --ui
echo 'GUI routing, visibility and shutdown passed'
