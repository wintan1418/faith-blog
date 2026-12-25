import { Controller } from "@hotwired/stimulus"

// Segmented feed tabs with a gliding pill: a "thumb" element sits behind the
// active tab and slides to whichever tab is tapped, instead of the highlight
// just teleporting. The tabs live inside the feed_stream turbo-frame, so on
// every frame swap this controller reconnects and snaps the thumb (no
// animation) to the freshly-rendered active tab.
export default class extends Controller {
  connect() {
    this.thumb = document.createElement("span")
    this.thumb.className = "fc-tab-thumb"
    this.thumb.setAttribute("aria-hidden", "true")
    this.element.prepend(this.thumb)
    this.element.classList.add("has-thumb")

    // The tabs stay under the top bar while scrolling: tell the CSS how tall
    // the bar is here (the website's bar; the apps have none of ours). Measured
    // with the thumb below, after the new page is in: measuring during connect
    // made the browser lay out the whole page mid-render, on every visit.
    this.onResize = () => { this.place(this.activeTab(), false); this.setTopOffset() }
    window.addEventListener("resize", this.onResize)
    // A soft fade on whichever edge has more tabs to scroll to.
    this.onScroll = () => this.markEdges()
    this.element.addEventListener("scroll", this.onScroll, { passive: true })

    // Fonts shifting widths after first paint would leave the thumb misplaced.
    requestAnimationFrame(() => {
      this.setTopOffset()
      this.place(this.activeTab(), false)
      this.markEdges()
      // On a narrow screen the row scrolls: keep the open tab in view.
      const tab = this.activeTab()
      if (tab && this.element.scrollWidth > this.element.clientWidth) {
        this.element.scrollLeft = Math.max(0, tab.offsetLeft - (this.element.clientWidth - tab.offsetWidth) / 2)
      }
    })
  }

  disconnect() {
    window.removeEventListener("resize", this.onResize)
    this.element.removeEventListener("scroll", this.onScroll)
    this.thumb?.remove()
    this.element.classList.remove("has-thumb")
  }

  markEdges() {
    const el = this.element
    const more = el.scrollWidth - el.clientWidth
    el.classList.toggle("more-right", more > 4 && el.scrollLeft < more - 4)
    el.classList.toggle("more-left", more > 4 && el.scrollLeft > 4)
  }

  setTopOffset() {
    const bar = document.querySelector("nav.fc-topbar")
    const pinned = bar && [ "sticky", "fixed" ].includes(getComputedStyle(bar).position)
    const height = pinned ? bar.getBoundingClientRect().bottom - Math.min(0, bar.getBoundingClientRect().top) : 0
    const value = `${Math.round(height)}px`
    // Unchanged (every visit after the first): setting it again would make the
    // browser restyle the whole page.
    const root = document.documentElement.style
    if (root.getPropertyValue("--eg-tabs-top") !== value) root.setProperty("--eg-tabs-top", value)
  }

  activeTab() {
    return this.element.querySelector(".fc-tab.is-active")
  }

  // Fired on tab click — highlight moves instantly while the frame loads.
  move(event) {
    const tab = event.currentTarget
    this.element.querySelectorAll(".fc-tab").forEach(t => t.classList.toggle("is-active", t === tab))
    this.place(tab, true)
  }

  place(tab, animate) {
    if (!tab) { this.thumb.style.opacity = "0"; return }
    const tabRect = tab.getBoundingClientRect()
    const barRect = this.element.getBoundingClientRect()
    if (tabRect.width === 0) return

    if (!animate) this.thumb.style.transition = "none"
    this.thumb.style.opacity = "1"
    this.thumb.style.width = `${tabRect.width}px`
    this.thumb.style.transform = `translateX(${tabRect.left - barRect.left + this.element.scrollLeft}px)`
    if (!animate) requestAnimationFrame(() => { this.thumb.style.transition = "" })
  }
}
