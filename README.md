# Music Notch

A now-playing notch for the [Omarchy](https://omarchy.org) shell (Quickshell). It hangs from the top of the screen like a drop of liquid, and its rim is the visualizer.

![The notch opening and rippling to music, skipping tracks, turning to glass, pausing and closing](preview.gif)

- Rests as a small bead on the screen edge. Hover over it and the drop falls, spreads, and the cover rolls in as a record.
- Takes its colors from the cover, and fades to the next one's when the track changes.
- When a browser sends no cover for a YouTube video, its thumbnail is fetched from `i.ytimg.com`.
- Loads covers only from local files, inline images and the image servers of Spotify, YouTube, Tidal, Apple Music, Deezer and SoundCloud; [others can be allowed](#covers-from-other-servers). They must be PNG or JPEG, up to 10 MB and 4096x4096 pixels, and redirects are not followed.
- Glass mode: right-click the notch to make it see-through, with light on its edges.
- Previous, play/pause, next, and a timeline you can drag or scroll to seek.
- Reacts to its buttons: skipping makes the liquid slosh and flicks the record, pausing and playing make it bounce.
- Pausing lets everything wind down instead of cutting out.
- Works with any player that supports MPRIS, such as Spotify or a browser.
  mpv needs the `mpv-mpris` package for this; restart mpv after installing it.

## Install

```bash
omarchy plugin add https://github.com/Shishir-Kc/omarchy-music-notch.git --enable
```

## Update

```bash
omarchy plugin update x64_x86.music-notch
omarchy restart shell
```

## Remove

```bash
omarchy plugin remove x64_x86.music-notch
```

Then delete the shortcut and any blur lines below from your Hyprland config, if you added them. The plugin never writes to those files itself.

## Requirements

- Omarchy 4.6 or later; tested on 4.6.3 with Qt 6.12.
- `bash`, `parec` (from `libpulse`), and `od` and `stdbuf` (from `coreutils`) for the visualizer; `curl` and `timeout` (from `coreutils`) for covers. A standard Omarchy install should already have them.

## Shortcut

Hovering opens the notch; a key can too. In `~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + ALT + M", "Music notch", "omarchy-shell x64_x86.music-notch toggle")
```

## Glass mode

Right-click the notch, or run `omarchy-shell x64_x86.music-notch toggleGlass`. The choice is kept in `~/.config/omarchy/shell.json`.

What is behind it is frosted by Hyprland. Omarchy leaves blur off, so the notch turns it on for itself alone while glass mode is on, in the running Hyprland only: your config files are not touched.

If you already have blur on, its look is kept. To choose your own, set it in `~/.config/hypr/hyprland.lua`; the second line keeps it off your windows:

```lua
hl.config({ decoration = { blur = { enabled = true, size = 6, passes = 3 } } })
o.window(".*", { no_blur = true })
```

## Covers from other servers

Covers from servers the notch does not know are refused, as any player could otherwise send the shell to devices on your network. The known ones are `COVER_SERVERS` in `notch/Model.js`. To allow another, such as your own Jellyfin or Navidrome, add it to the notch's entry under `plugins` in `~/.config/omarchy/shell.json`, with the port and no slash at the end:

```json
{ "id": "x64_x86.music-notch", "coverServers": ["http://192.168.1.10:8096"] }
```

Keep any other settings already in the entry. Over `http`, others on the network can see or swap the covers.

## Memory

Private memory added to a running Omarchy shell, on one 1920x1080 screen:

| | Notch | Audio helpers while playing | Total |
|---|---|---|---|
| Closed | 5.7 MB | 0.8 MB | about 6.5 MB |
| Open | 8.1 to 9.8 MB | 0.8 MB | about 10 MB |

Each extra screen adds another window. The first launch after installing uses several MB more, until the graphics driver's compiled shaders are cached; restart the shell once to get it back.

## Development

- `Service.qml` is the notch, `notch/Model.js` the audio analysis and color picking, `notch/CoverFetch.qml` the cover download, `notch/shaders/` the drawing.
- Test: `node notch/model.test.js`
- After editing a `.frag`, run `notch/shaders/build.sh` (needs `qt6-shadertools` 6.12.1, the version it pins).
- To check that the bundled `.qsb` files come from the `.frag` sources, run `notch/shaders/build.sh && git diff --exit-code notch/shaders/*.qsb` on a clean checkout. [GitHub does the same](https://github.com/Shishir-Kc/omarchy-music-notch/actions/workflows/shaders.yml) on every push.
- The shell caches QML, so run `omarchy-restart-shell` to see an edit.

## License

[MIT](LICENSE)
