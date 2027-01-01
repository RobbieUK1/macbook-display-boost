import QtQuick
import Quickshell
import Quickshell.Io
import qs.Ui
import qs.Commons
import qs.Commons as Commons

// Bar icon with a panel holding the two sliders.
//   left click   open the panel
//   right click  switch the saturation boost on or off
//   scroll       change the saturation
// saturation.sh does the work, so the widgets on several bars stay in step
// through its state file.
Panel {
  id: root
  moduleName: "io.github.robbieuk1.macbook-saturation-control"
  ipcTarget: "io.github.robbieuk1.macbook-saturation-control"

  readonly property string helper: decodeURIComponent(
    String(Qt.resolvedUrl("saturation.sh")).replace(/^file:\/\//, ""))

  readonly property int minimum: 25
  readonly property int maximum: 100

  property bool boostOn: false
  property int boost: 60
  property int brightness: -1
  property string reason: ""
  property bool failed: false

  // Newest values not sent yet; -1 is none. A drag sends many, and only the
  // latest matters once the running command finishes.
  property int pendingBoost: -1
  property int pendingBrightness: -1
  readonly property bool busy: change.running || dim.running || pendingBoost >= 0 || pendingBrightness >= 0

  property real wheelAccumulator: 0
  property string row: "saturation"
  property bool cursorActive: false
  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Component.onCompleted: refresh()
  onOpenedChanged: if (opened) { row = "saturation"; cursorActive = false; failed = false; refresh() }

  function refresh() { if (!statusProc.running) statusProc.running = true }

  function applyStatus(raw) {
    var s
    try { s = JSON.parse(raw) } catch (error) { return }
    root.reason = String(s.reason || "")
    // A reading taken during a change is already out of date.
    if (root.busy || saturationSlider.dragging || brightnessSlider.dragging) return
    root.boostOn = s.enabled === true
    root.boost = Math.max(root.minimum, Math.min(100, Number(s.boost) || 60))
    root.brightness = Number(s.brightness)
  }

  function setBoost(value) {
    root.boost = Math.max(root.minimum, Math.min(root.maximum, Math.round(value)))
    root.boostOn = true
    root.pendingBoost = root.boost
    sendBoost()
  }

  function sendBoost() {
    if (change.running || root.pendingBoost < 0) return
    change.command = [root.helper, "set", String(root.pendingBoost)]
    root.pendingBoost = -1
    change.running = true
  }

  function setBrightness(value) {
    if (root.brightness < 0) return
    root.brightness = Math.max(1, Math.min(100, Math.round(value)))
    root.pendingBrightness = root.brightness
    sendBrightness()
  }

  function sendBrightness() {
    if (dim.running || root.pendingBrightness < 0) return
    dim.command = [root.helper, "brightness", String(root.pendingBrightness)]
    root.pendingBrightness = -1
    dim.running = true
  }

  function toggleBoost() {
    if (change.running) return
    root.boostOn = !root.boostOn
    change.command = [root.helper, root.boostOn ? "on" : "off"]
    change.running = true
  }

  function adjust(direction) {
    if (root.row === "brightness") setBrightness(root.brightness + direction * 5)
    else if (root.row === "saturation") setBoost(root.boost + direction * 2)
  }

  readonly property var rows: root.brightness >= 0 ? ["switch", "saturation", "brightness"] : ["switch", "saturation"]

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Process {
    id: statusProc
    command: [root.helper, "status"]
    stdout: StdioCollector { onStreamFinished: root.applyStatus(text) }
  }

  Process {
    id: change
    onExited: function(code) {
      root.failed = code !== 0
      if (root.pendingBoost >= 0) root.sendBoost()
      else root.refresh()
    }
  }

  Process {
    id: dim
    onExited: function(code) {
      root.failed = code !== 0
      root.sendBrightness()
    }
  }

  // Changes made from the bar on another screen.
  FileView {
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state")
      + "/macbook-saturation-control/state.json"
    watchChanges: true
    printErrors: false
    onFileChanged: { reload(); if (!root.busy) root.refresh() }
  }

  // The brightness keys move the slider too, while it can be seen.
  Timer {
    interval: 1000
    repeat: true
    running: root.opened
    onTriggered: if (!root.busy) root.refresh()
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰌁"
    dimmed: !root.boostOn
    tooltipText: root.boostOn
      ? strings.t("tooltip.on").arg(Commons.I18n.formatNumber(root.boost))
      : strings.t("tooltip.off")
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) root.toggleBoost()
      else root.toggle()
    }
    onWheelMoved: function(delta) {
      var wheel = Util.wheelSteps(root.wheelAccumulator, delta)
      root.wheelAccumulator = wheel.remainder
      if (wheel.steps !== 0) root.setBoost(root.boost + wheel.steps * 2)
    }
  }

  component SliderRow: Column {
    id: sliderRow
    property string name: ""
    property string label: ""
    property string valueText: ""
    property alias slider: slider
    signal moved(real value)

    width: parent ? parent.width : 0
    spacing: Style.space(6)

    Item {
      width: parent.width
      implicitHeight: Math.max(header.implicitHeight, number.implicitHeight)
      PanelSectionHeader {
        id: header
        text: sliderRow.label.toUpperCase()
        foreground: root.foreground
        fontFamily: Style.font.family
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
      }
      Text {
        id: number
        textFormat: Text.PlainText
        text: sliderRow.valueText
        color: Qt.darker(root.foreground, 1.4)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        font.bold: true
        anchors.right: parent.right
        anchors.rightMargin: Style.space(6)
        anchors.verticalCenter: parent.verticalCenter
      }
    }

    CursorSurface {
      width: parent.width
      height: slider.implicitHeight + Style.spacing.controlGap
      hasCursor: root.cursorActive && root.row === sliderRow.name
      foreground: root.foreground
      outline: true

      PanelSlider {
        id: slider
        bar: root.bar
        anchors.fill: parent
        anchors.leftMargin: Style.space(6)
        anchors.rightMargin: Style.space(6)
        step: 1
        integer: true
        onMoved: function(value) { sliderRow.moved(value) }
      }

      HoverHandler {
        onHoveredChanged: if (hovered) { root.cursorActive = true; root.row = sliderRow.name }
      }
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keys
    contentWidth: panel.fittedContentWidth(Style.space(440))
    contentHeight: panel.fittedContentHeight(column.implicitHeight)

    PanelKeyCatcher {
      id: keys
      anchors.fill: parent
      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) { root.cursorActive = true; if (dy !== 0) return }
        if (dy !== 0) {
          var next = root.rows.indexOf(root.row) + dy
          root.row = root.rows[Math.max(0, Math.min(root.rows.length - 1, next))]
        } else root.adjust(dx)
      }
      onActivateRequested: if (root.cursorActive && root.row === "switch") root.toggleBoost()
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: column
        width: parent.width
        spacing: Style.space(14)

        PanelHero {
          title: strings.t("title")
          meta: root.reason !== "" ? strings.t("unavailable." + root.reason)
            : strings.t(root.boostOn ? "on" : "off")
          foreground: root.foreground
          iconComponent: Component {
            Text {
              textFormat: Text.PlainText
              text: button.text
              color: root.foreground
              font.family: Style.font.family
              font.pixelSize: Style.font.display
            }
          }
          trailingControl: Component {
            ToggleSwitch {
              checked: root.boostOn
              foreground: root.foreground
              hasCursor: root.cursorActive && root.row === "switch"
              onHovered: function(isHovered) {
                if (isHovered) { root.cursorActive = true; root.row = "switch" }
              }
              onToggled: root.toggleBoost()
            }
          }
        }

        PanelSeparator { foreground: root.foreground }

        SliderRow {
          id: saturationRow
          name: "saturation"
          label: strings.t("saturation")
          valueText: strings.t("saturation.value").arg(Commons.I18n.formatNumber(root.boost))
          opacity: root.boostOn ? 1 : 0.5
          slider.minimum: root.minimum
          slider.maximum: root.maximum
          slider.value: root.boost
          onMoved: function(value) { root.setBoost(value) }
        }

        SliderRow {
          id: brightnessRow
          name: "brightness"
          visible: root.brightness >= 0
          label: strings.t("brightness")
          valueText: strings.t("brightness.value").arg(Commons.I18n.formatNumber(root.brightness))
          slider.minimum: 1
          slider.maximum: 100
          slider.value: root.brightness
          onMoved: function(value) { root.setBrightness(value) }
        }

        Text {
          visible: root.failed
          width: parent.width
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
          text: strings.t("error")
          color: Commons.Color.urgent
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }
    }
  }

  readonly property Item saturationSlider: saturationRow.slider
  readonly property Item brightnessSlider: brightnessRow.slider
}
