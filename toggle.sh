#!/bin/sh
# Show or hide the panel, starting it on first use. It runs apart from omarchy-shell,
# from a runtime folder that links in Omarchy's own UI kit.
src="$(dirname "$(readlink -f "$0")")/app"
app="${XDG_RUNTIME_DIR:?needs a desktop session}/rustgrid-panel"
mkdir -p "$app" || exit 1
for cmd in quickshell rustdesk; do
  command -v "$cmd" >/dev/null || { notify-send "RustDesk Grid" "$cmd is not installed"; exit 1; }
done
ln -sfn "$src/shell.qml" "$app/shell.qml"
for d in Ui Commons; do ln -sfn "${OMARCHY_PATH:-/usr/share/omarchy}/shell/$d" "$app/$d"; done
# $1 is the screen of the bar that was clicked. A panel started by an older
# version has no toggleOn, so fall back to a plain toggle.
# (qs exits 0 for a missing function, so look for it first.)
if qs ipc -p "$app" show 2>/dev/null | grep -q toggleOn; then
  exec qs ipc -p "$app" call grid toggleOn "${1:-}"
fi
qs ipc -p "$app" call grid toggle >/dev/null 2>&1 && exit
RUSTGRID_SCREEN="${1:-}" exec quickshell -n -d -p "$app"
