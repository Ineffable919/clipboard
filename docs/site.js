const videos = document.querySelectorAll('video')
const play = document.querySelector('#play')
const language = document.querySelector('#language')
const description = document.querySelector('meta[name=description]')
const chineseDescription = description.content
const translations = [...document.querySelectorAll('[data-en]')].map(node => [node, node.textContent])
let current = videos[0]
let visible = false
let paused = matchMedia('(prefers-reduced-motion: reduce)').matches

function updateLabel() {
  play.dataset.playing = !current.paused
  const label = language.value === 'en'
    ? (current.paused ? 'Play' : 'Pause')
    : (current.paused ? '播放' : '暂停')
  play.setAttribute('aria-label', label)
}

function localize() {
  const english = language.value === 'en'
  document.documentElement.lang = language.value
  language.setAttribute('aria-label', english ? 'Switch to Chinese' : '切换到英文')
  description.content = english
    ? 'Clip is a native clipboard manager for Mac with image text search, tags, multi-selection and a local MCP server.'
    : chineseDescription
  for (const [node, chinese] of translations) {
    node.textContent = english ? node.dataset.en : chinese
  }
  document.querySelector('#guide').href = english
    ? 'https://github.com/Ineffable919/clipboard#readme'
    : 'https://github.com/Ineffable919/clipboard/blob/master/README_ZH.md'
  updateLabel()
}

language.value = navigator.language.startsWith('zh') ? 'zh-Hans' : 'en'
try {
  const saved = localStorage.getItem('clip-language')
  if (saved === 'en' || saved === 'zh-Hans') language.value = saved
} catch { /* Storage can be unavailable on local pages. */ }
language.onclick = () => {
  // Keep the visible section in place even after scrolling away from a URL fragment.
  const inset = parseFloat(getComputedStyle(document.documentElement).scrollPaddingTop)
  const section = [...document.querySelectorAll('main > section')].findLast(
    item => item.getBoundingClientRect().top <= inset + 1
  )
  const top = section?.getBoundingClientRect().top
  language.value = language.value === 'en' ? 'zh-Hans' : 'en'
  localize()
  if (section) window.scrollBy(0, section.getBoundingClientRect().top - top)
  try { localStorage.setItem('clip-language', language.value) } catch { /* Session only. */ }
}
localize()

function updatePlayback() {
  if (visible && !paused) current.play().catch(updateLabel)
  else current.pause()
}

videos.forEach(video => {
  video.onplay = video.onpause = updateLabel
})
play.onclick = () => {
  paused = !current.paused
  updatePlayback()
}

function setupSwitch(selector, panels, onSelect) {
  const buttons = document.querySelectorAll(selector + ' .switch button')
  buttons.forEach((button, index) => {
    button.onclick = () => {
      if (button.getAttribute('aria-pressed') === 'true') return
      buttons.forEach(item => item.setAttribute('aria-pressed', item === button))
      panels.forEach((panel, i) => { panel.hidden = i !== index })
      onSelect?.(index)
    }
  })
}

setupSwitch('#work', document.querySelectorAll('#work article'))
setupSwitch('#demo', document.querySelectorAll('#demo small'), index => {
  current.pause()
  current.hidden = true
  current = videos[index]
  current.hidden = false
  current.currentTime = 0
  updateLabel()
  updatePlayback()
})

new IntersectionObserver(([entry]) => {
  visible = entry.isIntersecting
  updatePlayback()
}).observe(document.querySelector('.desktop'))

// Bend the backdrop inward along the rounded rim. Reuse the map while scrolling.
const nav = document.querySelector('header nav')
const lens = document.querySelector('#nav-glass feImage')
function shapeLens() {
  const canvas = document.createElement('canvas')
  const width = canvas.width = nav.offsetWidth
  const height = canvas.height = nav.offsetHeight
  const radius = Math.min(height / 2, parseFloat(getComputedStyle(nav).borderRadius))
  const context = canvas.getContext('2d')
  if (!context) return
  const map = context.createImageData(width, height)
  const clamp = (value, limit) => Math.max(-limit, Math.min(value, limit))
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const dx = x + .5 - width / 2
      const dy = y + .5 - height / 2
      const nx = dx - clamp(dx, width / 2 - radius)
      const ny = dy - clamp(dy, height / 2 - radius)
      const length = Math.hypot(nx, ny)
      const depth = Math.max(0, radius - length)
      const bend = depth < 10 ? 112 * (1 - depth / 10) ** 2 / length : 0
      const i = (y * width + x) * 4
      map.data[i] = 128 - nx * bend
      map.data[i + 1] = 128 - ny * bend
      map.data[i + 3] = 255
    }
  }
  context.putImageData(map, 0, 0)
  lens.setAttribute('href', canvas.toDataURL())
  nav.classList.add('refractive')
}
if (lens && CSS.supports('backdrop-filter', 'url(#nav-glass)')) {
  new ResizeObserver(shapeLens).observe(nav)
}

const links = document.querySelector('.links')
const sections = [...links.querySelectorAll('a[href^="#"]')].map(link => ({
  link,
  section: document.querySelector(link.hash)
}))
let activeLink

function highlight(link) {
  links.style.setProperty('--active', link ? 1 : 0)
  if (!link) return
  links.style.setProperty('--left', link.offsetLeft + 'px')
  links.style.setProperty('--width', link.offsetWidth + 'px')
}

function updateNavigation() {
  const inset = parseFloat(getComputedStyle(document.documentElement).scrollPaddingTop)
  const currentLink = sections.findLast(({ section }) => section.getBoundingClientRect().top <= inset + 1)?.link
  if (currentLink !== activeLink) {
    activeLink?.removeAttribute('aria-current')
    activeLink = currentLink
    activeLink?.setAttribute('aria-current', 'location')
  }
  highlight(activeLink)
}

links.addEventListener('pointerover', event => {
  if (event.pointerType === 'mouse' && event.target.matches('a')) highlight(event.target)
})
links.addEventListener('pointerleave', event => {
  if (event.pointerType === 'mouse') highlight(activeLink)
})
links.addEventListener('focusin', event => {
  if (event.target.matches(':focus-visible')) highlight(event.target)
})
links.addEventListener('focusout', event => {
  if (!links.contains(event.relatedTarget)) highlight(activeLink)
})
window.addEventListener('scroll', updateNavigation, { passive: true })
const navigationObserver = new ResizeObserver(updateNavigation)
for (const link of links.children) navigationObserver.observe(link)

const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)')
const reveal = new IntersectionObserver(entries => {
  for (const { target, isIntersecting } of entries) {
    if (!isIntersecting) continue
    reveal.unobserve(target)
    if (reducedMotion.matches) continue
    target.animate([
      { opacity: 0, transform: 'translateY(24px)' },
      { opacity: 1, transform: 'translateY(0)' }
    ], { duration: 640, easing: 'cubic-bezier(.2,.75,.25,1)' })
  }
})
for (const item of document.querySelectorAll('.grid article, main h2, .prompt, #work [aria-live]')) {
  reveal.observe(item)
}
