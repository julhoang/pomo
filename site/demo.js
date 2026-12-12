// One frame per change, with no work between countdown ticks.
const scene = document.querySelector('figure')
const badge = scene.querySelector('.badge b')
const value = scene.querySelector('#value')
const hint = scene.querySelector('#hint')
const action = scene.querySelector('#action')
const floating = scene.querySelector('#floating')
const toggle = scene.querySelector('#toggle')
const duration = 10 * 60
const endHint = '10m · ends 11:21 AM'
scene.style.setProperty('--duration', duration + 's')
const frames = [
  [900, '', ''],
  [290, '1', '1m · ends 11:12 AM'],
  [340, '10', endHint],
  [1200, '10m', endHint],
  ...Array.from({length: 9}, (_, elapsed) => {
    const seconds = duration - elapsed
    const time = [Math.floor(seconds / 60), seconds % 60]
      .map(n => String(n).padStart(2, '0')).join(':')
    return [1000, time, endHint]
  })
]
let index = 0
let paused = matchMedia('(prefers-reduced-motion: reduce)').matches
let timeout
let remaining = frames[0][0]
let started

function render() {
  const [, text, preview] = frames[index]
  const typing = index < 4
  scene.dataset.stage = typing ? 'typing' : index < 9 ? 'running' : 'floating'
  badge.textContent = typing ? '17:00' : text
  value.textContent = text
  hint.textContent = preview
  action.textContent = typing ? (text ? 'Start  ↵' : '↵') : 'Pause'
  if (!typing) floating.textContent = text
  scene.style.setProperty('--progress', Math.max(0, index - 4) * 100 / duration + '%')
  toggle.textContent = paused ? 'Play demo' : 'Pause demo'
  const stopped = paused || document.hidden
  scene.toggleAttribute('data-paused', stopped)
  if (!stopped) {
    started = performance.now()
    timeout = setTimeout(() => {
      index = (index + 1) % frames.length
      remaining = frames[index][0]
      render()
    }, remaining)
  }
}

function syncPlayback() {
  if (timeout != null) {
    clearTimeout(timeout)
    timeout = null
    remaining = Math.max(0, remaining - (performance.now() - started))
  }
  render()
}

toggle.onclick = () => {
  paused = !paused
  syncPlayback()
}
scene.querySelector('#replay').onclick = () => {
  clearTimeout(timeout)
  timeout = null
  index = 0
  remaining = frames[0][0]
  paused = false
  render()
}
document.addEventListener('visibilitychange', syncPlayback)
render()
for (const item of scene.querySelectorAll('#floating, #playback')) item.hidden = false
