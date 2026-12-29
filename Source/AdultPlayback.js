(function startPlayer(offset, length) {
  if (!location.pathname.startsWith('/embed/')) return
  const style = document.createElement('style')
  style.textContent = 'video::-webkit-media-controls{display:none!important}' +
    '[class*="_controlBar"],[class*="_controlsBar"],.mgp_controls,.mhp1138_controls{display:none!important}'
  document.head.appendChild(style)

  let attempts = 0
  const started = new WeakSet()
  const positioned = new WeakSet()
  function prepare() {
    const video = document.querySelector('video')
    if (!video) return
    if (video.controls) video.controls = false
    // Some embeds defer fetching metadata until play() is requested.
    if (!started.has(video) && attempts < 60) {
      video.autoplay = true
      video.playsInline = true
      started.add(video)
      video.play().catch(() => started.delete(video))
    }
    // Only seek the scheduled feature once its duration is known.
    if (offset > 0 && length > 0 && !positioned.has(video) &&
        video.readyState >= 1 && Number.isFinite(video.duration) &&
        Math.abs(video.duration - length) <= 5) {
      video.currentTime = Math.min(offset, Math.max(0, video.duration - 1))
      positioned.add(video)
    }
  }
  prepare()
  const timer = setInterval(() => {
    attempts++
    prepare()
    if (attempts >= 120) clearInterval(timer)
  }, 500)
  document.addEventListener('loadedmetadata', prepare, true)
  document.addEventListener('canplay', prepare, true)
  new MutationObserver(prepare).observe(document.documentElement,
    {subtree: true, attributes: true, attributeFilter: ['controls']})
})
