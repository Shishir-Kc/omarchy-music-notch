import QtQuick
import Quickshell
import Quickshell.Io
import "Model.js" as Model

// Copies the cover at `url` to a local `file`, or "" if there is none to be had. Any player can name
// any address, and an Image would load it whatever its size and wherever it redirects.
Process {
  id: fetch

  property string url: ""
  // Trusted ones, separated by spaces. A string, as an array would count as changed on every read.
  property string servers: ""
  property string file: ""

  property bool stale: false
  property int count: 0
  property string inline: ""
  // Two take turns, so the one being read is never written to.
  readonly property string target: Quickshell.env("XDG_RUNTIME_DIR") + "/music-notch-art-" + count % 2

  readonly property FileView reader: FileView {
    preload: false
    blockAllReads: true
    printErrors: false
  }
  // Read from its header before anything decodes it.
  function drawable() {
    reader.path = target
    const fit = Model.drawable(new Uint8Array(reader.data()))
    reader.path = ""
    return fit
  }

  onUrlChanged: start()
  onServersChanged: start()
  function start() {
    if (running) {
      stale = true
      running = false
      return
    }
    const source = Model.coverSource(url, servers.split(" "))
    if (!source) { file = ""; return }
    inline = source.base64 ?? ""
    stdinEnabled = inline !== ""
    // timeout, as curl's own does not cover a file that never answers, such as a pipe.
    command = ["timeout", "15"].concat(inline
      ? ["bash", "-c", 'base64 -d > "$1"', "bash", target]
      : ["curl", "-qsfg", "--proto", "=http,https,file", "--max-filesize", String(Model.MAX_COVER), "--remove-on-error", "-o", target, source.address])
    running = true
  }
  onStarted: {
    if (!inline) return
    write(inline)
    inline = ""
    stdinEnabled = false
  }
  onExited: code => {
    if (stale) {
      stale = false
      Qt.callLater(start)
    } else if (code === 0 && drawable()) {
      // The count also has a path that was used before read again.
      file = "file://" + target + "?" + count
      count++
    } else file = ""
  }
}
