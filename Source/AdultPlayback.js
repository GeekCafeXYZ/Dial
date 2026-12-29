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
  function play() {
    const api = player(), video = media()
    if (typeof api?.play === 'function') return api.play()
    if (video && (video.currentSrc || video.src || video.srcObject)) return video.play()
    throw new Error('Player is still loading')
  }
  window.dialTogglePlayback = async () => {
    const api = player(), video = media()
    if (video && !video.paused && !video.ended) {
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
  // Remain active for the lifetime of this embed. A pause from Dial is sticky,
  // whereas a site pause or stalled decoder can recover in place.
  const startup = performance.now()
  function monitor() {
    const now = performance.now()
    if (!started) {
      if (now - startup < 60000) prepare()
      return
    }
    const video = media()
    if (!video || manualPause || video.ended || video.error || video.seeking ||
        document.hidden || video.currentTime !== lastPosition) {
      lastPosition = video?.currentTime ?? -1
      lastProgress = now
      retries = 0
      return
    }
    if (now - lastProgress < (video.paused ? 2000 : 10000)) return
    if (now - lastAttempt < Math.min(60000, 2500 * 2 ** retries)) return
    lastAttempt = now
    retries = Math.min(5, retries + 1)
    try {
      // A stalled player can still report "playing". Re-seek only within
      // the scheduled video and never jump back to the original tune offset.
      if (!video.paused && video.readyState >= 2 && Math.abs(video.duration - length) <= 5)
        video.currentTime = lastPosition
      Promise.resolve(play()).catch(()=>{})
    } catch {}
  }
  setInterval(monitor, 500)
  for (const name of ['loadedmetadata','canplay','playing','durationchange'])
    document.addEventListener(name, prepare, true)
  for (const name of ['pause','playing','seeked'])
    document.addEventListener(name, () => syncLayers(media()), true)
  for (const name of ['error','emptied','ended'])
    document.addEventListener(name, event => {
      if (event.target === media()) event.target.closest('#player')?.removeAttribute('data-dial-feature')
    }, true)
  prepare()
})
