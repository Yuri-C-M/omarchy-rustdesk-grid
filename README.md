# RustDesk Grid (experimental)

Several RustDesk sessions side by side in one Omarchy-themed panel. Each tile is a real
RustDesk window shown by a small Wayland compositor inside the panel.

![The panel with stand-in windows](preview.png)

## Requirements

Omarchy, `rustdesk` and `qt6-wayland`. RustDesk must use its English interface: the panel reads
window titles to recognise remote desktop sessions.

## Install


    omarchy plugin add https://github.com/Yuri-C-M/omarchy-rustdesk-grid.git --enable

In RustDesk, turn off "open new connections in tabs" and, for multi-monitor PCs, turn on
"show displays as individual windows". Quit other RustDesk windows before connecting.

## How it runs

The panel is a **separate Quickshell process**, started from the bar icon, so that a crash in it
does not take down the Omarchy shell. It links to Omarchy's installed UI kit at runtime.
Computer names and IDs are saved in `~/.config/omarchy/rustgrid.json`. It stores no passwords;
connections and passwords are handled by RustDesk.

## Limitations

- Video is rendered on the CPU.
- Programs running as your user can open a window in the panel through its Wayland socket.
- Copy and paste between the host and sessions is unlikely to work.
- Compositor shortcuts act on your machine, not the remote one.
- Lightly tested. A crash when opening a third session was reported; a fix is included but unconfirmed.

## Remove

    qs kill -p "$XDG_RUNTIME_DIR/rustgrid-panel"
    omarchy plugin remove yuri-c-m.rustgrid
    rm ~/.config/omarchy/rustgrid.json

## Use responsibly

Only connect to computers you own or are authorised to access.

MIT licensed. An independent project, not affiliated with or endorsed by RustDesk or Omarchy.
RustDesk is a trademark of its owner and is not bundled with this plugin.
