import QtQuick
import Quickshell
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "yuri-c-m.rustgrid"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight
  readonly property string script: String(Qt.resolvedUrl("toggle.sh")).replace(/^file:\/\//, "")

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "\u{F0379}"
    tooltipText: "RustDesk Grid"
    onPressed: Quickshell.execDetached(["sh", root.script, root.QsWindow.window?.screen?.name ?? ""])
  }
}
