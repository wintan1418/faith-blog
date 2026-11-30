// Handing a finished video to the Brethreign app (Hotwire Native), whose share
// sheet can save it to Photos or send it to WhatsApp, Instagram and the rest.
// The web view can't download a blob: URL, so this is the only way out in the app.

// Bytes per bridge call (a multiple of 3, so every piece is whole base64).
const BRIDGE_CHUNK = 3 * 256 * 1024

export const inApp = () => /Hotwire Native|Turbo Native/.test(navigator.userAgent)
export const nativeVideo = () => !!window.BrethreignNative?.shareVideo

function asBase64(blob) {
  return new Promise((resolve, reject) => {
    const reader = new FileReader()
    reader.onload = () => resolve(String(reader.result).split("base64,").pop())
    reader.onerror = () => reject(reader.error)
    reader.readAsDataURL(blob)
  })
}

// The app's bridge takes strings: in pieces when it can (shareVideoChunk), or as one base64 string.
export async function sendVideoToApp(blob, type, text) {
  const native = window.BrethreignNative
  if (native.shareVideoChunk) {
    for (let i = 0, at = 0; at < blob.size; i++, at += BRIDGE_CHUNK) {
      native.shareVideoChunk(i, await asBase64(blob.slice(at, at + BRIDGE_CHUNK)))
    }
    native.shareVideo("", type, text)
  } else {
    native.shareVideo(await asBase64(blob), type, text)
  }
}
