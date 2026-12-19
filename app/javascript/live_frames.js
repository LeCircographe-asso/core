import { Turbo } from "@hotwired/turbo-rails"

// <turbo-stream action="reload_frame" target="...">: the frame loads its own content again from its data-src,
// so a broadcast never carries what only some people may see. Signals that come close together
// (an import, a checkout for several people) end in a single reload.
const QUIET_MS = 300
const timers = new WeakMap()

Turbo.StreamActions.reload_frame = function () {
  this.targetElements.forEach((frame) => {
    clearTimeout(timers.get(frame))
    timers.set(frame, setTimeout(() => reload(frame), QUIET_MS))
  })
}

function reload(frame) {
  if (!frame.isConnected) return

  if (frame.src) frame.reload()
  else frame.src = frame.dataset.src
}
