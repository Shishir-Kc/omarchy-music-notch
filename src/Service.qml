import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Wayland
import Quickshell.Widgets
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: root

  readonly property var players: Mpris.players.values
  readonly property var playing: players.find(p => p.isPlaying && p.trackTitle) ?? null
  property var lastPlayed: null
  // Pausing must not hand the notch to some other paused player.
  readonly property var player: playing
    ?? (players.includes(lastPlayed) && lastPlayed.trackTitle ? lastPlayed : players.find(p => p.trackTitle) ?? null)

  onPlayingChanged: if (playing) lastPlayed = playing

  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: win
      required property var modelData
      screen: modelData
      visible: root.player !== null
      anchors.top: true
      implicitWidth: notch.width + notch.flare * 2
      implicitHeight: notch.height
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.namespace: "music-notch"
      WlrLayershell.layer: WlrLayer.Top
      mask: Region { item: notch }

      Item {
        id: notch
        readonly property bool open: hover.hovered || timeline.dragging
        // How far each side sweeps out past the content to meet the screen edge.
        readonly property real flare: Style.space(170)

        anchors.horizontalCenter: parent.horizontalCenter
        width: Style.space(320)
        height: Style.space(104)
        // Closed, only the bottom sliver hangs into the screen as the hover target.
        y: open ? 0 : Style.space(6) - height

        Behavior on y {
          NumberAnimation {
            duration: Style.duration(notch.open ? 180 : 120)
            easing.type: Easing.Bezier
            easing.bezierCurve: Style.easeOut
          }
        }

        HoverHandler { id: hover }

        Shape {
          id: outline
          x: -notch.flare
          width: notch.width + notch.flare * 2
          height: notch.height
          preferredRendererType: Shape.CurveRenderer
          readonly property real slope: notch.flare + Style.space(60)
          readonly property real floor: height - edge.strokeWidth / 2

          ShapePath {
            id: edge
            fillColor: Commons.Color.popups.background
            strokeColor: Commons.Color.popups.border
            strokeWidth: Math.max(1, Style.space(2))

            PathCubic {
              x: outline.slope; y: outline.floor
              control1X: outline.slope / 2; control1Y: 0
              control2X: outline.slope / 2; control2Y: outline.floor
            }
            PathLine { x: outline.width - outline.slope; y: outline.floor }
            PathCubic {
              x: outline.width; y: 0
              control1X: outline.width - outline.slope / 2; control1Y: outline.floor
              control2X: outline.width - outline.slope / 2; control2Y: 0
            }
          }
        }

        ClippingRectangle {
          id: art
          anchors.left: parent.left
          anchors.leftMargin: Style.space(20)
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(76)
          height: width
          radius: width / 2
          color: Util.alpha(Commons.Color.accent, 0.2)

          Text {
            anchors.centerIn: parent
            visible: cover.status !== Image.Ready
            textFormat: Text.PlainText
            text: "󰝚"
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.displayLarge
          }

          SizedImage {
            id: cover
            anchors.fill: parent
            crop: true
            cache: false
            url: root.player?.trackArtUrl ?? ""
          }
        }

        Column {
          anchors.left: art.right
          anchors.right: parent.right
          anchors.leftMargin: Style.space(14)
          anchors.rightMargin: Style.space(26)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(4)

          Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Style.space(16)

            PanelActionButton {
              iconText: "󰒮"
              foreground: Commons.Color.popups.text
              fontSize: Style.font.iconLarge
              enabled: root.player?.canGoPrevious ?? false
              onClicked: root.player.previous()
            }
            PanelActionButton {
              iconText: root.player?.isPlaying ? "󰏤" : "󰐊"
              foreground: Commons.Color.popups.text
              fontSize: Style.font.iconLarge
              enabled: root.player?.canTogglePlaying ?? false
              onClicked: root.player.togglePlaying()
            }
            PanelActionButton {
              iconText: "󰒭"
              foreground: Commons.Color.popups.text
              fontSize: Style.font.iconLarge
              enabled: root.player?.canGoNext ?? false
              onClicked: root.player.next()
            }
          }

          PanelSlider {
            id: timeline
            width: parent.width
            // PanelSlider takes its knob ring color from a bar; its own line is
            // hidden and drawn below as a wave up to the knob and a thin rail after.
            bar: QtObject {
              property color foreground: Commons.Color.popups.text
              property color background: Commons.Color.accent
            }
            trackColor: "transparent"
            fillColor: "transparent"
            knobColor: Commons.Color.accent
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
              color: Util.alpha(Commons.Color.popups.text, 0.35)
            }

            Shape {
              id: wave
              anchors.fill: parent
              preferredRendererType: Shape.CurveRenderer
              property real phase: 0

              NumberAnimation on phase {
                running: notch.open && (root.player?.isPlaying ?? false) && !Style.reduceMotion
                from: 0
                to: -2 * Math.PI
                duration: 1200
                loops: Animation.Infinite
              }

              ShapePath {
                strokeColor: Commons.Color.accent
                strokeWidth: Style.space(4)
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin

                PathPolyline {
                  path: {
                    const points = []
                    const at = x => Qt.point(x, wave.height / 2
                      + Style.space(3) * Math.sin((x - timeline.startX) / Style.space(20) * 2 * Math.PI + wave.phase))
                    for (let x = timeline.startX; x < timeline.knobX; x += 2) points.push(at(x))
                    points.push(at(timeline.knobX))
                    return points
                  }
                }
              }
            }
          }
        }

        // MPRIS never announces position, so re-read it, only while it can be seen.
        Timer {
          interval: 1000
          repeat: true
          triggeredOnStart: true
          running: notch.open && root.player !== null
          onTriggered: root.player.positionChanged()
        }
      }
    }
  }
}
