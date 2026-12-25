// Heavy libraries load on demand instead of with every page (they were over half
// of the JavaScript). Each loader runs once; later calls reuse the same promise.
const once = (load) => { let promise; return () => (promise ||= load()) }

export const loadEditor = once(() => import("trix").then(() => import("@rails/actiontext")))
export const loadEmojiPicker = once(() => import("emoji-picker-element"))
// Must match ReactionsHelper::EMOJI_DATA_PATH.
export const EMOJI_DATA_URL = "/emoji-picker/en-1.9.0.json"
// The emoji list, saved into the browser's IndexedDB once (and checked for
// updates later), so a picker has its emoji the moment it opens. On a first
// visit this download was most of the wait before the picker showed anything.
// The connection is left open: pickers share it, and closing it would reset
// theirs.
export const warmEmojiData = once(() => loadEmojiPicker().then(({ Database }) => (
  new Database({ dataSource: EMOJI_DATA_URL }).ready().catch(() => {})
)))

// Pickers arrive as <template data-emoji-picker-template> (see
// ReactionsHelper#lazy_emoji_picker) so a page full of breaths or messages
// doesn't build dozens of pickers it never opens. The first time one is
// opened, swap its template for the real <emoji-picker> and return it.
export function materializeEmojiPicker(container) {
  if (!container) return null
  const template = container.querySelector("template[data-emoji-picker-template]")
  if (template) template.replaceWith(template.content.cloneNode(true))
  warmEmojiData()
  return container.querySelector("emoji-picker")
}
export const loadTribute = once(() => import("tributejs").then((m) => m.default))
export const loadChess = once(() => import("chess.js").then((m) => m.Chess))
// The GIF picker panel. Unlike the others it may be retried after a failed load (flaky phone data).
let gifPanel
export const loadGifPanel = () => (gifPanel ||= import("./helpers/gif_panel").catch((error) => { gifPanel = null; throw error }))

const whenIdle = (fn) => (window.requestIdleCallback ? window.requestIdleCallback(fn, { timeout: 2500 }) : setTimeout(fn, 1200))

// Editors you can see right away (e.g. the new-post page) load now; ones hidden in
// the composer or reply boxes load quietly once the page is idle.
// The cheap check comes first: offsetParent makes the browser lay out the whole
// new page right in the middle of showing it, so it's only asked of editors
// outside a closed pop-up. The composer pop-up is built on first open (its
// <template>), but its editor code still loads while the page is idle.
function preload() {
  const editors = [...document.querySelectorAll("trix-editor")]
  if (editors.some((e) => !e.closest("dialog:not([open])") && e.offsetParent !== null)) loadEditor()
  else if (editors.length || document.querySelector("template[data-composer-modal-target='template']")) whenIdle(loadEditor)

  // Chats only: the emoji code and list load once while the page is idle
  // (once per app session), so the composer's picker fills at once when it's
  // built: on the first touch of its button (emoji-picker#prepare), not on
  // every chat visit, where a hidden picker cost a render and a data check.
  // Elsewhere (the feed, a breath) a picker loads its emoji when first opened.
  if (document.querySelector("template[data-emoji-picker-template][data-emoji-picker-prebuild]")) {
    whenIdle(warmEmojiData)
  }
}

document.addEventListener("turbo:load", preload)

// Breaths and comments take photos only: any other file dropped or pasted into
// the editor is refused before it uploads (the server refuses it too).
const EDITOR_IMAGE_TYPES = ["image/jpeg", "image/png", "image/gif", "image/webp"]
const EDITOR_MAX_BYTES = 10 * 1024 * 1024
document.addEventListener("trix-file-accept", (event) => {
  const file = event.file
  if (!file || !EDITOR_IMAGE_TYPES.includes(file.type) || file.size > EDITOR_MAX_BYTES) event.preventDefault()
})
