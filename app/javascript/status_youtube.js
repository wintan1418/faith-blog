// YouTube's official IFrame Player API, loaded once and only when a song
// status is shown. Players use the privacy-enhanced youtube-nocookie.com host.
// (Tests put a fake window.YT in place first; then nothing is loaded.)
let ready

export function loadYouTube(timeout = 8000) {
  if (window.YT?.Player) return Promise.resolve(window.YT)
  if (ready) return ready
  ready = new Promise((resolve, reject) => {
    const timer = setTimeout(() => { ready = null; reject(new Error("YouTube didn't load")) }, timeout)
    const previous = window.onYouTubeIframeAPIReady
    window.onYouTubeIframeAPIReady = () => {
      clearTimeout(timer)
      previous?.()
      resolve(window.YT)
    }
    const script = document.createElement("script")
    script.src = "https://www.youtube.com/iframe_api"
    script.async = true
    script.onerror = () => { clearTimeout(timer); ready = null; reject(new Error("YouTube didn't load")) }
    document.head.append(script)
  })
  return ready
}

// Remembered for this visit: once someone taps for sound, songs keep playing with it.
const KEY = "brethreign:status-sound"
export const soundWanted = () => { try { return sessionStorage.getItem(KEY) === "on" } catch (_) { return false } }
export const rememberSound = (on) => { try { sessionStorage.setItem(KEY, on ? "on" : "off") } catch (_) { /* private mode */ } }
