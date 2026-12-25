// The browser's top layer (the Popover API): an element shown there paints
// above everything on the page, whatever stacking its ancestors set up.
//
// A chat bubble's menu and reaction pill live inside the bubble, and in the
// app bubbles kept painting over them: the glass blur in dark mode, photos,
// and messages still sliding in each give a bubble its own layer, and a
// z-index can't lift a child out of that (Android, Dec 2026). Lifting the
// open menu into the top layer settles it for good. The element stays where
// it is in the page, so its buttons and styles keep working.
//
// Browsers without popovers keep the old behaviour (a z-index lift).
export function lift(el) {
  if (!el || typeof el.showPopover !== "function") return
  if (!el.hasAttribute("popover")) el.setAttribute("popover", "manual")
  if (!el.matches(":popover-open")) el.showPopover()
}

export function drop(el) {
  if (!el?.hasAttribute?.("popover")) return
  if (el.matches(":popover-open")) el.hidePopover()
  el.removeAttribute("popover")
}
