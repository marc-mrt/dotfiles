// Plain-assert test for windowOpacity.js (QML `.pragma library`).
import assert from "node:assert/strict"
import fs from "node:fs"
import vm from "node:vm"

const ctx = vm.createContext({})
const src = fs.readFileSync(new URL("./windowOpacity.js", import.meta.url), "utf8")
vm.runInContext(src.replace(/^\.pragma.*$/m, ""), ctx)
const { workspaceAddresses, allAddresses, snapshotBatch, parseSnapshots,
  mergeHidden } = ctx

const win = (address, wsId, extra = {}) => ({
  address,
  workspace: { id: wsId },
  class: "app",
  pinned: false,
  ...extra
})

const clients = [
  win("0xbbb", 2),
  win("0xaaa", 1),
  win("0xccc", 2),
  win("0xddd", 2, { pinned: true }),
  win("0xeee", 2, { class: "org.quickshell" }),
  win("0xfff", 0),
  win("not-an-address", 2),
  null
]

// Only real, unpinned windows on the current workspace are hidden. Preserve
// client order so dispatch order and the visual plan share one snapshot.
assert.deepEqual([...workspaceAddresses(clients, 2)], ["0xbbb", "0xccc"])
assert.deepEqual([...workspaceAddresses(clients, 1)], ["0xaaa"])
assert.deepEqual([...workspaceAddresses(clients, 99)], [])

// Startup recovery is broader than the hide plan: every real client may have
// been left transparent by a reload/crash, including a pinned one.
assert.deepEqual([...allAddresses(clients)],
  ["0xbbb", "0xaaa", "0xccc", "0xddd", "0xfff"])

// One JSON getprop per alpha state, in address/property order. The service
// uses this single batch before dispatching any hide, so saved values are the
// user's normal opacities rather than the pad's zeroes.
const addresses = ["0xaaa", "0xbbb"]
assert.equal(snapshotBatch(addresses), [
  "getprop address:0xaaa opacity",
  "getprop address:0xaaa opacity_inactive",
  "getprop address:0xaaa opacity_fullscreen",
  "getprop address:0xbbb opacity",
  "getprop address:0xbbb opacity_inactive",
  "getprop address:0xbbb opacity_fullscreen"
].join(";"))
const snapshots = parseSnapshots(`
{"opacity": 1}

{"opacity_inactive": 0.82}
{"opacity_fullscreen": 1}
not json
{"opacity": 1}
{"opacity_inactive": 0.9}
{"opacity_fullscreen": 1}
`)
assert.equal(snapshots.length, 6)

// Repeated opens and workspace changes accumulate a unique restore set. Keep
// the first saved values: a second snapshot sees the pad's zeroes instead.
let hidden = []
hidden = mergeHidden(hidden, addresses, [[1, 0.82, 1], [1, 0.9, 1]])
assert.deepEqual(JSON.parse(JSON.stringify(hidden)), [
  { address: "0xaaa", values: [1, 0.82, 1] },
  { address: "0xbbb", values: [1, 0.9, 1] }
])
hidden = mergeHidden(hidden, addresses, [[0, 0, 0], [0, 0, 0]])
assert.deepEqual(JSON.parse(JSON.stringify(hidden)), [
  { address: "0xaaa", values: [1, 0.82, 1] },
  { address: "0xbbb", values: [1, 0.9, 1] }
])

console.log("ok")
