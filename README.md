# Music Notch

A now-playing notch for the [Omarchy](https://omarchy.org) shell (Quickshell). It hangs from the top of the screen like a drop of liquid, and its rim is the visualizer.

![The notch opening, rippling to music, and settling on pause](preview.gif)

- Rests as a small bead on the screen edge. Hover over it and the drop falls, spreads, and the cover rolls in as a record.
- Takes its colors from the cover, and fades to the next one's when the track changes.
- When a browser sends no cover for a YouTube video, its thumbnail is fetched from `i.ytimg.com`.
- Previous, play/pause, next, and a timeline you can drag or scroll to seek.
- Reacts to its buttons: skipping makes the liquid slosh and flicks the record, pausing and playing make it bounce.
- Pausing lets everything wind down instead of cutting out.
- Works with any player that supports MPRIS, such as Spotify or a browser.

## Install

```bash
omarchy plugin add https://github.com/Shishir-Kc/omarchy-music-notch.git --enable
```

It needs `parec` (from `libpulse`), `od` and `stdbuf` (from `coreutils`) for the visualizer. A standard Omarchy install should already have them.

## Shortcut

Hovering opens the notch; a key can too. In `~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + ALT + M", "Music notch", "omarchy-shell x64_x86.music-notch toggle")
```

## Memory

Private memory added to a running Omarchy shell, on one 1920x1080 screen:

| | Notch | Audio helpers while playing | Total |
|---|---|---|---|
| Closed | 5.7 MB | 0.8 MB | about 6.5 MB |
| Open | 8.1 to 9.8 MB | 0.8 MB | about 10 MB |

Each extra screen adds another window. The first launch after installing uses several MB more, until the graphics driver's compiled shaders are cached; restart the shell once to get it back.

## Development

- `notch/Service.qml` is the notch, `notch/Model.js` the audio analysis and color picking, `notch/shaders/` the drawing.
- Test: `node notch/model.test.js`
- After editing a `.frag`, run `notch/shaders/build.sh` (needs `qt6-shadertools`).
- The shell caches QML, so run `omarchy-restart-shell` to see an edit.

## License

[MIT](LICENSE)
