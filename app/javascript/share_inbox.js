// "Share to Brethreign": what another app shared (photos, text, a link) is held
// by the phone app until the member posts it. The page reads it through the
// app's bridge, so the photos upload once, with the breath or status itself.
//
//   Android: window.BrethreignShareInbox (pending, file, clear), synchronous.
//   iPhone:  window.webkit.messageHandlers.brethreignShareInbox, which answers
//            with a promise.
// pending() gives { text, files: [{ name, type, size }] } or null.

const android = () => window.BrethreignShareInbox
const iphone = () => window.webkit?.messageHandlers?.brethreignShareInbox

export function available() {
  return Boolean(android() || iphone())
}

async function call(action, index = 0) {
  const bridge = android()
  if (bridge) {
    if (action === "pending") return bridge.pending()
    if (action === "file") return bridge.file(index)
    return bridge.clear()
  }
  const handler = iphone()
  return handler ? handler.postMessage({ action, index }) : null
}

export async function pending() {
  try {
    const share = JSON.parse((await call("pending")) || "null")
    if (!share) return null
    share.files = Array.isArray(share.files) ? share.files : []
    share.text = String(share.text || "")
    return share.files.length || share.text.trim() ? share : null
  } catch {
    return null
  }
}

// The shared file at [index] as a File, ready for a file input.
export async function file(index, meta) {
  const base64 = await call("file", index)
  if (!base64) return null
  const binary = atob(base64)
  const bytes = new Uint8Array(binary.length)
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i)
  return new File([bytes], meta.name || `shared-${index + 1}`, { type: meta.type || "application/octet-stream" })
}

export async function files(share, limit) {
  const list = []
  for (const [index, meta] of share.files.slice(0, limit).entries()) {
    const shared = await file(index, meta).catch(() => null)
    if (shared) list.push(shared)
  }
  return list
}

export async function clear() {
  try { await call("clear") } catch { /* nothing to clear */ }
}
