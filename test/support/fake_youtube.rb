# frozen_string_literal: true

# A recording stand-in for YouTube's IFrame Player API, injected before each
# page loads in system tests (Page.addScriptToEvaluateOnNewDocument), so song
# statuses can be tested without the network. window.__yt has the calls,
# the player options and fire(event, data) to trigger onReady/onError/etc.
module FakeYouTube
  SCRIPT = <<~JS
    (() => {
      const log = (window.__yt = { calls: [], players: [], options: null })
      class Player {
        constructor(id, options) {
          log.options = options
          this.options = options
          const holder = document.getElementById(id)
          const frame = document.createElement("div")
          frame.className = "fake-yt"
          frame.style.cssText = "width:100%;height:100%;background:linear-gradient(135deg,#c4302b,#282828);"
          holder?.replaceWith(frame)
          this.frame = frame
          log.players.push(this)
          setTimeout(() => options.events?.onReady?.({ target: this }), 30)
        }
        playVideo() { log.calls.push("play") }
        pauseVideo() { log.calls.push("pause") }
        stopVideo() { log.calls.push("stop") }
        mute() { log.calls.push("mute") }
        unMute() { log.calls.push("unmute") }
        setVolume(v) { log.calls.push("volume:" + v) }
        destroy() { log.calls.push("destroy"); this.frame?.remove() }
      }
      window.YT = { Player, PlayerState: { ENDED: 0, PLAYING: 1, PAUSED: 2 } }
      log.fire = (name, data) => log.players[log.players.length - 1].options.events[name]({ data, target: log.players[log.players.length - 1] })
    })()
  JS
end
