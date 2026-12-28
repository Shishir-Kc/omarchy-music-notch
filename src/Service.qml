import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Wayland
import Quickshell.Widgets
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Now-playing as a drop of liquid hanging from the screen edge. Its rim is the visualizer, and
// it is dyed by the cover.
Item {
  id: root

  readonly property var players: Mpris.players.values
  readonly property var playing: players.find(p => p.isPlaying && p.trackTitle) ?? null
  property var lastPlayed: null
  // Pausing must not hand the notch to some other paused player.
  readonly property var player: playing
    ?? (players.includes(lastPlayed) && lastPlayed.trackTitle ? lastPlayed : players.find(p => p.trackTitle) ?? null)
  readonly property bool isPlaying: player?.isPlaying ?? false
  readonly property string artUrl: player?.trackArtUrl ?? ""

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

  // { h, s } of the cover, or null to use the theme's accent.
  property var dye: null
  onArtUrlChanged: if (!artUrl) dye = null
  readonly property real hue: dye ? dye.h : Math.max(0, Commons.Color.accent.hslHue)
  readonly property real saturation: dye ? Math.min(0.9, Math.max(0.55, dye.s)) : Commons.Color.accent.hslSaturation
  property color glow: Qt.hsla(hue, saturation, 0.7, 1)
  property color echo: Qt.hsla((hue + 0.09) % 1, saturation, 0.55, 1)
  property color deep: Qt.hsla(hue, saturation * 0.6, 0.13, 1)
  readonly property color ink: "#f4f4f6"
  Behavior on glow { ColorAnimation { duration: Style.duration(300) } }
  Behavior on echo { ColorAnimation { duration: Style.duration(300) } }
  Behavior on deep { ColorAnimation { duration: Style.duration(300) } }

  // Left as they were on pause, for the energy to settle.
  property var bars: Array(16).fill(0)
  property bool open: false
  property bool skipFrame: false

  Process {
    running: root.isPlaying && !Style.reduceMotion
    command: ["cava", "-p", Qt.resolvedUrl("cava.conf").toString().replace("file://", "")]
    stdout: SplitParser {
      onRead: line => {
        // The closed bead is small enough for half the frames.
        root.skipFrame = !root.open && !root.skipFrame
        if (root.skipFrame) return
        // Falling gradually also hides the audio stopping just before the player says so.
        const fall = root.open ? 0.93 : 0.86
        const next = line.split(";", 16).map((v, i) => {
          const level = Math.max(Number(v) / 100 || 0, root.bars[i] * fall)
          return level < 0.005 ? 0 : level
        })
        // Silence repeats itself; do not redraw for it.
        if (next.length === 16 && (next.some(v => v > 0) || root.bars.some(v => v > 0))) root.bars = next
      }
    }
  }

  component Label: Text {
    textFormat: Text.PlainText
    color: root.ink
    font.family: Style.font.family
    elide: Text.ElideRight
  }

  component SkipButton: PanelActionButton {
    foreground: root.ink
    fontSize: Style.font.iconLarge
    radius: size / 2
    anchors.verticalCenter: parent.verticalCenter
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

      readonly property bool open: hover.hovered || timeline.dragging
      onOpenChanged: {
        root.open = open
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

      function wide(from, to) { return Style.space(from + (to - from) * spread.value) }
      function deep(from, to) { return Style.space(from + (to - from) * fall.value) }

      component Liquid: Shape {
        id: liquid
        property alias color: body.fillColor
        property alias gradient: body.fillGradient
        property real gain
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
          id: body
          strokeColor: "transparent"
          PathPolyline {
            path: Model.rim(win.width, win.wide(40, 170), win.wide(110, 200), win.deep(5, 128), root.bars,
              win.deep(4, 22) * liquid.gain * root.energy, Style.space(7) * liquid.gain, win.splash).map(p => Qt.point(p.x, p.y))
          }
        }
      }

      Liquid { gain: 1.9; color: Util.alpha(root.echo, 0.35) }
      Liquid { gain: 1.4; color: Util.alpha(root.glow, 0.6) }
      Liquid {
        gain: 0.8
        // Black at the top, so the drop grows out of the bezel.
        gradient: LinearGradient {
          x1: 0; y1: 0; x2: 0; y2: Style.space(130)
          GradientStop { position: 0; color: "#050506" }
          GradientStop { position: 1; color: root.deep }
        }
      }

      Item {
        id: drop
        anchors.horizontalCenter: parent.horizontalCenter
        width: win.wide(240, 440)
        height: win.deep(6, 128)

        HoverHandler { id: hover }
      }

      Item {
        id: content
        anchors.horizontalCenter: parent.horizontalCenter
        y: Style.space(16)
        width: Style.space(420)
        height: Style.space(92)
        visible: recordIn.value > 0

        // The cover as a record.
        ClippingRectangle {
          id: record
          width: Style.space(92)
          height: width
          radius: width / 2
          color: Util.alpha(root.glow, 0.2)
          x: (1 - recordIn.value) * (content.width - width) / 2
          y: (recordIn.value - 1) * Style.space(40)
          rotation: (1 - recordIn.value) * 240
          scale: 0.6 + 0.4 * recordIn.value
          opacity: Math.min(1, recordIn.value * 2)

          Label {
            anchors.centerIn: parent
            visible: cover.status !== Image.Ready
            text: "󰝚"
            color: root.glow
            font.pixelSize: Style.font.displayLarge
          }

          SizedImage {
            id: cover
            anchors.fill: parent
            crop: true
            cache: false
            url: root.artUrl
          }

          Repeater {
            model: [0.98, 0.8, 0.62, 0.44]
            Rectangle {
              required property real modelData
              anchors.centerIn: parent
              width: record.width * modelData
              height: width
              radius: width / 2
              color: "transparent"
              border.width: 1
              border.color: Qt.rgba(0, 0, 0, 0.28)
            }
          }

          Rectangle {
            anchors.centerIn: parent
            width: Style.space(16)
            height: width
            radius: width / 2
            color: root.deep
            border.width: Style.space(3)
            border.color: root.glow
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
            opacity: titleIn.value
            transform: Translate { x: (titleIn.value - 1) * Style.space(22) }

            Label {
              width: parent.width
              text: root.player?.trackTitle ?? ""
              font.pixelSize: Style.font.title
              font.bold: true
            }
            Label {
              width: parent.width
              visible: text !== ""
              text: root.player?.trackArtist ?? ""
              color: root.glow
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
              onClicked: root.player.previous()
            }

            // Round at rest, squarer while playing.
            Rectangle {
              width: Style.space(40)
              height: width
              radius: root.isPlaying ? width * 0.32 : width / 2
              color: root.glow
              opacity: press.enabled ? 1 : 0.4
              scale: playIn.value * give
              property real give: press.pressed ? 0.93 : 1
              Behavior on radius { NumberAnimation { duration: Style.duration(200); easing.type: Easing.OutCubic } }
              Behavior on give { NumberAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic } }

              Label {
                anchors.centerIn: parent
                text: root.isPlaying ? "󰏤" : "󰐊"
                color: root.deep
                font.pixelSize: Style.font.display
              }
              MouseArea {
                id: press
                anchors.fill: parent
                enabled: root.player?.canTogglePlaying ?? false
                cursorShape: Qt.PointingHandCursor
                onClicked: root.player.togglePlaying()
              }
            }

            SkipButton {
              iconText: "󰒭"
              scale: nextIn.value
              enabled: root.player?.canGoNext ?? false
              onClicked: root.player.next()
            }
          }

          Label {
            id: elapsed
            anchors.verticalCenter: timeline.verticalCenter
            text: Model.formatTime(timeline.liveValue)
            visible: total.visible
            opacity: 0.7 * timelineIn.value
            font.pixelSize: Style.font.caption
          }
          Label {
            id: total
            anchors.right: parent.right
            anchors.verticalCenter: timeline.verticalCenter
            visible: root.player?.lengthSupported ?? false
            text: Model.formatTime(root.player?.length)
            opacity: 0.7 * timelineIn.value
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

            Shape {
              id: wave
              anchors.fill: parent
              preferredRendererType: Shape.CurveRenderer
              property real phase: 0
              // Pausing pulls the wave flat.
              readonly property real amplitude: Style.space(3) * root.energy

              ShapePath {
                strokeColor: root.glow
                strokeWidth: Style.space(4)
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin

                PathPolyline {
                  path: {
                    const points = []
                    const at = x => Qt.point(x, wave.height / 2
                      + wave.amplitude * Math.sin((x - timeline.startX) / Style.space(20) * 2 * Math.PI + wave.phase))
                    for (let x = timeline.startX; x < timeline.knobX; x += 2) points.push(at(x))
                    points.push(at(timeline.knobX))
                    return points
                  }
                }
              }
            }
          }
        }
      }

      // The record turns once in 14 seconds and the wave travels its length in 1.2, at full energy.
      FrameAnimation {
        running: content.visible && root.energy > 0 && !Style.reduceMotion
        onTriggered: {
          cover.rotation = (cover.rotation + frameTime * root.energy * 360 / 14) % 360
          wave.phase = (wave.phase - frameTime * root.energy * 2 * Math.PI / 1.2) % (2 * Math.PI)
        }
      }

      // Reads the cover's colors. A Canvas also loads the https covers Spotify gives,
      // which Quickshell's ColorQuantizer cannot.
      Canvas {
        id: sampler
        readonly property string url: root.artUrl
        width: 24
        height: 24
        opacity: 0
        onUrlChanged: if (url) loadImage(url)
        Component.onCompleted: if (url) loadImage(url)
        onImageLoaded: requestPaint()
        onPaint: {
          if (!url || !isImageLoaded(url)) return
          const ctx = getContext("2d")
          ctx.clearRect(0, 0, width, height)
          ctx.drawImage(url, 0, 0, width, height)
          root.dye = Model.vividHue(ctx.getImageData(0, 0, width, height).data)
          unloadImage(url)
        }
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
