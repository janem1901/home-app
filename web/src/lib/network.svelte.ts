// Online state of the device. Offline the app shows the last stored data and locks
// editing (CLAUDE.md E8, §10).
export const network = $state({ online: navigator.onLine })

window.addEventListener('online', () => (network.online = true))
window.addEventListener('offline', () => (network.online = false))
