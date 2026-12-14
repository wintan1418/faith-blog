// Keeps the line you're typing on screen. On phones the keyboard covers the
// bottom of the page without the page knowing, so a box that grows (a long
// comment, a long message) can push the words being typed underneath it.
// After every keystroke: if the typing point sits below what's visible, scroll
// just far enough to bring it back.
const MARGIN = 14

function visibleBottom() {
  const view = window.visualViewport
  return view ? view.offsetTop + view.height : window.innerHeight
}

// Where the typing point is, in screen coordinates.
function caretBottom(field) {
  if (field.matches("textarea, input")) return field.getBoundingClientRect().bottom
  const selection = window.getSelection()
  if (!selection || selection.rangeCount === 0 || !field.contains(selection.anchorNode)) return null
  const range = selection.getRangeAt(0).cloneRange()
  range.collapse(false)
  let rect = range.getClientRects()[0]
  if (!rect) {                                     // an empty line has no rectangle of its own
    const node = selection.anchorNode.nodeType === 1 ? selection.anchorNode : selection.anchorNode.parentElement
    rect = node?.getBoundingClientRect()
  }
  return rect ? rect.bottom : null
}

function scrollableParent(el) {
  for (let node = el.parentElement; node && node !== document.body; node = node.parentElement) {
    const overflow = getComputedStyle(node).overflowY
    if ((overflow === "auto" || overflow === "scroll") && node.scrollHeight > node.clientHeight + 1) return node
  }
  return null
}

function keepInView(field) {
  // The box scrolls inside itself first (a comment box at its tallest).
  if (!field.matches("textarea, input") && field.scrollHeight > field.clientHeight + 1) {
    const bottom = caretBottom(field)
    const edge = field.getBoundingClientRect().bottom
    if (bottom !== null && bottom > edge - 6) field.scrollTop += bottom - edge + MARGIN
  }
  const bottom = caretBottom(field)
  if (bottom === null) return
  const over = bottom + MARGIN - visibleBottom()
  if (over <= 0) return
  const scroller = scrollableParent(field)
  if (scroller) {
    const before = scroller.scrollTop
    scroller.scrollTop += over
    if (scroller.scrollTop !== before) return
  }
  window.scrollBy(0, over)
}

let queued = null
function onType(event) {
  const field = event.target?.closest?.("textarea, trix-editor, [contenteditable='true']")
  if (!field) return
  cancelAnimationFrame(queued)
  queued = requestAnimationFrame(() => keepInView(field))
}

document.addEventListener("input", onType, true)
document.addEventListener("trix-change", onType, true)
// The keyboard sliding up changes what's visible without any typing.
window.visualViewport?.addEventListener("resize", () => {
  const field = document.activeElement?.closest?.("textarea, trix-editor, [contenteditable='true']")
  if (field) keepInView(field)
})

// For boxes that resize themselves as you type: setting the height resets how
// far the box had scrolled, which hid everything typed past its tallest size.
// Call with the scroll position from before the resize.
export function restoreTypingScroll(field, previousTop) {
  const atEnd = field.selectionEnd >= field.value.length - 1
  field.scrollTop = atEnd ? field.scrollHeight : previousTop
}
