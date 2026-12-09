// Statuses this member has watched on this device in this visit, so the feed
// strip can turn rings grey the moment the viewer closes, before (and as well
// as) the server's own record, including on Turbo's cached copy of the feed.
const KEY = "brethreign:statuses-seen"
const MAX = 400

export function seenIds() {
  try { return new Set(JSON.parse(sessionStorage.getItem(KEY) || "[]").map(Number)) } catch (_) { return new Set() }
}

export function markSeen(ids) {
  try {
    const all = seenIds()
    ids.forEach(id => all.add(Number(id)))
    sessionStorage.setItem(KEY, JSON.stringify([ ...all ].slice(-MAX)))
  } catch (_) { /* private mode: the server's record still catches up on the next load */ }
}
