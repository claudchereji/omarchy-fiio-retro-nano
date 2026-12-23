import QtQuick
import Quickshell
import Quickshell.Io

// Shared state for every bar instance. The RETRO NANO needs no connection
// daemon (USB HID opens per command), so this service only shells the
// retro-nano CLI, polls status, and queues writes. Settings come from the
// bar widget entry (shell.json); slot display names are kept there because
// the device does not expose preset names over USB.
Item {
  id: root

  // Injected by Omarchy's generic service loader.
  property var shell: null
  property bool panelOpen: false
  // Set by the `settings` / `editEq` IPC calls; the panel opens on that view.
  property string requestedView: ""
  property var settings: ({})

  readonly property string cli: String(Qt.resolvedUrl("bin/retro-nano")).replace(/^file:\/\//, "")

  // Setting defaults come from manifest.json (barWidget.defaults), the single
  // place they are declared for the shell and the panel.
  property var defaults: ({})
  property bool defaultsReady: false
  FileView {
    path: String(Qt.resolvedUrl("manifest.json")).replace(/^file:\/\//, "")
    blockLoading: true
    onLoaded: {
      try { root.defaults = JSON.parse(text()).barWidget.defaults } catch (e) { root.defaults = {} }
      root.defaultsReady = true
    }
  }

  property var status: ({})
  readonly property bool online: !!status.connected
  readonly property string hidraw: status.hidraw || ""
  readonly property int preset: status.preset !== undefined ? status.preset : -1
  readonly property string error: status.error || ""
  // Bands write only to the USER slots.
  readonly property bool editable: preset >= 0xA0 && preset <= 0xA2
  readonly property string slotName: {
    var key = "slot" + (preset - 0xA0 + 1) + "Name"
    return editable && root.settings[key] ? root.settings[key] : ""
  }
  readonly property string presetShort: {
    if (preset < 0) return ""
    if (preset === 0xA0 || preset === 0xA1 || preset === 0xA2) {
      var name = root.slotName
      return name || "USER" + (preset - 0xA0 + 1)
    }
    return "Stock"
  }

  // EQ editor: the ten bands of the active USER slot, the selected one, and
  // the slot's preamp (cmd 23).
  property var eqBands: []
  property real eqPreamp: 0
  property int eqBand: 0
  property string busyText: ""
  property string lastMessage: ""

  function slotLabel(code) {
    if (code < 0xA0 || code > 0xA2) return "Stock voicing"
    var key = "slot" + (code - 0xA0 + 1) + "Name"
    return root.settings[key] || "USER" + (code - 0xA0 + 1)
  }

  function loadBands() {
    if (bandsProc.running) return
    bandsProc.command = [root.cli, "bands"]
    bandsProc.running = true
  }

  // Optimistic band update so sliders don't snap back; the CLI verifies by
  // readback and refresh() corrects anything it refused.
  function setBand(i, fields) {
    var next = root.eqBands.slice()
    next[i] = Object.assign({}, next[i], fields)
    root.eqBands = next
    run(["setband", String(i), JSON.stringify(next[i])])
  }

  function setPreamp(db) {
    root.eqPreamp = db
    root._reloadBands = true
    run(["preamp", String(db)])
  }

  function setPreset(code) {
    patch({ preset: code })
    run(["preset", "0x" + code.toString(16)])
  }

  function resetEq() { root.run(["reset"]); root._reloadBands = true }
  property bool _reloadBands: false

  function importAutoeq(path) {
    root._job("Importing…", ["autoeq", path])
  }

  // ---- File picker for AutoEQ import ----
  function pickAutoeq() {
    if (pickProc.running || root.busyText) return
    pickProc.command = [root.cli, "pick", "open", "Import AutoEQ profile", "*.txt", Quickshell.env("HOME") + "/Downloads"]
    pickProc.running = true
  }

  function save(key, value) {
    var next = Object.assign({}, root.settings)
    next[key] = value
    if (root.shell) root.shell.updateEntryInline("io.github.claudchereji.retro-nano", next)
  }

  function configure(s) {
    root.settings = s || {}
    root.refresh()
  }

  function refresh() {
    // Hold the poll while a command owns the device; two processes writing
    // the same hidraw node can interleave frames.
    if (statusProc.running || actionProc.running || jobProc.running) return
    statusProc.command = [root.cli, "status"]
    statusProc.running = true
  }

  function patch(fields) {
    root.status = Object.assign({}, root.status, fields)
  }

  property var _queue: []

  function run(args) {
    // A newer command of the same kind supersedes a queued one (slider drags).
    root._queue = root._queue.filter(function (a) { return a[0] !== args[0] })
    root._queue.push(args)
    root._next()
  }

  function _next() {
    if (actionProc.running || root._queue.length === 0) return
    actionProc.command = [root.cli].concat(root._queue.shift())
    actionProc.running = true
  }

  function _job(text, args) {
    if (jobProc.running) return
    root.busyText = text
    root.lastMessage = ""
    jobProc.command = [root.cli].concat(args)
    jobProc.running = true
  }

  Timer {
    interval: root.panelOpen ? 2000 : 5000
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  Process {
    id: statusProc
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          root.status = JSON.parse(String(text || "{}"))
        } catch (e) {
          root.status = { connected: false, error: "retro-nano not ready" }
        }
      }
    }
  }

  Process {
    id: actionProc
    stderr: StdioCollector {
      onStreamFinished: {
        var msg = String(text || "").trim()
        if (msg) console.warn("io.github.claudchereji.retro-nano:", msg)
      }
    }
    onExited: {
      if (root._queue.length > 0) root._next()
      else if (root._reloadBands) { root._reloadBands = false; root.loadBands() }
      else root.refresh()
    }
  }

  Process {
    id: bandsProc
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var d = JSON.parse(String(text || "{}"))
          root.eqBands = d.bands || []
          if (d.preamp !== undefined) root.eqPreamp = d.preamp
        } catch (e) {
          root.eqBands = []
        }
      }
    }
  }

  Process {
    id: pickProc
    stdout: StdioCollector {
      onStreamFinished: {
        var path = String(text || "").trim()
        if (path) root.importAutoeq(path)
      }
    }
  }

  Process {
    id: jobProc
    stdout: StdioCollector { id: jobOut }
    stderr: StdioCollector { id: jobErr }
    onExited: function (code) {
      var out = String(jobOut.text || "").trim()
      if (code !== 0) {
        root.lastMessage = String(jobErr.text || "").trim().replace(/^retro-nano: (error: )?/, "")
        if (root.busyText === "Importing…") root.loadBands()  // show what landed
      } else if (root.busyText === "Importing…") {
        try {
          var a = JSON.parse(out)
          root.lastMessage = "Applied " + a.applied + " filters"
            + (a.skipped ? ", skipped " + a.skipped + " (" + a.skippedTypes.join(", ") + ")" : "")
            + (a.note ? ". " + a.note : "")
            + ". Preamp " + a.preamp + " dB."
        } catch (e) { root.lastMessage = out }
        root.loadBands()
      }
      root.busyText = ""
      root.refresh()
    }
  }

  IpcHandler {
    target: "io.github.claudchereji.retro-nano"

    function open(): void { if (root.shell) root.shell.summon("io.github.claudchereji.retro-nano") }
    function close(): void { if (root.shell) root.shell.hide("io.github.claudchereji.retro-nano") }
    function toggle(): void { if (root.shell) root.shell.toggle("io.github.claudchereji.retro-nano") }
    function settings(): void {
      root.requestedView = "settings"
      if (root.shell) root.shell.summon("io.github.claudchereji.retro-nano")
    }
    function editEq(): void {
      root.requestedView = "eq"
      if (root.shell) root.shell.summon("io.github.claudchereji.retro-nano")
    }
    function refresh(): void { root.refresh() }
    function set(key: string, value: string): void {
      if (!(key in root.settings)) return
      var current = root.settings[key]
      root.save(key, typeof current === "boolean" ? value === "true"
        : typeof current === "number" ? parseInt(value) : value)
    }
  }
}
