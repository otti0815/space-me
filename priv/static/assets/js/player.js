(() => {
  const audio = document.querySelector("[data-persistent-player]")
  if (!audio) return

  const track = audio.dataset.trackUrl || "default"
  const key = `space-me-player:${track}`
  const read = (name) => {
    try {
      return window.localStorage.getItem(name)
    } catch (_) {
      return null
    }
  }
  const write = (name, value) => {
    try {
      window.localStorage.setItem(name, value)
    } catch (_) {}
  }

  const savedVolume = Number(read("space-me-player:volume"))
  if (Number.isFinite(savedVolume) && savedVolume >= 0 && savedVolume <= 1) {
    audio.volume = savedVolume
  }

  audio.addEventListener("loadedmetadata", () => {
    const savedTime = Number(read(`${key}:time`))
    if (Number.isFinite(savedTime) && savedTime > 0 && savedTime < audio.duration) {
      audio.currentTime = savedTime
    }
    if (read(`${key}:playing`) === "true") {
      audio.play().catch(() => {})
    }
  }, { once: true })

  let lastSave = 0
  const saveTime = () => write(`${key}:time`, String(audio.currentTime || 0))
  audio.addEventListener("timeupdate", () => {
    const now = Date.now()
    if (now - lastSave > 1000) {
      saveTime()
      lastSave = now
    }
  })
  audio.addEventListener("pause", () => {
    saveTime()
    write(`${key}:playing`, "false")
  })
  audio.addEventListener("play", () => write(`${key}:playing`, "true"))
  audio.addEventListener("volumechange", () => write("space-me-player:volume", String(audio.volume)))
  window.addEventListener("pagehide", saveTime)
})()
