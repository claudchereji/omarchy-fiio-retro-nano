import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Ui
import qs.Commons

// Bar row for the FiiO SnowSky RETRO NANO: the device icon plus the active EQ
// slot name ("USER1" or the name set in settings), dimmed while the device is
// not on USB. Click opens a panel with slot selection, preamp, and a ten-band
// parametric EQ editor; the gear switches to the plugin settings, which are
// stored on this widget's shell.json entry and pushed to the shared service.
// Derived from the FiiO K17 plugin by homelabsealinsideout (MIT).
Panel {
  id: root
  moduleName: "io.github.claudchereji.retro-nano"
  ipcTarget: "io.github.claudchereji.retro-nano"
  // This panel owns the single IpcHandler for the target, so IPC acts on the
  // live panel instance and view switching cannot be lost to a stale service.
  manageIpc: false

  readonly property var rn: bar && bar.shell ? bar.shell.serviceFor("io.github.claudchereji.retro-nano") : null
  readonly property bool online: !!rn && rn.online
  readonly property color dim: Qt.darker(root.bar.foreground, 1.4)

  readonly property var defaults: rn ? rn.defaults : ({})
  function value(key) {
    var d = root.defaults ? root.defaults[key] : undefined
    return root.setting(key, d !== undefined && d !== null ? d : "")
  }

  function save(key, v) {
    if (rn) rn.save(key, v)
  }

  function pushSettings() {
    if (!rn || !rn.defaultsReady) return
    var s = {}
    for (var k in root.defaults) s[k] = root.value(k)
    rn.configure(s)
  }
  readonly property bool settingsReady: !!rn && rn.defaultsReady
  onSettingsReadyChanged: pushSettings()
  onRnChanged: pushSettings()
  onSettingsChanged: pushSettings()
  Component.onCompleted: pushSettings()

  // "controls", "settings", or "eq" (the band editor).
  property string view: "controls"
  property int eqBand: 0
  onOpenedChanged: {
    if (rn) { rn.panelOpen = opened; if (opened) rn.refresh() }
  }

  // IPC: this panel answers its target itself, so view switching acts on the
  // live instance and cannot be lost to a stale service after a plugin reload.
  // The IpcRegistry lets only the leading copy answer when the bar builds
  // this widget once per monitor.
  IpcHandler {
    id: ipcHandler
    target: "io.github.claudchereji.retro-nano"
    enabled: IpcRegistry.leads(ipcHandler, IpcRegistry.revision)
    onTargetChanged: IpcRegistry.touch()
    Component.onCompleted: IpcRegistry.register(ipcHandler)
    Component.onDestruction: IpcRegistry.unregister(ipcHandler)

    function open(): void { root.open() }
    function close(): void { root.close() }
    function toggle(): void { root.toggle() }
    function settings(): void { root.open(); root.view = "settings" }
    function editEq(): void { root.open(); root.openEditor() }
    function refresh(): void { if (root.rn) root.rn.refresh() }
    function set(key: string, value: string): void {
      if (!root.rn || !(key in root.rn.settings)) return
      var current = root.rn.settings[key]
      root.save(key, typeof current === "boolean" ? value === "true"
        : typeof current === "number" ? parseInt(value) : value)
    }
  }

  function openEditor() {
    if (!rn) return
    rn.loadBands()
    rn.lastMessage = ""
    root.eqBand = 0
    view = "eq"
  }

  function hzText(hz) {
    return hz >= 1000 ? (Math.round(hz / 100) / 10) + " kHz" : Math.round(hz) + " Hz"
  }

  // Shown bands for the graph, left to right by frequency.
  readonly property var graphBands: {
    if (!rn) return []
    var out = []
    for (var i = 0; i < rn.eqBands.length; i++) {
      var b = rn.eqBands[i]
      if (b) out.push({ band: b.index, gain: b.gain, hz: b.hz, q: b.q, type: b.type })
    }
    return out
  }

  readonly property var band: rn && rn.eqBands.length > root.eqBand ? rn.eqBands[root.eqBand] : null

  // Bar text: the icon plus the active slot name, or just "Retro Nano".
  readonly property string barText: {
    if (!rn) return "Retro Nano"
    if (online && value("barPreset") && rn.presetShort) return rn.presetShort
    return "Retro Nano"
  }

  // Connection state for the panel header.
  readonly property string statusText: {
    if (!rn) return ""
    if (!online) return "○ Not on USB · " + (rn.error || "check the cable and USB mode")
    return "● USB · " + rn.hidraw + " · " + rn.slotLabel(rn.preset)
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight
  visible: barText !== ""

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.barText
    // The label is drawn below together with the icon; the button keeps the
    // shared hover, click, tooltip, and dimming behaviour.
    labelVisible: false
    fixedWidth: barRow.implicitWidth + scaledHorizontalMargin * 2
    dimmed: !root.online
    tooltipText: root.online
      ? "FiiO Retro Nano · " + root.rn.slotLabel(root.rn.preset)
        + "\nClick for controls and the EQ editor"
      : "FiiO Retro Nano: " + (root.rn && root.rn.error ? root.rn.error : "not on USB")
    onPressed: function (b) { root.toggle() }

    Row {
      id: barRow
      anchors.centerIn: parent
      spacing: Style.space(6)

      Text {
        anchors.verticalCenter: parent.verticalCenter
        // md-equalizer
        text: "\u{F0EA2}"
        color: button.foreground
        font.family: button.fontFamily
        font.pixelSize: button.fontSize
        renderType: Text.NativeRendering
      }

      Text {
        anchors.verticalCenter: parent.verticalCenter
        text: root.barText
        color: button.foreground
        font.family: button.fontFamily
        font.pixelSize: button.fontSize
        renderType: Text.NativeRendering
      }
    }
  }

  component SectionText: Text {
    color: root.bar.foreground
    font.family: root.bar.fontFamily
    font.pixelSize: Style.font.body
    elide: Text.ElideRight
  }

  component Section: Column {
    id: section
    property alias title: header.text
    property string tip: ""
    width: parent.width
    spacing: Style.space(6)

    Row {
      spacing: Style.space(6)

      PanelSectionHeader {
        id: header
        anchors.verticalCenter: parent.verticalCenter
        foreground: root.bar.foreground
        fontFamily: root.bar.fontFamily
      }

      Text {
        visible: section.tip !== ""
        anchors.verticalCenter: parent.verticalCenter
        text: "󰋽"
        color: root.dim
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.caption

        HoverHandler { id: tipHover }
        Hint { show: tipHover.hovered; text: section.tip }
      }
    }
  }

  // Label, slider, and value; sends the value while dragging and on release.
  component BandSlider: Item {
    id: bs
    property string label: ""
    property real minimum: 0
    property real maximum: 1
    property real step: 1
    property real value: 0
    property var display: function (v) { return String(v) }
    signal picked(real v)
    width: parent.width
    implicitHeight: Math.max(bsLabel.implicitHeight, bsSlider.implicitHeight)

    SectionText {
      id: bsLabel
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(40)
      text: bs.label
    }

    PanelSlider {
      id: bsSlider
      bar: root.bar
      anchors.left: bsLabel.right
      anchors.leftMargin: Style.space(6)
      anchors.right: bsValue.left
      anchors.rightMargin: Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      minimum: bs.minimum
      maximum: bs.maximum
      step: bs.step
      value: bs.value
      onMoved: function (v) { bs.picked(v) }
      onReleased: function (v) { bs.picked(v) }
    }

    SectionText {
      id: bsValue
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(64)
      horizontalAlignment: Text.AlignRight
      text: bs.display(bsSlider.dragging ? bsSlider.liveValue : bsSlider.value)
      font.bold: true
    }
  }

  // Hover explanation for a settings row; the label gets an info icon so
  // people know there is one.
  component Hint: PanelToolTip {
    property bool show: false
    visible: show && text !== ""
    fontFamily: root.bar.fontFamily
  }

  component SettingRow: Item {
    id: row
    property string label: ""
    property string tip: ""
    property bool checked: false
    signal toggled()
    width: parent.width
    implicitHeight: Math.max(rowLabel.implicitHeight, rowSwitch.implicitHeight)

    HoverHandler { id: rowHover }
    Hint { show: rowHover.hovered; text: row.tip }

    SectionText {
      id: rowLabel
      anchors.left: parent.left
      anchors.right: rowSwitch.left
      anchors.rightMargin: Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      text: row.label + (row.tip ? "  <font color='" + root.dim + "'>󰋽</font>" : "")
      textFormat: Text.StyledText
    }

    ToggleSwitch {
      id: rowSwitch
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      checked: row.checked
      foreground: root.bar.foreground
      onToggled: row.toggled()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(root.view === "eq" ? 460 : 320))
    contentHeight: panel.fittedContentHeight(col.implicitHeight, Style.space(720))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.view !== "controls" ? root.view = "controls" : root.close()

      ScrollView {
        id: scrollArea
        anchors.fill: parent
        clip: true
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ScrollBar.vertical.policy: col.implicitHeight > height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff

      Column {
        id: col
        width: scrollArea.availableWidth
        spacing: Style.space(14)

        PanelHero {
          iconComponent: Component {
            Text {
              // md-equalizer
              text: "\u{F0EA2}"
              color: root.bar.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Math.round(Style.font.display * 0.75)
            }
          }
          title: root.view === "settings" ? "Retro Nano Settings"
            : root.view === "eq" ? root.rn ? root.rn.slotLabel(root.rn.preset) : "EQ"
            : "FiiO Retro Nano"
          meta: root.rn && root.rn.busyText ? "◌ " + root.rn.busyText
            : root.statusText
          foreground: root.bar.foreground
          fontFamily: root.bar.fontFamily
          trailingControl: Component {
            PanelActionButton {
              iconText: root.view !== "controls" ? "󰅖" : "󰒓"
              tooltipText: root.view !== "controls" ? "Back" : "Settings"
              foreground: root.bar.foreground
              fontFamily: root.bar.fontFamily
              onClicked: root.view = root.view !== "controls" ? "controls" : "settings"
            }
          }
        }

        PanelSeparator { foreground: root.bar.foreground }

        // ================= Controls =================
        Column {
          width: parent.width
          spacing: Style.space(14)
          visible: root.view === "controls"
          enabled: root.online
          opacity: enabled ? 1 : 0.5

          Section {
            title: "EQ SLOT"

            Dropdown {
              width: parent.width
              showLabel: false
              fontFamily: root.bar.fontFamily
              options: [
                { value: "160", label: root.rn ? root.rn.slotLabel(0xA0) : "USER1" },
                { value: "161", label: root.rn ? root.rn.slotLabel(0xA1) : "USER2" },
                { value: "162", label: root.rn ? root.rn.slotLabel(0xA2) : "USER3" }
              ]
              value: root.rn && root.rn.editable ? String(root.rn.preset) : ""
              onChanged: function (v) { root.rn.setPreset(parseInt(v)) }
            }

            SectionText {
              width: parent.width
              visible: root.rn && !root.rn.editable && root.rn.preset >= 0
              text: "The device is on a stock voicing. Select a USER slot to edit its EQ."
              color: root.dim
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
            }
          }

          Section {
            title: "PREAMP"
            tip: "The global EQ gain, whole dB, stored in the USER slot.\nUse it to make headroom for boosted bands: lower it by\nthe largest boost so peaks do not clip."

            BandSlider {
              minimum: -12
              maximum: 0
              step: 1
              value: root.rn ? root.rn.eqPreamp : 0
              display: function (v) { return Math.round(v) + " dB" }
              onPicked: function (v) { root.rn.setPreamp(Math.round(v)) }
            }
          }

          Section {
            title: "EQUALIZER"

            Row {
              width: parent.width
              spacing: Style.space(8)

              Button {
                width: (parent.width - parent.spacing) / 2
                bordered: true
                enabled: root.online && root.rn.editable
                opacity: enabled ? 1 : 0.5
                foreground: root.bar.foreground
                fontFamily: root.bar.fontFamily
                text: "Open EQ editor"
                tooltipText: "Ten parametric bands with a response graph"
                onClicked: root.openEditor()
              }

              Button {
                width: (parent.width - parent.spacing) / 2
                bordered: true
                enabled: root.online && root.rn.editable && !root.rn.busyText
                opacity: enabled ? 1 : 0.5
                foreground: root.bar.foreground
                fontFamily: root.bar.fontFamily
                text: "Import AutoEQ…"
                tooltipText: "Load an AutoEQ ParametricEQ.txt (autoeq.app) into\nthis USER slot. Notch and band-pass filters are skipped."
                onClicked: root.rn.pickAutoeq()
              }
            }

            SectionText {
              width: parent.width
              text: root.rn && root.rn.lastMessage ? root.rn.lastMessage : ""
              visible: text !== ""
              color: root.dim
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
              textFormat: Text.PlainText
            }
          }
        }

        // ================= EQ editor =================
        Column {
          width: parent.width
          spacing: Style.space(14)
          visible: root.view === "eq"
          enabled: root.online && !!root.rn && root.rn.editable
          opacity: enabled ? 1 : 0.5

          Section {
            title: "BANDS"
            tip: "Each bar is one of the ten bands, placed at its frequency.\nClick a bar to select it, drag it up or down to change\nits gain. The line shows what you hear: all bands combined."

            EqGraph {
              width: parent.width
              bands: root.graphBands
              selected: root.eqBand
              foreground: root.bar.foreground
              fontFamily: root.bar.fontFamily
              onPicked: function (i) { root.eqBand = i }
              onGainDragged: function (i, db) { root.eqBand = i; root.rn.setBand(i, { gain: db }) }
            }
          }

          // Band picker row: one button per band, frequency as its label.
          Row {
            width: parent.width
            spacing: Style.space(4)

            Repeater {
              model: root.graphBands

              Button {
                required property var modelData
                width: (parent.width - 9 * parent.spacing) / 10
                bordered: true
                selected: modelData.band === root.eqBand
                foreground: root.bar.foreground
                fontFamily: root.bar.fontFamily
                text: root.hzText(modelData.hz).replace(" kHz", "k").replace(" Hz", "")
                onClicked: root.eqBand = modelData.band
              }
            }
          }

          Section {
            title: root.band ? "BAND " + (root.eqBand + 1) + " · " + root.hzText(root.band.hz).toUpperCase() : "BAND"
            tip: "Peak raises or lowers the sound around its frequency.\nLow shelf / high shelf raise or lower everything below /\nabove it. Low pass / high pass and all pass cut the\nsound away from their side. Q sets how narrow a peak is."

            ButtonGroup {
              width: parent.width
              foreground: root.bar.foreground
              fontFamily: root.bar.fontFamily
              options: [
                { value: "peak", label: "Peak" },
                { value: "lowshelf", label: "Low shelf" },
                { value: "highshelf", label: "High shelf" },
                { value: "lowpass", label: "Low pass" },
                { value: "highpass", label: "High pass" },
                { value: "allpass", label: "All pass" }
              ]
              value: root.band ? root.band.type : "peak"
              onChanged: function (v) { root.rn.setBand(root.eqBand, { type: v }) }
            }

            BandSlider {
              label: "Freq"
              minimum: 20
              maximum: 20000
              step: 1
              value: root.band ? root.band.hz : 1000
              display: function (v) { return root.hzText(Math.round(v)) }
              // Log slider: the value sent is rounded from the log position.
              onPicked: function (v) { root.rn.setBand(root.eqBand, { hz: Math.round(v) }) }
            }

            BandSlider {
              label: "Gain"
              minimum: -12
              maximum: 12
              step: 0.2
              value: root.band ? root.band.gain : 0
              display: function (v) { return (v > 0 ? "+" : "") + v.toFixed(1) + " dB" }
              onPicked: function (v) { root.rn.setBand(root.eqBand, { gain: Math.round(v * 5) / 5 }) }
            }

            BandSlider {
              label: "Q"
              minimum: 0.25
              maximum: 8
              step: 0.05
              value: root.band ? root.band.q : 0.71
              display: function (v) { return v.toFixed(2) }
              onPicked: function (v) { root.rn.setBand(root.eqBand, { q: Math.round(v * 100) / 100 }) }
            }
          }

          PanelSeparator { foreground: root.bar.foreground }

          Row {
            width: parent.width
            spacing: Style.space(8)

            // Resetting writes flat bands to the device at once.
            Button {
              id: resetButton
              property bool armed: false
              width: (parent.width - parent.spacing) / 2
              bordered: true
              selected: armed
              foreground: root.bar.foreground
              fontFamily: root.bar.fontFamily
              text: armed ? "Sure?" : "Reset slot"
              tooltipText: "Flatten this USER slot (all bands to 0 dB,\npreamp to 0). Click twice to confirm."
              onClicked: {
                if (!armed) { armed = true; disarm.restart(); return }
                armed = false
                root.rn.resetEq()
              }

              Timer {
                id: disarm
                interval: 3000
                onTriggered: resetButton.armed = false
              }
            }

            Button {
              width: (parent.width - parent.spacing) / 2
              bordered: true
              foreground: root.bar.foreground
              fontFamily: root.bar.fontFamily
              text: "Back to controls"
              onClicked: root.view = "controls"
            }
          }

          SectionText {
            width: parent.width
            text: "Changes store on the RETRO NANO directly and stay after unplugging.\nThe slot keeps the same EQ on every device and every app."
            color: root.dim
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
          }
        }

        // ================= Settings =================
        Column {
          width: parent.width
          spacing: Style.space(14)
          visible: root.view === "settings"

          Section {
            title: "CONNECTION"

            SectionText {
              width: parent.width
              text: root.statusText
              wrapMode: Text.WordWrap
              textFormat: Text.PlainText
            }

            SectionText {
              width: parent.width
              visible: root.rn && root.rn.error.indexOf("not accessible") >= 0
              text: "Fix: copy udev/70-retro-nano.rules from the plugin folder\nto /etc/udev/rules.d/ and replug the device. It grants\nyour desktop session access to the RETRO NANO's hidraw node."
              color: root.dim
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
              textFormat: Text.PlainText
            }
          }

          Section {
            title: "SLOT NAMES"
            tip: "Display names for the three USER slots, shown in the bar\nand the EQ dropdown. The device itself does not store\nnames over USB, so they live in the plugin settings."

            Column {
              width: parent.width
              spacing: Style.space(8)

              Repeater {
                model: [
                  { key: "slot1Name", label: "USER1" },
                  { key: "slot2Name", label: "USER2" },
                  { key: "slot3Name", label: "USER3" }
                ]

                TextField {
                  required property var modelData
                  width: parent.width
                  foreground: root.bar.foreground
                  placeholderText: modelData.label
                  text: root.value(modelData.key)
                  onEditingFinished: if (text.trim() !== root.value(modelData.key)) root.save(modelData.key, text.trim())
                }
              }
            }
          }

          Section {
            title: "BAR SHOWS"

            Row {
              spacing: Style.space(8)

              Button {
                bordered: true
                selected: root.value("barPreset")
                foreground: root.bar.foreground
                fontFamily: root.bar.fontFamily
                text: (root.value("barPreset") ? "✓ " : "") + "EQ slot"
                tooltipText: "Show the active slot name in the bar.\nWith it off the bar shows just Retro Nano,\ndimmed while the device is not on USB."
                onClicked: root.save("barPreset", !root.value("barPreset"))
              }
            }
          }
        }
      }
      }
    }
  }
}
