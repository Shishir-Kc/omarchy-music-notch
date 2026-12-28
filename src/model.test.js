// Run: node model.test.js
const assert = require("assert"), fs = require("fs"), vm = require("vm")
const m = vm.createContext({})
vm.runInContext(fs.readFileSync(__dirname + "/Model.js", "utf8"), m)

assert.equal(m.formatTime(0), "0:00")
assert.equal(m.formatTime(65.9), "1:05")
assert.equal(m.formatTime(3725), "1:02:05")
assert.equal(m.formatTime(undefined), "0:00")

const px = (...c) => c.flatMap(([r, g, b]) => [r, g, b, 255])
assert.equal(m.vividHue(px([128, 128, 128], [0, 0, 0])), null)
assert.ok(Math.abs(m.vividHue(px([0, 0, 255], [20, 20, 250], [255, 0, 0])).h - 2 / 3) < 0.02)

const flat = m.rim(740, 170, 200, 100, [0, 0, 0], 30, 7, 0)
assert.ok(Math.abs(flat[0].y) < 1e-9 && Math.abs(flat.at(-1).y) < 1e-9)
assert.ok(Math.max(...flat.map(p => p.y)) === 100)
const loud = m.rim(740, 170, 200, 100, [1, 1, 1], 30, 7, 0)
assert.ok(Math.abs(loud[0].y) < 1e-9 && Math.max(...loud.map(p => p.y)) === 130)
const splash = m.rim(740, 170, 200, 100, [0, 0, 0], 30, 7, 0.5)
assert.ok(Math.abs(splash[0].y) < 1e-9 && splash.every(p => p.y <= 107) && splash.some(p => p.y > 101))
console.log("ok")
