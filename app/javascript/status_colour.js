// The average colour of a picture, from its tiny blurred preview (a data: URI,
// so no network and no cross-origin trouble), for a soft backdrop behind
// photos. No part of the picture itself is shown behind it, so nothing in a
// card image (titles, verses) can show through and look like a second card.
const cache = new Map()

export function averageColour(src) {
  if (!src) return Promise.resolve(null)
  if (cache.has(src)) return cache.get(src)
  const job = new Promise((resolve) => {
    const img = new Image()
    img.onload = () => {
      try {
        const canvas = document.createElement("canvas")
        canvas.width = canvas.height = 8
        const ctx = canvas.getContext("2d", { willReadFrequently: true })
        ctx.drawImage(img, 0, 0, 8, 8)
        const data = ctx.getImageData(0, 0, 8, 8).data
        let r = 0, g = 0, b = 0, n = 0
        for (let i = 0; i < data.length; i += 4) { r += data[i]; g += data[i + 1]; b += data[i + 2]; n++ }
        resolve([ Math.round(r / n), Math.round(g / n), Math.round(b / n) ])
      } catch (_) { resolve(null) }
    }
    img.onerror = () => resolve(null)
    img.src = src
  })
  cache.set(src, job)
  return job
}

// A radial glow of the colour, deepening to near-black at the edges.
export function backdropFor([ r, g, b ]) {
  const mix = (k) => `rgb(${Math.round(r * k)}, ${Math.round(g * k)}, ${Math.round(b * k)})`
  return `radial-gradient(120% 80% at 50% 38%, ${mix(0.85)} 0%, ${mix(0.45)} 45%, ${mix(0.18)} 75%, #050b08 100%)`
}
