#!/bin/sh
# Show or hide the panel, starting it on first use. It runs apart from omarchy-shell,
# from a runtime folder that links in Omarchy's own UI kit.
src="$(dirname "$(readlink -f "$0")")/app"
app="$XDG_RUNTIME_DIR/rustgrid-panel"
mkdir -p "$app"
ln -sfn "$src/shell.qml" "$app/shell.qml"
for d in Ui Commons; do ln -sfn "${OMARCHY_PATH:-/usr/share/omarchy}/shell/$d" "$app/$d"; done
qs ipc -p "$app" call grid toggle >/dev/null 2>&1 || exec quickshell -n -d -p "$app"
