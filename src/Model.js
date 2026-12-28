function formatTime(seconds) {
  const s = Math.max(0, Math.floor(seconds || 0))
  const two = n => String(n).padStart(2, "0")
  const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60
  return h ? h + ":" + two(m) + ":" + two(s % 60) : m + ":" + two(s % 60)
}

// The cover's most prominent vivid hue as { h, s }, or null when it is close to grey.
// `data` is RGBA bytes.
function vividHue(data) {
  const bins = Array.from({ length: 12 }, () => [0, 0, 0, 0])
  for (let i = 0; i < data.length; i += 4) {
    const r = data[i] / 255, g = data[i + 1] / 255, b = data[i + 2] / 255
    const max = Math.max(r, g, b), chroma = max - Math.min(r, g, b)
    if (chroma < 0.12) continue
    const bin = bins[Math.floor(hue(r, g, b) * 12) % 12]
    bin[0] += r * chroma; bin[1] += g * chroma; bin[2] += b * chroma; bin[3] += chroma
  }
  const best = bins.reduce((a, b) => b[3] > a[3] ? b : a)
  if (best[3] < data.length / 4 * 0.01) return null
  const max = Math.max(best[0], best[1], best[2]), min = Math.min(best[0], best[1], best[2])
  return { h: hue(best[0], best[1], best[2]), s: (max - min) / max }
}

function hue(r, g, b) {
  const max = Math.max(r, g, b), c = max - Math.min(r, g, b)
  if (c === 0) return 0
  const h = max === r ? (g - b) / c : max === g ? 2 + (b - r) / c : 4 + (r - g) / c
  return (h / 6 + 1) % 1
}

// Points of the liquid's lower rim: a bell `depth` deep, flat for `plateau` either side of the
// middle and easing to the screen edge over `slope`, pushed down by the spectrum with the bass
// in the middle. `splash` runs from 1 to 0 as rings `ripple` high travel outwards and die down;
// the hypot rounds them off in the middle.
function rim(width, plateau, slope, depth, bars, gain, ripple, splash) {
  const points = [], mid = width / 2, reach = plateau + slope
  const steps = Math.ceil(reach / 3)
  for (let i = 0; i <= steps; i++) {
    const x = mid - reach + 2 * reach * i / steps
    const d = Math.abs(x - mid)
    const bell = d <= plateau ? 1 : (1 + Math.cos(Math.PI * (d - plateau) / slope)) / 2
    const at = d / reach * (bars.length - 1)
    const low = Math.floor(at), high = Math.min(low + 1, bars.length - 1)
    const mix = (1 - Math.cos(Math.PI * (at - low))) / 2
    const level = bars[low] * (1 - mix) + bars[high] * mix
    points.push({ x: x, y: bell * (depth + gain * level + ripple * splash * Math.sin(Math.hypot(d, 40) / 26 - (1 - splash) * 14)) })
  }
  return points
}
