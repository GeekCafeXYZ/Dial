(function startPlayer(offset, length) {
  if (!location.pathname.startsWith('/embed/')) return
  // Leave the provider's startup UI available until actual playback.
  const style = document.createElement('style')
  style.textContent = 'video[data-dial-playing]::-webkit-media-controls{display:none!important}' +
    'html[data-dial-playing] :is([class*="_controlBar"],[class*="_controlsBar"],.mgp_controls,.mhp1138_controls){opacity:0!important;pointer-events:none!important}'
  document.head.appendChild(style)
  const positioned = new WeakSet()
  const pending = new WeakSet()
  const played = new WeakSet()
  let attempts = 0
  function prepare() {
    const video = document.querySelector('video')
    if (!video) return
    // Don't interfere while the site is still creating the media source.
    if (video.paused) {
      if (!video.currentSrc && !video.src && !video.srcObject && !video.querySelector('source')) return
      if (attempts < 60 && !played.has(video) && !pending.has(video)) {
        pending.add(video)
        video.play().catch(()=>{}).finally(()=>pending.delete(video))
      }
      return
    }
    if (video.readyState < 2) return
    played.add(video)
    video.setAttribute('data-dial-playing','')
    document.documentElement.setAttribute('data-dial-playing','')
    if (offset > 0 && length > 0 && !positioned.has(video) &&
        Number.isFinite(video.duration) && Math.abs(video.duration - length) <= 5) {
      positioned.add(video)
      video.currentTime = Math.min(offset, Math.max(0, video.duration - 1))
    }
  }
  const timer = setInterval(() => {
    attempts++
    prepare()
    if (attempts >= 120) clearInterval(timer)
  }, 500)
  for (const name of ['loadedmetadata','canplay','playing','durationchange'])
    document.addEventListener(name, prepare, true)
  for (const name of ['error','emptied','ended'])
    document.addEventListener(name, event => {
      if (event.target.tagName !== 'VIDEO') return
      document.documentElement.removeAttribute('data-dial-playing')
      event.target.removeAttribute('data-dial-playing')
      played.delete(event.target)
      positioned.delete(event.target)
    }, true)
})
