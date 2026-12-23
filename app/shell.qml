import QtQuick
import QtQuick.Window
import QtQuick.Controls as QQC
import QtWayland.Compositor
import QtWayland.Compositor.XdgShell
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

ShellRoot {
  id: shell
  property var computers: []
  property bool showHome: false
  property int zoomed: -1
  readonly property color fg: Commons.Color.popups.text
  readonly property color accent: Commons.Color.accent
  property bool open: true
  property bool expanded: false
  property string form: ""          // "", "add", "rename" or "menu"
  property int picked: -1
  onFormChanged: if (form === "add") { nameField.clear(); idField.clear() }
  property var sessions: ({})       // computer id -> tile index
  property int sessionCount: 0
  property var queue: []
  property bool confirmDisconnect: false
  // The screen the panel is on; empty means the largest.
  property string screenName: Quickshell.env("RUSTGRID_SCREEN") || ""
  readonly property var nestEnv: ({ WAYLAND_DISPLAY: "rustgrid", GDK_BACKEND: "wayland", DISPLAY: "", LIBGL_ALWAYS_SOFTWARE: "1" })

  // IDs reach RustDesk as arguments, so none may look like an option.
  function validId(id) { return typeof id === "string" && /^[A-Za-z0-9_][A-Za-z0-9_@.\-:]{2,80}$/.test(id) }
  function connectTo(flag, id) {
    if (!validId(id)) return
    run([flag, id]); checkOutside.running = true
  }
  function run(args) { Quickshell.execDetached({ command: ["rustdesk"].concat(args), environment: nestEnv }) }
  // Window titles start "id@hostname"; show the saved name in its place.
  function label(title) {
    var text = title.replace(" - RustDesk", "")
    var id = text.split(/[@ ]/)[0]
    var c = computers.find(c => c.id === id)
    return c && c.name !== c.id ? text.replace(/^\S+/, () => c.name) : text
  }
  property bool storeBroken: false
  function save() { if (!storeBroken) store.setText(JSON.stringify(computers, null, 2)) }
  function load(raw) {
    try {
      var list = JSON.parse(raw)
      if (!Array.isArray(list)) throw new Error("not a list")
      computers = list.filter(c => c && validId(c.id)).map(c => ({ name: String(c.name || c.id).slice(0, 80), id: c.id }))
      storeBroken = computers.length !== list.length
    } catch (e) { storeBroken = true }
  }
  function add(name, id) {
    id = id.replace(/\s/g, "")
    if (!validId(id)) return false
    computers = computers.filter(c => c.id !== id).concat([{ name: name.trim() || id, id: id }]); save(); return true
  }
  function rename(index, name) {
    computers = computers.map((c, i) => i === index ? { name: name.trim() || c.id, id: c.id } : c); save()
  }
  function remove(index) { form = ""; picked = -1; computers = computers.filter((c, i) => i !== index); save() }
  function initials(name) {
    if (/^\d+$/.test(name)) return name.slice(-2)
    var words = name.split(/[\s\-_.]+/).filter(w => w)
    return (words.length > 1 ? words[0][0] + words[1][0] : name.slice(0, 2)).toUpperCase()
  }
  // Launched one at a time; RustDesk drops requests that arrive together.
  function connectAll() { queue = computers.filter(c => sessions[c.id] === undefined).map(c => c.id) }
  Timer {
    interval: 1500; repeat: true; triggeredOnStart: true
    running: shell.queue.length > 0
    onTriggered: { var id = shell.queue[0]; shell.queue = shell.queue.slice(1); shell.connectTo("--connect", id) }
  }
  Timer { id: confirmTimeout; interval: 3000; onTriggered: shell.confirmDisconnect = false }

  FileView {
    id: store
    path: Quickshell.env("HOME") + "/.config/omarchy/rustgrid.json"
    printErrors: false
    onLoaded: shell.load(text())
  }
  // Omarchy pushes a new theme to its own shell only. This panel runs apart,
  // so it watches the theme's name, written once the new files are in place.
  readonly property string themeDir: Quickshell.env("HOME") + "/.local/state/omarchy/current/"
  Commons.WatchedFile { id: themeColors; path: shell.themeDir + "theme/colors.toml" }
  Commons.WatchedFile { id: themeShell; path: shell.themeDir + "theme/shell.toml" }
  Commons.WatchedFile { path: shell.themeDir + "theme.name"; onTextChanged: themeApply.restart() }
  Timer {
    id: themeApply
    interval: 200
    onTriggered: {
      themeColors.reread(); themeShell.reread()
      Commons.Color.loadColors(themeColors.text)
      Commons.Color.loadShell(themeShell.text)
      Style.scheduleRefresh()
    }
  }

  property bool outside: false
  Process {
    id: checkOutside
    command: ["sh", "-c", "for p in $(pgrep -u \"$(id -u)\" -x rustdesk); do e=$(tr '\\0' '\\n' < /proc/$p/environ 2>/dev/null) || continue; printf '%s\\n' \"$e\" | grep -qx WAYLAND_DISPLAY=rustgrid || { echo outside; exit; }; done"]
    stdout: StdioCollector { onStreamFinished: shell.outside = text.indexOf("outside") === 0 }
  }
  Timer { interval: 5000; repeat: true; triggeredOnStart: true; running: shell.open; onTriggered: { checkOutside.running = true; Style.scheduleRefresh() } }

  IpcHandler {
    target: "grid"
    function toggle(): void { shell.open = !shell.open }
    // From a bar button: show on that bar's screen, hide if already there.
    function toggleOn(name: string): void {
      if (shell.open && (name === "" || (win.screen && win.screen.name === name))) { shell.open = false; return }
      if (name !== "") shell.screenName = name
      shell.open = true
    }
    function expand(): void { shell.expanded = !shell.expanded }
    function connect(id: string): void { shell.connectTo("--connect", id) }
    function count(): int { return surfaces.count }
  }

  component Btn: Button {
    bordered: true
    foreground: shell.fg
    fontSize: Style.font.bodySmall
  }
  component Icon: Btn {
    id: icon
    property string tip: ""
    width: 44; height: 34
    fontSize: Style.font.subtitle
    QQC.ToolTip {
      visible: hover.hovered && icon.tip !== ""
      delay: 700
      x: icon.width + 6; y: (icon.height - height) / 2
      contentItem: Text { textFormat: Text.PlainText; text: icon.tip; color: shell.fg; font.family: Style.font.family; font.pixelSize: Style.font.bodySmall }
      background: Rectangle { color: Commons.Color.popups.background; border.color: Commons.Color.popups.border; radius: Style.cornerRadius }
    }
    HoverHandler { id: hover }
  }
  component Field: TextField { foreground: shell.fg }
  component Label: Text {
    textFormat: Text.PlainText
    color: shell.fg
    font.family: Style.font.family
    font.pixelSize: Style.font.bodySmall
    elide: Text.ElideRight
  }
  component Mini: Btn { width: 28; height: 22; bordered: false; fontSize: Style.font.body }

  PanelWindow {
    id: win
    // Follows the bar button that opened it; the Monitor button moves it on.
    readonly property var bySize: Array.from(Quickshell.screens).sort((a, b) => b.width * b.height - a.width * a.height)
    screen: Quickshell.screens.find(s => s.name === shell.screenName) || bySize[0]
    // Sits under the bar like the other panels.
    anchors { top: true; right: true }
    margins { top: Style.gapsOut; right: Style.gapsOut }
    implicitWidth: screen.width - 2 * Style.gapsOut
    readonly property int fullHeight: screen.height - Style.bar.sizeHorizontal - 2 * Style.gapsOut
    implicitHeight: shell.expanded ? fullHeight : Math.min(fullHeight, Style.space(420))
    exclusionMode: ExclusionMode.Normal
    color: "transparent"
    // Never unmapped: that destroys the window the sessions draw into, and they freeze.
    mask: shell.open ? null : noInput
    Region { id: noInput }
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "omarchy-rustgrid"
    WlrLayershell.keyboardFocus: shell.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    BorderSurface {
      id: card
      anchors.fill: parent
      // Hidden in place: moving the window makes the compositor slide it.
      opacity: shell.open ? 1 : 0
      color: Commons.Color.popups.background
      borderSpec: Border.localOrSurfaceSpec("popups", "border", Commons.Color.popups.border, Commons.Color.popups.border, Math.max(1, Style.space(2)))
      radius: Style.cornerRadius

    WaylandCompositor {
      id: nest
      socketName: "rustgrid"
      XdgShell {
        onToplevelCreated: (toplevel, xdgSurface) => surfaces.append({ surface: xdgSurface, toplevel: toplevel })
      }
      // The output needs the real window, which exists only once the panel is mapped.
      property var output: null
      function attach() {
        var w = card.Window.window
        if (!w || (output && output.window === w)) return
        var first = !output
        if (output) output.destroy()
        output = outputComponent.createObject(nest, { window: w })
        if (first) Qt.callLater(function() { shell.run([]) })
      }
      property Component outputComponent: Component { WaylandOutput { sizeFollowsWindow: true } }
    }
    Timer { interval: 100; repeat: true; running: !nest.output || nest.output.window !== card.Window.window; onTriggered: nest.attach() }
    ListModel { id: surfaces; onCountChanged: shell.zoomed = -1 }

    Rectangle {
      id: rail
      width: 52
      anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: Style.space(6) }
      radius: Style.cornerRadius
      color: Qt.alpha(shell.fg, 0.04)

      Column {
        id: railTop
        anchors { top: parent.top; horizontalCenter: parent.horizontalCenter; topMargin: 4 }
        spacing: 4
        Icon { text: "\u{F0415}"; tip: "Add a computer"; selected: shell.form === "add"; onClicked: { shell.picked = -1; shell.form = shell.form === "add" ? "" : "add" } }
        Icon { text: "\u{F0337}"; tip: "Connect all"; onClicked: shell.connectAll() }
      }
      PanelSeparator { id: topLine; anchors { top: railTop.bottom; topMargin: 6 } width: parent.width; foreground: shell.fg }

      Flickable {
        anchors { top: topLine.bottom; bottom: bottomLine.top; left: parent.left; right: parent.right; topMargin: 6; bottomMargin: 6 }
        contentHeight: people.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        Column {
          id: people
          anchors.horizontalCenter: parent.horizontalCenter
          spacing: 4
          Repeater {
            model: shell.computers
            Icon {
              required property var modelData
              required property int index
              readonly property bool online: shell.sessions[modelData.id] !== undefined
              text: shell.initials(modelData.name)
              fontSize: Style.font.bodySmall
              selected: shell.picked === index
              tip: (modelData.name === modelData.id ? modelData.id : modelData.name + " · " + modelData.id)
                + (online ? "\nClick to zoom" : "\nClick to connect") + " · right-click for more"
              onClicked: {
                if (online) shell.zoomed = shell.zoomed === shell.sessions[modelData.id] ? -1 : shell.sessions[modelData.id]
                else shell.connectTo("--connect", modelData.id)
              }
              onRightClicked: { var same = shell.picked === index; shell.picked = same ? -1 : index; shell.form = same ? "" : "menu" }
              Rectangle { visible: parent.online; width: 8; height: 8; radius: 4; color: shell.accent; anchors { right: parent.right; top: parent.top; margins: 3 } }
            }
          }
        }
      }

      PanelSeparator { id: bottomLine; anchors { bottom: railBottom.top; bottomMargin: 6 } width: parent.width; foreground: shell.fg }
      Grid {
        id: railBottom
        columns: win.height < Style.space(600) ? 2 : 1
        spacing: 2
        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter; bottomMargin: 4 }
        component Small: Icon { width: railBottom.columns === 2 ? 23 : 44; height: 30; bordered: false; fontSize: Style.font.body }
        Small { text: "\u{F02DC}"; tip: "RustDesk home and settings"; selected: shell.showHome; onClicked: shell.showHome = !shell.showHome }
        Small { visible: Quickshell.screens.length > 1; text: "\u{F037A}"; tip: "Move to other monitor"; onClicked: shell.screenName = Quickshell.screens[(Array.from(Quickshell.screens).indexOf(win.screen) + 1) % Quickshell.screens.length].name }
        Small { text: shell.expanded ? "\u{F0294}" : "\u{F0293}"; tip: shell.expanded ? "Shrink panel" : "Expand panel"; onClicked: shell.expanded = !shell.expanded }
        Small { text: "\u{F0209}"; tip: "Hide panel (stays connected)"; onClicked: shell.open = false }
        Small {
          visible: shell.sessionCount > 0
          text: "\u{F0425}"
          selected: shell.confirmDisconnect
          foreground: shell.confirmDisconnect ? Commons.Color.urgent : shell.fg
          tip: shell.confirmDisconnect ? "Click again to disconnect all" : "Disconnect all (" + shell.sessionCount + ")"
          onClicked: {
            if (!shell.confirmDisconnect) { shell.confirmDisconnect = true; confirmTimeout.restart(); return }
            shell.confirmDisconnect = false; shell.queue = []
            for (var i = surfaces.count - 1; i >= 0; i--) {
              var t = tiles.itemAt(i)
              if (t && !t.home) t.model.toplevel.sendClose()
            }
          }
        }
      }
    }

    // Opens beside the rail: a computer's actions, or a short form.
    Rectangle {
      id: drawer
      readonly property var computer: shell.computers[shell.picked]
      readonly property bool shown: shell.form === "add" || (shell.form !== "" && !!computer)
      visible: shown
      width: shown ? 220 : 0
      anchors { left: rail.right; top: rail.top; bottom: rail.bottom; leftMargin: shown ? 6 : 0 }
      radius: Style.cornerRadius
      color: Qt.alpha(shell.fg, 0.04)

      Column {
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
        spacing: 6
        Label {
          width: parent.width; font.bold: true; font.pixelSize: Style.font.subtitle
          text: shell.form === "add" ? "Add a computer" : drawer.computer ? drawer.computer.name : ""
        }
        Label { visible: shell.form !== "add" && !!drawer.computer; width: parent.width; opacity: 0.6; text: drawer.computer ? drawer.computer.id : "" }
        Row {
          visible: shell.form === "menu"
          spacing: 4
          function go(flag) { shell.connectTo(flag, drawer.computer.id); shell.form = ""; shell.picked = -1 }
          Icon { width: 36; text: "\u{F0379}"; tip: "Screen"; onClicked: parent.go("--connect") }
          Icon { width: 36; text: "\u{F024B}"; tip: "Files"; onClicked: parent.go("--file-transfer") }
          Icon { width: 36; text: "\u{F018D}"; tip: "Terminal"; onClicked: parent.go("--terminal") }
          Icon { width: 36; text: "\u{F03EB}"; tip: "Rename"; onClicked: { nameField.text = drawer.computer.name; shell.form = "rename"; nameField.forceActiveFocus() } }
          Icon { width: 36; text: "\u{F01B4}"; tip: "Remove"; onClicked: shell.remove(shell.picked) }
        }
        Field { id: nameField; visible: shell.form === "add" || shell.form === "rename"; width: parent.width; placeholderText: "Name"; onAccepted: saveButton.clicked() }
        Field { id: idField; visible: shell.form === "add"; width: parent.width; placeholderText: "RustDesk ID"; onAccepted: saveButton.clicked() }
        Btn {
          id: saveButton
          visible: nameField.visible; width: parent.width; text: "Save"
          onClicked: {
            if (shell.form === "rename") shell.rename(shell.picked, nameField.text)
            else if (!shell.add(nameField.text, idField.text)) return
            nameField.clear(); idField.clear(); shell.form = ""; shell.picked = -1
          }
        }
      }
    }

    Label {
      id: warning
      visible: text !== ""
      height: visible ? implicitHeight + 8 : 0
      anchors { left: drawer.right; right: parent.right; top: parent.top; margins: Style.space(6) }
      verticalAlignment: Text.AlignVCenter
      color: Commons.Color.urgent
      text: shell.storeBroken ? "rustgrid.json has errors, so changes won't be saved. Fix the file and reopen the panel."
        : shell.outside ? "RustDesk is also running outside this panel. Quit it, or new sessions may open there." : ""
    }

    Item {
      id: area
      anchors { left: drawer.right; right: parent.right; top: warning.bottom; bottom: parent.bottom; margins: Style.space(6) }
      readonly property int gap: 6
      readonly property int header: 28
      readonly property int minWidth: 360

      // The home window (titled just "RustDesk") takes a tile only when asked for.
      property var shown: []
      function relayout() {
        var list = [], found = {}, count = 0
        for (var i = 0; i < tiles.count; i++) {
          var t = tiles.itemAt(i)
          if (!t) continue
          if (!t.home) { count++; if (found[t.peer] === undefined || t.desktop) found[t.peer] = i }
          if (!t.home || shell.showHome) list.push(i)
        }
        if (shell.zoomed >= 0) list = [shell.zoomed]
        shown = list; shell.sessions = found; shell.sessionCount = count
      }
      // Fit everything if tiles stay readable; past that, keep their size and scroll.
      readonly property var plan: {
        var n = Math.max(1, shown.length), best = 1, size = 0
        for (var c = 1; c <= n; c++) {
          var w = Math.min(width / c - gap, (height / Math.ceil(n / c) - gap - header) * 16 / 9)
          if (w > size) { size = w; best = c }
        }
        if (n === 1 || size >= minWidth) return { cols: best, tall: height / Math.ceil(n / best) }
        var cols = Math.max(1, Math.floor(width / (minWidth + gap)))
        return { cols: cols, tall: Math.min(height, (width / cols - gap) * 9 / 16 + header + gap) }
      }
      readonly property int cols: plan.cols
      Connections {
        target: shell
        function onShowHomeChanged() { area.relayout() }
        function onZoomedChanged() { area.relayout(); flick.contentY = 0 }
      }

      Column {
        anchors.centerIn: parent
        spacing: 8
        visible: area.shown.length === 0
        Label { anchors.horizontalCenter: parent.horizontalCenter; text: "\u{F0379}"; font.pixelSize: 48; color: shell.accent }
        Label { anchors.horizontalCenter: parent.horizontalCenter; font.pixelSize: Style.font.title; font.bold: true; text: shell.computers.length ? "No open sessions" : "No computers yet" }
        Label { anchors.horizontalCenter: parent.horizontalCenter; opacity: 0.6; text: shell.computers.length ? "Pick a computer on the left, or connect them all" : "Add one with the + button" }
        Btn { anchors.horizontalCenter: parent.horizontalCenter; visible: shell.computers.length > 0; text: "Connect all"; onClicked: shell.connectAll() }
      }

      Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: Math.ceil(area.shown.length / area.cols) * area.plan.tall
        // Dragging and the wheel belong to the remote screens; scroll with the bar.
        interactive: false
        clip: true
        QQC.ScrollBar.vertical: QQC.ScrollBar {
          id: scroller
          width: 8
          visible: flick.contentHeight > flick.height + 1
          policy: QQC.ScrollBar.AlwaysOn
          contentItem: Rectangle { radius: 4; color: shell.accent; opacity: scroller.pressed ? 1 : 0.7 }
          background: Rectangle { radius: 4; color: Qt.alpha(shell.fg, 0.1) }
        }

        Repeater {
          id: tiles
          model: surfaces
          onItemAdded: Qt.callLater(area.relayout)
          onItemRemoved: Qt.callLater(area.relayout)
          Rectangle {
            id: tile
            required property var model
            required property int index
            readonly property string title: (model.toplevel && model.toplevel.title) || ""
            readonly property bool home: title === "RustDesk" || title === ""
            readonly property string peer: title.split(/[@ ]/)[0]
            readonly property string kind: title.split(" - ").length > 2 ? title.split(" - ")[1] : ""
            readonly property int slot: area.shown.indexOf(index)
            onTitleChanged: Qt.callLater(area.relayout)
            // RustDesk hides its tab bar in full screen, so remote desktops are told they are.
            readonly property bool desktop: kind === "Remote Desktop"
            function size(w, h) {
              var s = Qt.size(Math.floor(w), Math.floor(h))
              if (desktop) model.toplevel.sendFullscreen(s)
              else model.toplevel.sendUnmaximized(s)
            }
            onDesktopChanged: size(stage.width, stage.height)
            visible: slot >= 0
            width: (flick.width - 8) / area.cols - area.gap; height: area.plan.tall - area.gap
            x: Math.max(0, slot % area.cols) * (flick.width - 8) / area.cols
            y: Math.max(0, Math.floor(slot / area.cols)) * area.plan.tall
            color: Commons.Color.popups.background
            border.width: view.activeFocus ? 2 : 1
            border.color: view.activeFocus ? shell.accent : Qt.alpha(shell.fg, 0.15)
            radius: Style.cornerRadius

            Item {
              id: bar
              height: area.header
              anchors { left: parent.left; right: parent.right; leftMargin: 10; rightMargin: 4 }
              Rectangle { id: dot; width: 7; height: 7; radius: 4; anchors.verticalCenter: parent.verticalCenter; color: tile.home ? Qt.alpha(shell.fg, 0.4) : shell.accent }
              Label {
                id: name
                anchors { left: dot.right; leftMargin: 8; verticalCenter: parent.verticalCenter }
                width: Math.min(implicitWidth, buttons.x - x - 8)
                font.bold: true
                text: tile.home ? "RustDesk home" : shell.label(tile.title).split(" - ")[0]
              }
              Label {
                anchors { left: name.right; leftMargin: 8; right: buttons.left; verticalCenter: parent.verticalCenter }
                opacity: 0.5
                text: tile.kind === "Remote Desktop" ? "Screen" : tile.kind
              }
              Row {
                id: buttons
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                Mini { text: shell.zoomed === tile.index ? "\u{F0294}" : "\u{F0293}"; onClicked: shell.zoomed = shell.zoomed === tile.index ? -1 : tile.index }
                Mini { text: "\u{F0156}"; onClicked: tile.model.toplevel.sendClose() }
              }
            }
          Item {
            id: stage
            anchors { fill: parent; topMargin: bar.height; leftMargin: 1; rightMargin: 1; bottomMargin: 1 }
            clip: true
            function fit() {
              if (tile.visible && width > 0 && height > 0)
                tile.size(width, height)
            }
            onWidthChanged: { tries = 0; Qt.callLater(fit) }
            onHeightChanged: { tries = 0; Qt.callLater(fit) }
            Component.onCompleted: Qt.callLater(fit)
            // RustDesk restores its last window size after mapping, so ask again until it matches.
            property int tries: 0
            Connections { target: nest; function onOutputChanged() { if (nest.output) { tile.size(stage.width, stage.height - 1); redraw.restart() } } }
            Timer { id: redraw; interval: 500; onTriggered: stage.fit() }
            Timer {
              interval: 700; repeat: true
              running: tile.visible && stage.tries < 8 && (Math.abs(view.width - stage.width) > 4 || Math.abs(view.height - stage.height) > 4)
              onTriggered: {
                stage.tries++
                tile.size(stage.width, stage.height - stage.tries % 2)
              }
            }
            Connections { target: area; function onColsChanged() { stage.tries = 0 } function onShownChanged() { stage.tries = 0 } }
            // A plain surface item: ShellSurfaceItem acts on maximise and full screen
            // requests itself, which resized tiles and crashed Qt. The tile sets the size.
            WaylandQuickItem {
              id: view
              anchors.centerIn: parent
              surface: tile.model.surface ? tile.model.surface.surface : null
              output: nest.output
              scale: width > 0 && height > 0 ? Math.min(stage.width / width, stage.height / height) : 1
              onSurfaceDestroyed: surfaces.remove(tile.index)
            }
          }
        }
      }
      }
    }
    }
  }
}
