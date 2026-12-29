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
  `
  document.head.appendChild(style)
  let manualPause = false, started = false, positioned = false, lastAttempt = -Infinity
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
      await play()
    }
    return true
  }
  function prepare() {
    const video = media()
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
  let attempts = 0
  const timer = setInterval(() => {
    prepare()
    if (++attempts >= 120) clearInterval(timer)
  }, 500)
  for (const name of ['loadedmetadata','canplay','playing','durationchange'])
    document.addEventListener(name, prepare, true)
  prepare()
})
