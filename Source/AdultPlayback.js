(function startPlayer(offset, length) {
  if (!location.pathname.startsWith('/embed/')) return

  // This script runs in the embed's page world, without a native message bridge.
  // The basic player can defer creating a media source until its play() is called.
  const player = () => window.MGP?.players?.player
  const media = () => document.querySelector('#player .mgp_videoWrapper video') ||
    document.querySelector('#player video')
  const style = document.createElement('style')
  style.textContent = `
    #player :is(.mgp_controls,.mgp_play,.mgp_topBar,.mgp_qualitiesMenu,
                .mgp_controlBar,.mgp_controlsBar,.mhp1138_controlBar) {
      visibility:hidden!important;opacity:0!important;pointer-events:none!important
    }
    #player video::-webkit-media-controls {display:none!important}
    /* The pause grid and seek bar are separate layers with changing class names.
       Keep only the branch carrying the scheduled video, including on pause. */
    #player[data-dial-feature] :is(.mgp_related,.mgp_relatedVideos,.mgp_grid),
    #player[data-dial-feature] > :not(video, :has(video)),
    #player[data-dial-feature] :has(video) > :not(video, :has(video)) {
      opacity:0!important;visibility:hidden!important;pointer-events:none!important
    }
    #player[data-dial-feature] video {
      opacity:1!important;visibility:visible!important;filter:none!important
    }
  `
  document.head.appendChild(style)
  function syncLayers(video) {
    const root = video?.closest?.('#player')
    if (!root) return
    const feature = !video.error && !video.ended && video.readyState >= 2 &&
      Number.isFinite(video.duration) && length > 0 && Math.abs(video.duration - length) <= 5
    root.toggleAttribute('data-dial-feature', feature)
  }
  let manualPause = false, started = false, positioned = false, lastAttempt = -Infinity
  let lastPosition = -1, lastProgress = performance.now(), retries = 0
  let recovery = null, featureStarted = false, lastFrame = -1, lastFrameTime = 0
  let emptySince = null
  window.dialRecovery = () => manualPause ? null : recovery
  function play() {
    const api = player(), video = media()
    if (typeof api?.play === 'function') return api.play()
    if (video && (video.currentSrc || video.src || video.srcObject)) return video.play()
    throw new Error('Player is still loading')
  }
  window.dialTogglePlayback = async () => {
    const api = player(), video = media()
    if (recovery) return false
    if (video && !video.paused && !video.ended) {
      recovery = null
      manualPause = true
      if (typeof api?.pause === 'function') api.pause()
      else video.pause()
    } else {
      manualPause = false
      lastProgress = performance.now()
      retries = 0
      await play()
    }
    return true
  }
  function prepare() {
    const video = media()
    syncLayers(video)
    if (video?.controls) video.controls = false
    if (video && !video.paused && video.readyState >= 2) {
      started = true
      if (!positioned && offset > 0 && length > 0 && Number.isFinite(video.duration) &&
          Math.abs(video.duration - length) <= 5) {
        video.currentTime = Math.min(offset, Math.max(0, video.duration - 1))
        positioned = true
      }
      return
    }
    if (manualPause || started || (video && !video.paused)) return
    const now = performance.now()
    if (now - lastAttempt < 2500) return
    if (!player()?.play && !video?.currentSrc && !video?.src && !video?.srcObject) return
    lastAttempt = now
    try { Promise.resolve(play()).catch(()=>{}) } catch {}
  }
  const startup = performance.now()
  function monitor() {
    const now = performance.now()
    if (!started) {
      if (now - startup < 60000) prepare()
      return
    }
    const video = media()
    const feature = video && length > 0 && Math.abs(video.duration - length) <= 5
    if (feature && !video.error && !video.ended && video.readyState >= 2) featureStarted = true
    // WebKit can lose the media source entirely (NETWORK_EMPTY, NaN duration).
    // Keep the last good timestamp while the player has no metadata.
    const empty = !video || (video.readyState === 0 && video.networkState === 0 && !Number.isFinite(video.duration))
    if (empty && featureStarted && lastPosition >= 0 && lastPosition < length - 1 &&
        !manualPause && !video?.ended && !document.hidden) {
      emptySince ??= now
      if (now - emptySince >= 2000) recovery = {position:lastPosition, reason:'empty'}
      return
    }
    emptySince = null
    if (recovery?.reason === 'empty') recovery = null
    // Never restart a completed programme, a manual pause or an unrelated clip.
    if (!video || manualPause || video.ended || document.hidden ||
        (!feature && !(featureStarted && video.error))) {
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
  for (const name of ['pause','seeked'])
    document.addEventListener(name, () => syncLayers(media()), true)
  for (const name of ['error','emptied','ended'])
    document.addEventListener(name, event => {
      if (event.target === media()) {
        if (name === 'ended') { featureStarted = false; recovery = null }
        event.target.closest('#player')?.removeAttribute('data-dial-feature')
      }
    }, true)
  prepare()
})
