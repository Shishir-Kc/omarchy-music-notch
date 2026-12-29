// Run: node model.test.js
const assert = require("assert"), fs = require("fs"), vm = require("vm")
const m = vm.createContext({})
vm.runInContext(fs.readFileSync(__dirname + "/Model.js", "utf8"), m)

assert.equal(m.formatTime(0), "0:00")
assert.equal(m.formatTime(65.9), "1:05")
assert.equal(m.formatTime(3725), "1:02:05")
assert.equal(m.formatTime(undefined), "0:00")

const config = '{"plugins":[{"id":"a"},{"id":"b","glass":true}]}'
assert.equal(m.settings(config, "b").glass, true)
for (const [text, id] of [[config, "a"], [config, "c"], ["{}", "b"], ["not json", "b"], ["", "b"]])
  assert.equal(m.settings(text, id).glass, undefined)

const thumb = "https://i.ytimg.com/vi/AXhM9IC5dQU/mqdefault.jpg"
for (const url of ["https://www.youtube.com/watch?v=AXhM9IC5dQU", "https://music.youtube.com/watch?list=x&v=AXhM9IC5dQU&t=5",
  "https://youtu.be/AXhM9IC5dQU?t=3", "https://www.youtube.com/shorts/AXhM9IC5dQU"]) assert.equal(m.youtubeThumbnail(url), thumb)
for (const url of ["", "https://example.com/watch?v=AXhM9IC5dQU", "https://www.youtube.com/watch?v=../../x", "file:///a.mp3"])
  assert.equal(m.youtubeThumbnail(url), "")

for (const url of [thumb, "https://i.scdn.co/image/ab67616d", "file:///tmp/a%20b.png"])
  assert.equal(m.coverSource(url, [""]).address, url)
assert.equal(m.coverSource("file:///Müsic/a b.png", [""]).address, "file:///M%C3%BCsic/a%20b.png")
for (const url of ["data:image/png;base64,AAAA", "DATA:image/svg+xml;charset=x;base64,AAAA"]) assert.equal(m.coverSource(url, [""]).base64, "AAAA")
for (const url of ["", "https://example.com/a.png", "https://i.scdn.co.example.com/a.png", "https://i.scdn.co@example.com/a.png",
  "https://i.scdn.co:8443/a.png", "http://i.scdn.co/a.png", "http://example.com/a.png", "ftp://example.com/a.png", "qrc:/a.png", "/a.png", "file://server/a.png",
  "https://localhost/a.png", "https://127.0.0.1/a.png", "https://[::1]/a.png", "https://2130706433/a.png",
  "https://example.com:8080/a.png", "https://example.com@127.0.0.1/a.png", "data:text/html;base64,AAAA",
  "data:image/png;base64," + "A".repeat(10 * 1024 * 1024)])
  assert.equal(m.coverSource(url, [""]), null, url.slice(0, 80))

const home = "http://192.168.1.10:8096"
assert.equal(m.coverSource(home + "/a b.png", ["", home]).address, home + "/a%20b.png")
for (const url of [home + "0/a.png", home + "@example.com/a.png", home + "?/a.png", home, "https://192.168.1.10:8096/a.png", "http://192.168.1.10/a.png"])
  assert.equal(m.coverSource(url, ["", home]), null, url)

const u16 = n => [n >> 8 & 255, n & 255], u32 = n => [...u16(n / 65536), ...u16(n)]
const png = (w, h) => [137, 80, 78, 71, 13, 10, 26, 10, ...u32(13), 73, 72, 68, 82, ...u32(w), ...u32(h)]
const jpeg = (w, h, sof = 0xc0) => [0xff, 0xd8, 0xff, 0xe1, 0, 4, 1, 2, 0xff, 0xdb, 0, 3, 0, 0xff, sof, 0, 17, 8, ...u16(h), ...u16(w)]
for (const bytes of [png(640, 480), png(4096, 4096), jpeg(640, 480), jpeg(3000, 3000, 0xc2)]) assert.equal(m.drawable(bytes), true)
for (const bytes of [[], png(4097, 4096), png(0, 9), png(2 ** 31, 2 ** 31), png(9, 9).slice(0, 20), jpeg(65535, 65535), jpeg(0, 9), jpeg(9, 9).slice(0, 16),
  [0xff, 0xd8, 0xff, 0x01, ...jpeg(9, 9).slice(2)], [0xff, 0xd8, 0xff, 0xda, 0, 2, ...jpeg(9, 9).slice(2)], [0xff, 0xd8, 0xff, 0xff, ...jpeg(9, 9).slice(3)],
  [...Buffer.from("<svg width='9' height='9'/>")], [...Buffer.from("GIF89a")]])
  assert.equal(m.drawable(bytes), false)

const rgb = (r, g, b) => ({ r, g, b })
assert.equal(m.vividHue([]), null)
assert.equal(m.vividHue([rgb(0.5, 0.5, 0.5), rgb(0, 0, 0)]), null)
const blue = m.vividHue([rgb(0.5, 0.4, 0.4), rgb(0, 0, 1)])
assert.ok(Math.abs(blue.h - 2 / 3) < 0.001 && blue.s === 1)

const line = f => Array.from({ length: 192 }, (_, i) => Math.round(f(i))).join("   ")
const tone = hz => {
  const s = m.createSpectrum()
  for (let n = 0; n < 4; n++) m.feed(s, line(i => 12000 * Math.sin(2 * Math.PI * hz * (n * 192 + i) / 12000)))
  return m.levels(s)
}
const loudestBand = levels => levels.indexOf(Math.max(...levels))
assert.equal(tone(1000).length, 16)
assert.equal(loudestBand(tone(1000)), Math.floor(16 * Math.log(1000 / 45) / Math.log(5500 / 45)))
// The lowest bands are narrower than the analysis can tell apart, so allow a neighbor.
assert.ok(loudestBand(tone(80)) <= 3 && loudestBand(tone(4500)) >= 14)
assert.ok(tone(1000).every(v => v >= 0 && v <= 1))
const quiet = m.createSpectrum()
m.feed(quiet, line(() => 0)); m.feed(quiet, "garbage")
assert.ok(m.levels(quiet).every(v => v === 0))
console.log("ok")
