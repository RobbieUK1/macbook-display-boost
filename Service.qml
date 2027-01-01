import QtQuick
import Quickshell.Hyprland
import Quickshell.Io

// Applies the saved look when the shell starts, and again whenever Hyprland
// drops it: a config reload (theme switches cause them) clears a shader set at
// runtime, and screens coming and going can change the built-in screen's id.
Item {
  id: root

  readonly property string helper: decodeURIComponent(
    String(Qt.resolvedUrl("display-boost.sh")).replace(/^file:\/\//, ""))
  property bool again: false

  function reapply() {
    if (apply.running) { root.again = true; return }
    apply.running = true
  }

  Component.onCompleted: reapply()

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (["configreloaded", "monitoradded", "monitorremoved"].indexOf(event.name) >= 0) settle.restart()
    }
  }

  // Plugging in a screen sends several events; act once they stop.
  Timer { id: settle; interval: 150; onTriggered: root.reapply() }

  Process {
    id: apply
    command: [root.helper, "reapply"]
    stderr: StdioCollector { onStreamFinished: if (text) console.warn(text.trim()) }
    onExited: if (root.again) { root.again = false; root.reapply() }
  }
}
