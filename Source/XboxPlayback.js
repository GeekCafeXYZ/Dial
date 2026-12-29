(() => {
  if (location.protocol !== 'https:' ||
      !['xbox.com', 'www.xbox.com', 'play.xbox.com'].includes(location.hostname)) return

  // Keep only a connected Remote Play stream foregrounded for the Xbox player.
  // Login, normal form focus, actual page navigation and media controls stay native.
  const streaming = () => Array.from(document.querySelectorAll('video,audio'))
    .some(media => media.srcObject?.active === true)
  const focused = document.hasFocus.bind(document)
  const visibility = Object.getOwnPropertyDescriptor(Document.prototype, 'visibilityState')?.get
  const hidden = Object.getOwnPropertyDescriptor(Document.prototype, 'hidden')?.get
  if (!visibility || !hidden) return
  Object.defineProperties(document, {
    hasFocus: {configurable:true, value:() => streaming() || focused()},
    hidden: {configurable:true, get:() => !streaming() && hidden.call(document)},
    visibilityState: {configurable:true, get:() => streaming() ? 'visible' : visibility.call(document)}
  })
  window.addEventListener('blur', event => {
    if (event.target === window && streaming()) event.stopImmediatePropagation()
  }, true)
  document.addEventListener('visibilitychange', event => {
    if (hidden.call(document) && streaming()) event.stopImmediatePropagation()
  }, true)
})()
