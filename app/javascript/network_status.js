// Weak and dropped connections. Most members are on mobile data, where a
// request can stall for a minute or fail outright. Before this, a send that
// failed did nothing visible (the button just came back) and a slow one gave
// no sign of life, so people tapped again, or gave up thinking it hung.
//
// - A form that fails to send (breath, comment, message…): "Couldn't send.
//   What you wrote is still here", with Try again. Turbo leaves the form as it
//   was, so nothing typed is lost.
// - A part of a page that fails to load (more breaths, a panel): Try again
//   reloads just that part. Those loads also stop waiting after 30s instead of
//   hanging on a dead connection.
// - Anything taking more than 6s: "Slow connection… still trying".
// - Going offline / back online: a small notice.
// Whole-page visits are left alone: the browser reloads on failure and the
// iPhone/Android apps show their own Retry screen.
const SLOW_AFTER_MS = 6000
const FRAME_TIMEOUT_MS = 30000

let toast
let hideTimer
const slowTimers = new Map()

function ensureToast() {
  if (toast?.isConnected) return toast
  toast = document.createElement("div")
  toast.className = "fc-net-toast"
  toast.setAttribute("role", "status")
  toast.setAttribute("aria-live", "polite")
  toast.hidden = true
  document.body.appendChild(toast)
  return toast
}

function show(text, { kind = "info", retry = null, ms = 0 } = {}) {
  const el = ensureToast()
  clearTimeout(hideTimer)
  el.replaceChildren()
  el.dataset.kind = kind
  const label = document.createElement("span")
  label.className = "fc-net-toast-text"
  label.textContent = text
  el.append(label)
  if (retry) {
    const button = document.createElement("button")
    button.type = "button"
    button.className = "fc-net-toast-retry"
    button.textContent = "Try again"
    button.addEventListener("click", () => { hide(); retry() }, { once: true })
    el.append(button)
  }
  const close = document.createElement("button")
  close.type = "button"
  close.className = "fc-net-toast-close"
  close.setAttribute("aria-label", "Dismiss")
  close.textContent = "×"
  close.addEventListener("click", hide, { once: true })
  el.append(close)
  el.hidden = false
  if (ms) hideTimer = setTimeout(hide, ms)
}

function hide() {
  clearTimeout(hideTimer)
  if (toast) toast.hidden = true
}

const isPrefetch = (request) => request?.headers?.["X-Sec-Purpose"] === "prefetch"
const isFrame = (target) => target?.tagName === "TURBO-FRAME"
const isForm = (target) => target?.tagName === "FORM"

function clearSlow(target) {
  clearTimeout(slowTimers.get(target))
  slowTimers.delete(target)
  if (toast?.dataset.kind === "slow") hide()
}

document.addEventListener("turbo:before-fetch-request", (event) => {
  const { fetchOptions } = event.detail
  const target = event.target
  if (fetchOptions?.headers?.["X-Sec-Purpose"] === "prefetch") return

  // A frame load on a dead connection would otherwise wait for minutes.
  // GET only: a slow photo upload must never be cut off.
  const method = (fetchOptions?.method || "GET").toUpperCase()
  if (isFrame(target) && method === "GET" && AbortSignal.timeout && AbortSignal.any && fetchOptions.signal) {
    fetchOptions.signal = AbortSignal.any([ fetchOptions.signal, AbortSignal.timeout(FRAME_TIMEOUT_MS) ])
  }

  if (isForm(target) || isFrame(target) || target === document.documentElement) {
    clearTimeout(slowTimers.get(target))
    slowTimers.set(target, setTimeout(() => {
      show("Slow connection… still trying", { kind: "slow" })
    }, SLOW_AFTER_MS))
  }
})

document.addEventListener("turbo:before-fetch-response", (event) => clearSlow(event.target))

document.addEventListener("turbo:fetch-request-error", (event) => {
  const target = event.target
  clearSlow(target)
  if (isPrefetch(event.detail?.request)) return

  if (isForm(target)) {
    const form = target
    show("Couldn't send: check your connection. What you wrote is still here.", {
      kind: "error",
      retry: () => { if (form.isConnected) form.requestSubmit() }
    })
  } else if (isFrame(target)) {
    const frame = target
    show("Couldn't load this part: check your connection.", {
      kind: "error",
      retry: () => { if (frame.isConnected) frame.reload() }
    })
  }
})

document.addEventListener("turbo:load", () => {
  slowTimers.forEach((timer) => clearTimeout(timer))
  slowTimers.clear()
  if (toast?.dataset.kind === "slow") hide()
  if (navigator.onLine === false) show("You're offline. We'll keep what you write.", { kind: "offline" })
})

window.addEventListener("offline", () => show("You're offline. We'll keep what you write.", { kind: "offline" }))
window.addEventListener("online", () => {
  if (toast && !toast.hidden && toast.dataset.kind === "offline") show("Back online", { kind: "ok", ms: 2500 })
})
