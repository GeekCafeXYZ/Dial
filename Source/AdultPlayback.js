(function startPlayer(offset, length) {
  if (location.pathname !== '/view_video.php') return

  // Keep the site's player and stream management intact. Size it to the
  // WKWebView so only Dial controls the transition to app fullscreen.
  const player = () => window.MGP?.players?.player
  const root = () => document.querySelector('#playerContainer #player, #player') ||
    document.querySelector('#playerContainer .mgp_player, #playerContainer')
  const media = () => root()?.querySelector('.mgp_videoWrapper video') || root()?.querySelector('video')
  const needsAccess = window.dialNeedsAccess = () => Array.from(document.querySelectorAll(
    'dialog[open], [aria-modal="true"], #age-verification-wrapper, #ageVerification, .age-verification-modal'
  )).some(el => el.getClientRects().length && getComputedStyle(el).visibility !== 'hidden')
  const style = document.createElement('style')
  style.textContent = `
    html:has([data-dial-player]), body:has([data-dial-player]) {
      margin:0!important;overflow:hidden!important;background:black!important
    }
    body :has([data-dial-player]) {
      transform:none!important;contain:none!important;filter:none!important;
      perspective:none!important;will-change:auto!important;overflow:visible!important;
      clip-path:none!important;isolation:auto!important;z-index:auto!important
    }
    body [data-dial-player] {
      position:fixed!important;inset:0!important;z-index:2147483646!important;
      width:100vw!important;height:100vh!important;max-width:none!important;max-height:none!important;
      margin:0!important;padding:0!important;background:black!important;overflow:hidden!important
    }
    [data-dial-player] :is(.mgp_videoWrapper,video) {
      position:absolute!important;inset:0!important;width:100%!important;height:100%!important;
      max-width:none!important;max-height:none!important;object-fit:contain!important
    }
    [data-dial-player] :is(.mgp_bottom-controls,.mgp_gridMenu,.mgp_topBar,.mgp_tooltip,
        .mgp_controls,.mgp_play,.mgp_controlBar,.mgp_relatedVideos,.mgp_bigPlay,
        .mgp_contextMenu,.mgp_endScreen,.mgp_nextVideo,.mgp_seekPreview) {
      display:none!important;pointer-events:none!important
    }
    [data-dial-player] video::-webkit-media-controls {display:none!important}
  `
  document.head.appendChild(style)
  let surface = null
  function fitPlayer(blocked = needsAccess()) {
    const next = blocked ? null : root()
    if (surface !== next) {
      surface?.removeAttribute('data-dial-player')
      surface = next
      surface?.setAttribute('data-dial-player','')
      if (surface) window.dispatchEvent(new Event('resize'))
    }
    if (!surface) return
    const video = media()
    if (video?.controls) video.controls = false
    return video
  }
  let manualPause = false, started = false, positioned = false, lastAttempt = -Infinity
  let lastPosition = -1, lastProgress = performance.now(), retries = 0
  let recovery = null, lastFrame = -1, lastFrameTime = 0
  let emptySince = null, lastVideo = null, completed = false
  window.dialRecovery = () => manualPause || needsAccess() ? null : recovery
  function play() {
    const api = player(), video = media()
    if (typeof api?.play === 'function') return api.play()
    if (video && (video.currentSrc || video.src || video.srcObject)) return video.play()
    throw new Error('Player is still loading')
  }
  window.dialTogglePlayback = async () => {
    const api = player(), video = media()
    if (needsAccess()) return true
    if (recovery) return false
    if (video && !video.paused && !video.ended) {
      recovery = null
      manualPause = true
      if (typeof api?.pause === 'function') api.pause()
      else video.pause()
    } else {
      manualPause = false
      completed = false
      lastProgress = performance.now()
      retries = 0
      await play()
    }
    return true
  }
  const matches = video => !!video && length > 0 && Math.abs(video.duration - length) <= 5
  let startup = performance.now()
  function prepare() {
    const video = fitPlayer()
    if (!surface || manualPause || completed || video?.ended) return
    if (video && !video.paused && video.readyState >= 2) {
      if (!matches(video)) return
      if (!positioned) {
        const target = lastPosition >= 0 ? lastPosition : offset
        if (target > 0) {
          try { video.currentTime = Math.min(target, Math.max(0, video.duration - 1)) }
          catch { return }
        }
        positioned = true
      }
      started = true
      recovery = null
      if (!lastVideo) {
        lastVideo = video
        lastPosition = video.currentTime
        lastProgress = performance.now()
      }
      return
    }
    if (started || (video && !video.paused)) return
    const now = performance.now()
    if (now - lastAttempt < 2500) return
    if (!player()?.play && !video?.currentSrc && !video?.src && !video?.srcObject) return
    lastAttempt = now
    try { Promise.resolve(play()).catch(()=>{}) } catch {}
  }
  function monitor() {
    const now = performance.now()
    const blocked = needsAccess()
    const video = fitPlayer(blocked)
    if (blocked || document.hidden || manualPause || completed) {
      startup = lastProgress = lastFrameTime = now
      recovery = null
      return
    }
    if (!started) {
      prepare()
      if (!started && surface && now - startup >= 30000 &&
          (!video || video.error || video.readyState < 2 || (matches(video) && video.paused))) {
        recovery = {position:Math.max(0,Math.min(offset,length-1)), reason:'startup'}
      }
      if (!started) return
    }
    const feature = matches(video)
    if (feature && !video.error && !video.ended && video.readyState >= 1 &&
        (video !== lastVideo || !positioned)) {
      // A replacement element often starts at zero. Never let that overwrite
      // the last good time before the replacement has been repositioned.
      if (lastPosition > 0) {
        try { video.currentTime = Math.min(lastPosition,video.duration-1) }
        catch { recovery = {position:lastPosition,reason:'seek'}; return }
      }
      lastVideo = video
      positioned = true
      lastFrame = -1
    }
    // WebKit can remain in NETWORK_LOADING even after losing the source.
    // Keep the last good timestamp while the player has no metadata.
    const empty = !video || (video.readyState === 0 && !Number.isFinite(video.duration))
    if (empty && lastPosition >= 0 && lastPosition < length - 1 &&
        !manualPause && !video?.ended && !document.hidden) {
      positioned = false
      emptySince ??= now
      if (now - emptySince >= 1000) recovery = {position:lastPosition, reason:'empty'}
      return
    }
    emptySince = null
    if (recovery?.reason === 'empty') recovery = null
    // Never restart a completed programme, a manual pause or an unrelated clip.
    if (!video || manualPause || video.ended || document.hidden ||
        (!feature && !video.error)) {
      recovery = null
      lastProgress = lastFrameTime = now
      retries = 0
      return
    }
    const frames = video.getVideoPlaybackQuality?.().totalVideoFrames ?? video.webkitDecodedFrameCount
    if (!Number.isFinite(frames) || frames <= 0 || frames !== lastFrame) {
      lastFrame = frames
      lastFrameTime = now
    }
    const frozenFrame = !video.paused && now - lastFrameTime >= 10000
    if (!video.seeking && !video.error && !frozenFrame && (lastPosition < 0 || Math.abs(video.currentTime - lastPosition) > 0.15)) {
      lastPosition = video.currentTime
      lastProgress = now
      retries = 0
      recovery = null
      return
    }
    if (lastPosition < 0) lastPosition = Math.max(0, offset)
    const idle = now - lastProgress
    const position = Math.min(length - 1, Math.max(0, lastPosition))
    if (video.error || idle >= 14000) {
      const reason = video.error ? 'error' : video.seeking ? 'seek' :
        video.paused ? 'pause' : frozenFrame ? 'frames' : video.readyState < 3 ? 'buffer' : 'clock'
      recovery = {position, reason}
      return
    }
    if (video.seeking || idle < (video.paused ? 2000 : 5000)) return
    if (now - lastAttempt < 2500 * (1 + retries)) return
    lastAttempt = now
    retries++
    try {
      if (!video.paused) {
        // Cross a small discontinuity between segments, without jumping over long gaps.
        const ranges = video.buffered
        let target = Math.min(position + 0.1, length - 0.1)
        for (let i = 0; i < (ranges?.length || 0); i++) {
          const start = ranges.start(i)
          if (start > position && start - position <= 1.5) {
            target = Math.min(start + 0.05, ranges.end(i))
            break
          }
        }
        // Only nudge once per stall. Repeated seeks must not masquerade as progress.
        if (retries === 1 && target > position) {
          lastPosition = target
          video.currentTime = target
        }
      }
      Promise.resolve(play()).catch(()=>{})
    } catch {}
  }
  setInterval(monitor, 500)
  for (const name of ['loadedmetadata','canplay','playing','durationchange'])
    document.addEventListener(name, prepare, true)
  document.addEventListener('emptied', event => {
    if (event.target === lastVideo) positioned = false
  }, true)
  document.addEventListener('ended', event => {
    if (event.target === media() && matches(event.target)) { completed = true; recovery = null }
  }, true)
  prepare()
})
