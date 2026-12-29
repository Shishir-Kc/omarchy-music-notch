function formatTime(seconds) {
  const s = Math.max(0, Math.floor(seconds || 0))
  const two = n => String(n).padStart(2, "0")
  const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60
  return h ? h + ":" + two(m) + ":" + two(s % 60) : m + ":" + two(s % 60)
}

// A plugin's settings from the text of shell.json.
function settings(text, id) {
  try {
    return JSON.parse(text).plugins.find(plugin => plugin.id === id) ?? {}
  } catch (error) {
    return {}
  }
}

// The thumbnail of a YouTube page, or "" for any other address.
function youtubeThumbnail(url) {
  const id = /^https?:\/\/(?:(?:www|m|music)\.)?(?:youtube\.com\/(?:watch\?(?:[^#]*&)?v=|shorts\/|live\/)|youtu\.be\/)([\w-]{11})(?![\w-])/.exec(url)
  return id ? "https://i.ytimg.com/vi/" + id[1] + "/mqdefault.jpg" : ""
}

const MAX_COVER = 10 * 1024 * 1024   // bytes
const MAX_PIXELS = 4096 * 4096

// Where music services keep their covers. A fixed list, so that a cover's address cannot pick a host
// that resolves into the local network.
const COVER_SERVERS = [
  "https://i.scdn.co", "https://mosaic.scdn.co", "https://image-cdn-ak.spotifycdn.com", "https://image-cdn-fa.spotifycdn.com",
  "https://i.ytimg.com", "https://lh3.googleusercontent.com", "https://resources.tidal.com", "https://is1-ssl.mzstatic.com",
  "https://cdn-images.dzcdn.net", "https://e-cdns-images.dzcdn.net", "https://i1.sndcdn.com"
]

// Where to read a cover from: { base64 } for an inline image, { address } for a local file, one of
// COVER_SERVERS or one of the user's own `servers`, or null for anything else.
function coverSource(url, servers) {
  const inline = /^data:image\/[^,]*;base64,/i.exec(url)
  if (inline) return url.length <= MAX_COVER ? { base64: url.slice(inline[0].length) } : null
  const server = /^https?:\/\/[^\/]+(?=\/)/.exec(url)?.[0]
  if (!url.startsWith("file:///") && !COVER_SERVERS.includes(server) && !servers.includes(server)) return null
  // Some players leave spaces and accents as they are, which curl refuses.
  return { address: url.replace(/[^!-~]+/g, encodeURIComponent) }
}

// Whether a file's bytes are a PNG or JPEG of a size fit to decode, going by its header alone.
function drawable(bytes) {
  const pair = at => bytes[at] * 256 + bytes[at + 1]
  const fits = (width, height) => width > 0 && height > 0 && width * height <= MAX_PIXELS
  if ([137, 80, 78, 71, 13, 10, 26, 10].every((byte, i) => bytes[i] === byte))
    return fits(pair(16) * 65536 + pair(18), pair(20) * 65536 + pair(22))
  if (pair(0) !== 0xffd8) return false
  // Step over a JPEG's segments to the one with its size.
  for (let at = 2; bytes[at] === 0xff; at += 2 + pair(at + 2)) {
    const marker = bytes[at + 1]
    if (marker >= 0xc0 && marker <= 0xcf && ![0xc4, 0xc8, 0xcc].includes(marker)) return fits(pair(at + 7), pair(at + 5))
    // Only tables, application data and comments may come before it, and all of them have a length.
    if (marker !== 0xc4 && marker < 0xdb || marker === 0xff) return false
  }
  return false
}

// The most prominent vivid hue among `colors` as { h, s }, or null when they are all close to grey.
function vividHue(colors) {
  let best = null, most = 0.12
  for (const c of colors) {
    const chroma = Math.max(c.r, c.g, c.b) - Math.min(c.r, c.g, c.b)
    if (chroma > most) { most = chroma; best = c }
  }
  return best && { h: hue(best.r, best.g, best.b), s: most / Math.max(best.r, best.g, best.b) }
}

function hue(r, g, b) {
  const max = Math.max(r, g, b), c = max - Math.min(r, g, b)
  if (c === 0) return 0
  const h = max === r ? (g - b) / c : max === g ? 2 + (b - r) / c : 4 + (r - g) / c
  return (h / 6 + 1) % 1
}

const RATE = 12000   // samples a second
const HOP = 192      // samples a line
const SIZE = 512     // samples analyzed at a time
const BANDS = 16

function createSpectrum() {
  return {
    samples: new Float32Array(SIZE),
    window: Float32Array.from({ length: SIZE }, (_, i) => 0.5 - 0.5 * Math.cos(2 * Math.PI * i / SIZE)),
    cos: Float32Array.from({ length: SIZE / 2 }, (_, i) => Math.cos(2 * Math.PI * i / SIZE)),
    sin: Float32Array.from({ length: SIZE / 2 }, (_, i) => -Math.sin(2 * Math.PI * i / SIZE)),
    re: new Float32Array(SIZE),
    im: new Float32Array(SIZE),
    // First FFT bin of each band, spaced evenly to the ear from 45 Hz to 5.5 kHz.
    edges: Array.from({ length: BANDS + 1 }, (_, i) => 45 * Math.pow(5500 / 45, i / BANDS) * SIZE / RATE),
    loudest: 0
  }
}

// Appends a line of whitespace-separated 16-bit samples.
function feed(spectrum, line) {
  const values = line.trim().split(/\s+/)
  if (values.length > SIZE) return
  spectrum.samples.copyWithin(0, values.length)
  for (let i = 0; i < values.length; i++)
    spectrum.samples[SIZE - values.length + i] = Number(values[i]) / 32768 || 0
}

// The level of each band from 0 to 1, relative to how loud the music has been lately.
function levels(spectrum) {
  const { samples, window, cos, sin, re, im, edges } = spectrum
  for (let i = 0, j = 0; i < SIZE; i++) {
    re[j] = samples[i] * window[i]
    im[i] = 0
    // Next index in bit-reversed order.
    let bit = SIZE >> 1
    while (j & bit) { j ^= bit; bit >>= 1 }
    j |= bit
  }
  for (let half = 1; half < SIZE; half *= 2) {
    const stride = SIZE / 2 / half
    for (let start = 0; start < SIZE; start += 2 * half)
      for (let k = 0; k < half; k++) {
        const a = start + k, b = a + half, c = cos[k * stride], s = sin[k * stride]
        const x = re[b] * c - im[b] * s, y = re[b] * s + im[b] * c
        re[b] = re[a] - x; im[b] = im[a] - y
        re[a] += x; im[a] += y
      }
  }

  const bands = []
  for (let band = 0; band < BANDS; band++) {
    let peak = 0
    const first = Math.max(1, Math.floor(edges[band])), last = Math.max(first, Math.ceil(edges[band + 1]) - 1)
    for (let i = first; i <= last; i++) peak = Math.max(peak, Math.hypot(re[i], im[i]))
    // Music carries far less energy up high; lift it to be seen.
    bands.push(peak * Math.sqrt(first))
  }
  // The floor keeps faint noise from being blown up to full height.
  spectrum.loudest = Math.max(0.5, spectrum.loudest * 0.997, ...bands)
  return bands.map(v => Math.pow(v / spectrum.loudest, 0.8))
}
