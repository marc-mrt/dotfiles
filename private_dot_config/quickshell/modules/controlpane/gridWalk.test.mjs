// Spatial keyboard walk over the visible Control Pane cards, through gridWalk.js's
// public interface only. Rects mirror the real 2x2 cluster, four-button rail
// and six-item strip (the brightness card is three small cards wide).
import assert from "node:assert/strict"
import fs from "node:fs"
import vm from "node:vm"

const ctx = vm.createContext({})
const src = fs.readFileSync(new URL("./gridWalk.js", import.meta.url), "utf8")
vm.runInContext(src.replace(/^\.pragma.*$/m, ""), ctx)
const { walk } = ctx

const items = [
  { id: "bluetooth", x: 500, y: 250, w: 360, h: 360 },
  { id: "network", x: 874, y: 250, w: 360, h: 360 },
  { id: "sound", x: 500, y: 624, w: 360, h: 360 },
  { id: "system", x: 874, y: 624, w: 360, h: 360 },
  { id: "lock", x: 1248, y: 250, w: 173, h: 173 },
  { id: "suspend", x: 1248, y: 437, w: 173, h: 173 },
  { id: "reboot", x: 1248, y: 624, w: 173, h: 173 },
  { id: "poweroff", x: 1248, y: 811, w: 173, h: 173 },
  { id: "notifications", x: 544, y: 1016, w: 72, h: 72 },
  { id: "brightness", x: 630, y: 1016, w: 216, h: 72 },
  { id: "clipboard", x: 860, y: 1016, w: 72, h: 72 },
  { id: "search", x: 946, y: 1016, w: 72, h: 72 },
  { id: "media", x: 1032, y: 1016, w: 72, h: 72 },
  { id: "caffeine", x: 1118, y: 1016, w: 72, h: 72 },
]

// Every arrow from every visible card, including the wrap at each outer edge.
const expected = {
  bluetooth: { left: "lock", right: "network", up: "brightness", down: "sound" },
  network: { left: "bluetooth", right: "lock", up: "media", down: "system" },
  sound: { left: "reboot", right: "system", up: "bluetooth", down: "brightness" },
  system: { left: "sound", right: "reboot", up: "network", down: "media" },
  lock: { left: "network", right: "bluetooth", up: "poweroff", down: "suspend" },
  suspend: { left: "network", right: "bluetooth", up: "lock", down: "reboot" },
  reboot: { left: "system", right: "sound", up: "suspend", down: "poweroff" },
  poweroff: { left: "system", right: "sound", up: "reboot", down: "lock" },
  notifications: { left: "caffeine", right: "brightness", up: "sound", down: "bluetooth" },
  brightness: { left: "notifications", right: "clipboard", up: "sound", down: "bluetooth" },
  clipboard: { left: "brightness", right: "search", up: "system", down: "network" },
  search: { left: "clipboard", right: "media", up: "system", down: "network" },
  media: { left: "search", right: "caffeine", up: "system", down: "network" },
  caffeine: { left: "media", right: "notifications", up: "system", down: "network" },
}

for (const item of items) {
  for (const direction of ["left", "right", "up", "down"]) {
    const next = walk(items, item.id, direction)
    assert.equal(next, expected[item.id][direction], `${item.id} ${direction}`)
    assert.notEqual(next, item.id, `${item.id} ${direction} is not a dead end`)
    assert.ok(items.some(candidate => candidate.id === next), `${item.id} ${direction} lands on a visible card`)
  }
}

assert.equal(walk([], "", "right"), "")
assert.equal(walk([items[0]], "bluetooth", "left"), "bluetooth")
assert.equal(walk(items, "missing", "right"), "bluetooth", "a missing cursor starts at the first visible card")

console.log("ok")
