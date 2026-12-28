import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "notch/Model.js" as Model

// Now-playing as a drop of liquid hanging from the screen edge. Its rim is the visualizer, and
// it is dyed by the cover.
Item {
  id: root

  // Set by the host.
  property var shell: null

  readonly property var players: Mpris.players.values
  readonly property var playing: players.find(p => p.isPlaying && p.trackTitle) ?? null
  property var lastPlayed: null
  // Pausing must not hand the notch to some other paused player.
  readonly property var player: playing
    ?? (players.includes(lastPlayed) && lastPlayed.trackTitle ? lastPlayed : players.find(p => p.trackTitle) ?? null)
  readonly property bool isPlaying: player?.isPlaying ?? false

  // Browsers drop the cover from a track's metadata partway through it, and may not send one at
  // all, so it is held for as long as the track lasts.
  property string artUrl: ""
  property string artTrack: ""
  readonly property var track: ({
    url: String(player?.metadata["xesam:url"] ?? ""),
    title: player?.trackTitle ?? "",
    art: player?.trackArtUrl ?? ""
  })
  onTrackChanged: {
    const id = track.url + "\n" + track.title
    if (track.art) artUrl = track.art
    else if (id !== artTrack) artUrl = Model.youtubeThumbnail(track.url)
    artTrack = id
  }

  onPlayingChanged: if (playing) lastPlayed = playing

  // Drives everything that moves with the music, so a pause winds it all down together.
  property real energy: isPlaying ? 1 : 0
  Behavior on energy {
    id: energyChange
    // targetValue, as isPlaying itself would still give the previous timing here.
    NumberAnimation {
      duration: Style.duration(energyChange.targetValue ? 500 : 1800)
      easing.type: energyChange.targetValue ? Easing.OutCubic : Easing.InOutQuad
    }
  }

  // { h, s } of the cover, or null to use the theme's accent. Kept until the next cover's is
  // known, so the colors fade straight from one to the other.
  property var dye: null
  readonly property string swatchFile: Quickshell.env("XDG_RUNTIME_DIR") + "/music-notch-cover.png"
  function swatched() {
    // Same path every time, so clear it to have it read again.
    quantizer.source = ""
    quantizer.source = "file://" + swatchFile
  }
  ColorQuantizer {
    id: quantizer
    depth: 4
    rescaleSize: 32
    onColorsChanged: if (colors.length) root.dye = Model.vividHue(colors)
  }

  readonly property real hue: dye ? dye.h : Math.max(0, Commons.Color.accent.hslHue)
  readonly property real saturation: dye ? Math.min(0.9, Math.max(0.55, dye.s)) : Commons.Color.accent.hslSaturation
  property color glow: Qt.hsla(hue, saturation, 0.7, 1)
  property color echo: Qt.hsla((hue + 0.09) % 1, saturation, 0.55, 1)
  property color deep: Qt.hsla(hue, saturation * 0.6, 0.13, 1)
  readonly property color ink: "#f4f4f6"
  Behavior on glow { ColorAnimation { duration: Style.duration(900); easing.type: Easing.InOutQuad } }
  Behavior on echo { ColorAnimation { duration: Style.duration(900); easing.type: Easing.InOutQuad } }
  Behavior on deep { ColorAnimation { duration: Style.duration(900); easing.type: Easing.InOutQuad } }

  // Glass mode: see-through, with light on its edges. Hyprland blurs what is behind it.
  WatchedFile {
    id: config
    path: Quickshell.env("HOME") + "/.config/omarchy/shell.json"
  }
  readonly property bool glassy: Model.setting(config.text, "x64_x86.music-notch", "glass") === true
  property real glass: glassy ? 1 : 0
  Behavior on glass { NumberAnimation { duration: Style.duration(500); easing.type: Easing.InOutQuad } }
  function toggleGlass() { shell?.updateEntryInline("x64_x86.music-notch", { glass: !glassy }) }

  // Omarchy leaves blur off, so it is asked for while there is glass to frost, and only in the
  // running Hyprland. Blur that is already on keeps its own look, and is not turned off after.
  readonly property bool frosted: glass > 0
  function frost(on) {
    Quickshell.execDetached(["hyprctl", "eval", `
      local on = ${on}
      if on and not hl.get_config("decoration.blur.enabled") then
        music_notch_blur = true
        hl.config({ decoration = { blur = { enabled = true, size = 6, passes = 3, brightness = 0.85, contrast = 1.0, vibrancy = 0.35, noise = 0.01 } } })
      elseif not on and music_notch_blur then
        music_notch_blur = nil
        hl.config({ decoration = { blur = { enabled = false } } })
      end
      hl.window_rule({ name = "music-notch-only", match = { class = ".*" }, no_blur = true, enabled = music_notch_blur == true })
      hl.layer_rule({ name = "music-notch-blur", match = { namespace = "^music-notch$" }, blur = true, ignore_alpha = 0.42, enabled = on })`])
  }
  onFrostedChanged: frost(frosted)
  Component.onCompleted: if (frosted) frost(true)
  Component.onDestruction: if (frosted) frost(false)
  Connections {
    target: Hyprland
    // A reload drops all of it, along with whose blur it was.
    function onRawEvent(event) {
      if (event.name !== "configreloaded") return
      Quickshell.execDetached(["hyprctl", "eval", "music_notch_blur = nil"])
      if (root.frosted) root.frost(true)
    }
  }

  // Left as they were on pause, for the energy to settle.
  property var bars: Array(16).fill(0)
  // The screen the notch is open on.
  property string openOn: ""
  readonly property bool open: openOn !== ""

  // The screen the shortcut holds the notch open on.
  property string pinned: ""
  // Closed by the shortcut under the pointer, so hovering must start over to open it.
  property bool dismissed: false
  onPlayerChanged: if (!player) pinned = ""

  ShellIpc {
    target: "x64_x86.music-notch"
    function toggle(): void {
      if (!root.player) return
      // Dismissing closes it at once, which changes root.open.
      const wasOpen = root.open
      root.dismissed = wasOpen
      root.pinned = wasOpen ? "" : Hyprland.focusedMonitor?.name ?? Quickshell.screens[0].name
    }
    function toggleGlass(): void { root.toggleGlass() }
  }

  property bool skipFrame: false

  readonly property var spectrum: Model.createSpectrum()

  // Raw sound as lines of numbers, 62 a second. A visualizer like cava would hold several
  // times the memory of the rest of the notch. Once od is gone, parec ends on its next write.
  Process {
    running: root.isPlaying && !Style.reduceMotion
    command: ["bash", "-c", `exec stdbuf -oL od -An -v -td2 -w${Model.HOP * 2} < <(exec parec -d @DEFAULT_MONITOR@ \
      --client-name="Music Notch" --format=s16le --channels=1 --rate=${Model.RATE} --latency-msec=16)`]
    stdout: SplitParser {
      onRead: line => {
        Model.feed(root.spectrum, line)
        // The closed bead is small enough for half the frames.
        root.skipFrame = !root.open && !root.skipFrame
        if (root.skipFrame) return
        // Falling gradually also hides the audio stopping just before the player says so.
        const fall = root.open ? 0.93 : 0.86
        const next = Model.levels(root.spectrum).map((v, i) => {
          const level = Math.max(v, root.bars[i] * fall)
          return level < 0.005 ? 0 : level
        })
        // Silence repeats itself; do not redraw for it.
        if (next.some(v => v > 0) || root.bars.some(v => v > 0)) root.bars = next
      }
    }
  }

  component Label: Text {
    textFormat: Text.PlainText
    color: root.ink
    font.family: Style.font.family
    elide: Text.ElideRight
    // Keeps the text readable over whatever shows through the glass.
    style: root.glassy ? Text.Raised : Text.Normal
    styleColor: Qt.rgba(0, 0, 0, 0.45)
  }

  component SkipButton: PanelActionButton {
    id: skip
    foreground: root.ink
    fontSize: Style.font.iconLarge
    radius: size / 2
    anchors.verticalCenter: parent.verticalCenter

    property int direction: 1
    property real nudge: 0
    transform: Translate { x: skip.nudge }
    onClicked: {
      nudged.hit(direction * Style.space(9))
      pulse.fire()
    }
    Impulse { id: nudged; target: skip; property: "nudge"; settle: 600 }
    Pulse { id: pulse }
  }

  // Knocks a property away from 0 and lets it swing back to rest.
  component Impulse: SequentialAnimation {
    id: impulse
    property var target
    property string property
    property real strength: 0
    property int settle: 900
    function hit(amount) {
      if (Style.reduceMotion) return
      strength = amount
      restart()
    }
    NumberAnimation { target: impulse.target; property: impulse.property; to: impulse.strength; duration: 90; easing.type: Easing.OutCubic }
    NumberAnimation { target: impulse.target; property: impulse.property; to: 0; duration: impulse.settle; easing.type: Easing.OutElastic; easing.period: 0.42 }
  }

  // A ring running out from a pressed button.
  component Pulse: Rectangle {
    id: ring
    property real spent: 1
    function fire() { if (!Style.reduceMotion) running.restart() }
    anchors.centerIn: parent
    width: parent.width
    height: width
    radius: width / 2
    color: "transparent"
    border.width: Style.space(2)
    border.color: root.glow
    scale: 0.7 + spent
    opacity: 0.8 * (1 - spent)
    visible: spent < 1
    NumberAnimation { id: running; target: ring; property: "spent"; from: 0; to: 1; duration: 480; easing.type: Easing.OutCubic }
  }

  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: win
      required property var modelData
      screen: modelData
      visible: root.player !== null
      anchors.top: true
      implicitWidth: Style.space(740)
      implicitHeight: Style.space(200)
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.namespace: "music-notch"
      WlrLayershell.layer: WlrLayer.Top
      // Only the drop takes the pointer; its flanks and ripples let clicks through.
      mask: Region { item: drop }

      readonly property bool held: root.pinned === modelData.name || (hover.hovered && !root.dismissed) || timeline.dragging
      // Stays open a moment after the pointer slips off, as the timeline is close to the edge.
      property bool lingering: false
      onHeldChanged: {
        if (held) lingering = true
        else leaving.restart()
      }
      Timer {
        id: leaving
        interval: 800
        onTriggered: win.lingering = win.held
      }
      readonly property bool open: held || (!root.dismissed && lingering)
      onOpenChanged: {
        if (open) root.openOn = modelData.name
        else {
          // Or it would open again once the pointer leaves after the shortcut closed it.
          lingering = false
          if (root.openOn === modelData.name) root.openOn = ""
        }
        if (open) splashing.restart()
      }

      // One part of the entrance: 0 is the bead on the screen edge, 1 fully arrived. Parts come
      // in one after another but leave together, and can turn around midway.
      component Stage: QtObject {
        id: stage
        property int delay: 0
        property int duration: 340
        property int exit: 70
        property real overshoot: 0
        property real value: win.open ? 1 : 0
        Behavior on value {
          id: change
          SequentialAnimation {
            PauseAnimation { duration: Style.duration(change.targetValue ? stage.delay : 0) }
            NumberAnimation {
              duration: Style.duration(change.targetValue ? stage.duration : stage.exit)
              easing.type: change.targetValue && stage.overshoot ? Easing.OutBack : Easing.OutCubic
              easing.overshoot: stage.overshoot
            }
          }
        }
      }

      // A narrow drop falls, then spreads while the record rolls out of its middle.
      Stage { id: fall; duration: 460; exit: 240; overshoot: 1.7 }
      Stage { id: spread; delay: 70; duration: 420; exit: 200 }
      Stage { id: recordIn; delay: 90; duration: 400; exit: 130 }
      Stage { id: titleIn; delay: 290 }
      Stage { id: previousIn; delay: 310; overshoot: 2 }
      Stage { id: playIn; delay: 350; overshoot: 2 }
      Stage { id: nextIn; delay: 390; overshoot: 2 }
      Stage { id: timelineIn; delay: 370 }

      // Rings running out over the surface as the drop lands.
      property real splash: 0
      NumberAnimation {
        id: splashing
        target: win
        property: "splash"
        from: 1
        to: 0
        duration: Style.duration(900)
        easing.type: Easing.OutQuad
      }

      // The liquid's answer to the buttons: leaning to a side, and bobbing up and down.
      property real tilt: 0
      property real bob: 0
      Impulse { id: slosh; target: win; property: "tilt"; settle: 1100 }
      Impulse { id: bounce; target: win; property: "bob" }

      // Extra spin of the record, in degrees a second.
      property real flick: 0
      NumberAnimation { id: flicking; target: win; property: "flick"; to: 0; duration: Style.duration(1000); easing.type: Easing.OutCubic }

      property int direction: 1
      function skipped(way) {
        direction = way
        slosh.hit(way * Style.space(15))
        flicking.from = way * 1100
        flicking.restart()
      }

      function toggled(plays) {
        bounce.hit(plays ? Style.space(17) : -Style.space(15))
        if (plays) splashing.restart()
      }

      // The title leaves towards where the skip came from, and the next one follows it in.
      readonly property string nowPlaying: (root.player?.trackTitle ?? "") + "\n" + (root.player?.trackArtist ?? "")
      property string shownTitle: ""
      property string shownArtist: ""
      property real titleShift: 0
      property real titleFade: 1
      onNowPlayingChanged: swapping.restart()
      SequentialAnimation {
        id: swapping
        ParallelAnimation {
          NumberAnimation { target: win; property: "titleShift"; to: -win.direction * Style.space(16); duration: Style.duration(130); easing.type: Easing.OutCubic }
          NumberAnimation { target: win; property: "titleFade"; to: 0; duration: Style.duration(130) }
        }
        ScriptAction {
          script: {
            win.shownTitle = root.player?.trackTitle ?? ""
            win.shownArtist = root.player?.trackArtist ?? ""
            win.titleShift = win.direction * Style.space(16)
            // A track that ends by itself moves on forwards.
            win.direction = 1
          }
        }
        ParallelAnimation {
          NumberAnimation { target: win; property: "titleShift"; to: 0; duration: Style.duration(280); easing.type: Easing.OutCubic }
          NumberAnimation { target: win; property: "titleFade"; to: 1; duration: Style.duration(280) }
        }
      }

      function wide(from, to) { return Style.space(from + (to - from) * spread.value) }
      function deep(from, to) { return Style.space(from + (to - from) * fall.value) }

      ShaderEffect {
        anchors.fill: parent
        fragmentShader: Qt.resolvedUrl("notch/shaders/rim.frag.qsb")
        readonly property size size: Qt.size(width, height)
        readonly property real unit: Style.spaceReal(1)
        readonly property real plateau: win.wide(40, 170)
        readonly property real slope: win.wide(110, 200)
        readonly property real depth: win.deep(5, 128) + win.bob * fall.value
        readonly property real tilt: win.tilt * fall.value
        readonly property real gain: win.deep(4, 22) * root.energy
        readonly property real ripple: Style.space(7)
        readonly property real splash: win.splash
        readonly property vector4d bars0: Qt.vector4d(root.bars[0], root.bars[1], root.bars[2], root.bars[3])
        readonly property vector4d bars1: Qt.vector4d(root.bars[4], root.bars[5], root.bars[6], root.bars[7])
        readonly property vector4d bars2: Qt.vector4d(root.bars[8], root.bars[9], root.bars[10], root.bars[11])
        readonly property vector4d bars3: Qt.vector4d(root.bars[12], root.bars[13], root.bars[14], root.bars[15])
        readonly property color glow: root.glow
        readonly property color echo: root.echo
        readonly property color deep: root.deep
        readonly property real glass: root.glass
        // The highlight follows the pointer, and rests on the left.
        property real light: hover.hovered ? hover.point.position.x : width * 0.3
        Behavior on light { NumberAnimation { duration: Style.duration(260); easing.type: Easing.OutCubic } }
      }

      // On the whole window, whose mask is the drop: inside the drop, the timeline and buttons
      // lying over it would keep the pointer from it.
      HoverHandler {
        id: hover
        onHoveredChanged: root.dismissed = false
      }

      Item {
        id: drop
        anchors.horizontalCenter: parent.horizontalCenter
        width: win.wide(240, 440)
        height: win.deep(6, 128)

        TapHandler {
          acceptedButtons: Qt.RightButton
          onTapped: root.toggleGlass()
        }
      }

      Item {
        id: content
        anchors.horizontalCenter: parent.horizontalCenter
        // Carried a little by the liquid.
        anchors.horizontalCenterOffset: win.tilt * 0.3
        y: Style.space(16) + win.bob * 0.35
        width: Style.space(420)
        height: Style.space(92)
        visible: recordIn.value > 0

        ShaderEffect {
          id: record
          width: Style.space(92)
          height: width
          x: (1 - recordIn.value) * (content.width - width) / 2
          y: (recordIn.value - 1) * Style.space(40)
          rotation: (1 - recordIn.value) * 240
          scale: 0.6 + 0.4 * recordIn.value
          opacity: Math.min(1, recordIn.value * 2)
          fragmentShader: Qt.resolvedUrl("notch/shaders/record.frag.qsb")
          readonly property var source: win.cover
          readonly property real aspect: win.cover.aspect
          readonly property var previous: win.oldCover
          readonly property real previousAspect: win.oldCover.aspect
          property real blend: 1
          NumberAnimation on blend {
            id: blending
            running: false
            from: 0
            to: 1
            duration: Style.duration(900)
            easing.type: Easing.InOutQuad
            onFinished: win.oldCover.source = ""
          }
          readonly property real radius: width / 2
          readonly property color glow: root.glow
          readonly property color deep: root.deep
          property real angle: 0

          Label {
            anchors.centerIn: parent
            opacity: (record.aspect ? 0 : record.blend) + (record.previousAspect ? 0 : 1 - record.blend)
            text: "󰝚"
            color: root.glow
            font.pixelSize: Style.font.displayLarge
          }
        }

        Item {
          // Not anchored to the record, which rolls in.
          x: record.width + Style.space(18)
          width: parent.width - x
          height: parent.height

          Column {
            anchors.left: parent.left
            anchors.right: controls.left
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: controls.verticalCenter
            spacing: Style.space(2)
            opacity: titleIn.value * win.titleFade
            transform: Translate { x: (titleIn.value - 1) * Style.space(22) + win.titleShift }

            Label {
              width: parent.width
              text: win.shownTitle
              font.pixelSize: Style.font.title
              font.bold: true
            }
            Label {
              width: parent.width
              visible: text !== ""
              text: win.shownArtist
              color: root.glassy ? Qt.hsla(root.glow.hslHue, root.glow.hslSaturation, 0.88, 1) : root.glow
              font.pixelSize: Style.font.bodySmall
            }
          }

          Row {
            id: controls
            anchors.right: parent.right
            y: Style.space(4)
            spacing: Style.space(6)

            SkipButton {
              iconText: "󰒮"
              scale: previousIn.value
              enabled: root.player?.canGoPrevious ?? false
              direction: -1
              onClicked: {
                win.skipped(-1)
                root.player.previous()
              }
            }

            // Round at rest, squarer while playing.
            Rectangle {
              width: Style.space(40)
              height: width
              radius: root.isPlaying ? width * 0.32 : width / 2
              color: Qt.rgba(
                root.glow.r + (1 - root.glow.r) * 0.35 * root.glass,
                root.glow.g + (1 - root.glow.g) * 0.35 * root.glass,
                root.glow.b + (1 - root.glow.b) * 0.35 * root.glass,
                1 - 0.62 * root.glass)
              border.width: root.glass > 0 ? 1 : 0
              border.color: Qt.rgba(1, 1, 1, 0.45 * root.glass)
              opacity: press.enabled ? 1 : 0.4
              scale: playIn.value * give
              property real give: press.pressed ? 0.84 : 1
              Behavior on radius { NumberAnimation { duration: Style.duration(200); easing.type: Easing.OutCubic } }
              Behavior on give {
                id: giving
                NumberAnimation {
                  duration: Style.duration(giving.targetValue === 1 ? 420 : 90)
                  easing.type: giving.targetValue === 1 ? Easing.OutBack : Easing.OutCubic
                  easing.overshoot: 4
                }
              }

              // One icon turns into the other.
              component Glyph: Label {
                property bool shown
                property real turn: shown ? 1 : 0
                Behavior on turn { NumberAnimation { duration: Style.duration(260); easing.type: Easing.OutCubic } }
                anchors.centerIn: parent
                color: root.glassy ? root.ink : root.deep
                font.pixelSize: Style.font.display
                opacity: turn
                scale: 0.4 + 0.6 * turn
              }
              Glyph { text: "󰏤"; shown: root.isPlaying; rotation: (1 - turn) * 90 }
              Glyph { text: "󰐊"; shown: !root.isPlaying; rotation: (turn - 1) * 90 }
              Pulse { id: playPulse }
              MouseArea {
                id: press
                anchors.fill: parent
                enabled: root.player?.canTogglePlaying ?? false
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  win.toggled(!root.isPlaying)
                  playPulse.fire()
                  root.player.togglePlaying()
                }
              }
            }

            SkipButton {
              iconText: "󰒭"
              scale: nextIn.value
              enabled: root.player?.canGoNext ?? false
              onClicked: {
                win.skipped(1)
                root.player.next()
              }
            }
          }

          Label {
            id: elapsed
            anchors.verticalCenter: timeline.verticalCenter
            text: Model.formatTime(timeline.liveValue)
            visible: total.visible
            opacity: (root.glassy ? 0.95 : 0.7) * timelineIn.value
            font.pixelSize: Style.font.caption
          }
          Label {
            id: total
            anchors.right: parent.right
            anchors.verticalCenter: timeline.verticalCenter
            visible: root.player?.lengthSupported ?? false
            text: Model.formatTime(root.player?.length)
            opacity: (root.glassy ? 0.95 : 0.7) * timelineIn.value
            font.pixelSize: Style.font.caption
          }

          PanelSlider {
            id: timeline
            opacity: timelineIn.value
            transform: Translate { y: (1 - timelineIn.value) * Style.space(12) }
            anchors.left: elapsed.right
            anchors.right: total.left
            anchors.margins: Style.space(4)
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Style.space(4)
            // PanelSlider takes its knob ring color from a bar; its own line is
            // hidden and drawn below as a wave up to the knob and a thin rail after.
            bar: QtObject {
              property color foreground: root.ink
              property color background: root.glow
            }
            trackColor: "transparent"
            fillColor: "transparent"
            knobColor: root.glow
            enabled: !!root.player && root.player.canSeek && root.player.lengthSupported
            maximum: root.player?.lengthSupported ? Math.max(1, root.player.length) : 1
            value: root.player?.lengthSupported ? root.player.position : 0
            step: 5
            onReleased: position => root.player.position = position

            readonly property real startX: trackX(0)
            // Eased like PanelSlider's knob, so the wave stays attached to it.
            property real knobX: trackX(progress)
            Behavior on knobX {
              enabled: !timeline.dragging
              NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
            }

            Rectangle {
              x: Math.min(timeline.knobX + timeline.knobSize / 2, timeline.trackX(1))
              width: timeline.trackX(1) - x
              height: Math.max(1, Style.space(2))
              anchors.verticalCenter: parent.verticalCenter
              color: Util.alpha(root.ink, 0.3)
            }

            ShaderEffect {
              id: wave
              anchors.fill: parent
              fragmentShader: Qt.resolvedUrl("notch/shaders/wave.frag.qsb")
              readonly property size size: Qt.size(width, height)
              readonly property real from: timeline.startX
              readonly property real to: timeline.knobX
              // Pausing pulls the wave flat.
              readonly property real amplitude: Style.space(3) * root.energy
              readonly property real wavelength: Style.space(20)
              readonly property real thickness: Style.space(4)
              readonly property color color: root.glow
              property real phase: 0
            }
          }
        }
      }

      // The record turns once in 14 seconds and the wave travels its length in 1.2, at full energy.
      FrameAnimation {
        running: content.visible && (root.energy > 0 || win.flick !== 0) && !Style.reduceMotion
        onTriggered: {
          record.angle = (record.angle + frameTime * (root.energy * 360 / 14 + win.flick) * Math.PI / 180) % (2 * Math.PI)
          wave.phase = (wave.phase - frameTime * root.energy * 2 * Math.PI / 1.2) % (2 * Math.PI)
        }
      }

      // Two covers take turns, so the record can fade from one to the next.
      property Cover cover: coverA
      property Cover oldCover: coverB
      Cover { id: coverA }
      Cover { id: coverB }

      Connections {
        target: root
        function onArtUrlChanged() { win.loadCover() }
      }
      Component.onCompleted: loadCover()

      function loadCover() {
        oldCover.source = root.artUrl
        // An empty or already loaded source never reports back.
        if (oldCover.status !== Image.Loading) turnCover()
      }

      function turnCover() {
        const next = oldCover
        oldCover = cover
        cover = next
        blending.restart()
        if (modelData !== Quickshell.screens[0]) return
        // Its colors are read back from a small copy, which also covers the https covers
        // Spotify gives; ColorQuantizer itself only opens local files.
        if (cover.status !== Image.Ready) root.dye = null
        else cover.grabToImage(result => { if (result.saveToFile(root.swatchFile)) root.swatched() }, Qt.size(32, 32))
      }

      // Drawn by the record's shader. sourceSize only ever shrinks the file to fit.
      component Cover: Image {
        id: image
        readonly property real aspect: status === Image.Ready ? implicitWidth / implicitHeight : 0
        visible: false
        asynchronous: true
        cache: false
        sourceSize: Qt.size(record.width * 2, record.width * 2)
        onStatusChanged: if (win.oldCover === image && String(source) === root.artUrl && (status === Image.Ready || status === Image.Error)) win.turnCover()
      }

      // MPRIS never announces position, so re-read it, only while it can be seen.
      Timer {
        interval: 1000
        repeat: true
        triggeredOnStart: true
        running: win.open && root.player !== null
        onTriggered: root.player.positionChanged()
      }
    }
  }
}
