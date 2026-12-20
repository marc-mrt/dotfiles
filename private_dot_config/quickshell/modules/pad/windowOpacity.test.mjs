// Plain-assert test for windowOpacity.js (QML `.pragma library`).
import assert from "node:assert/strict"
import fs from "node:fs"
import vm from "node:vm"

const ctx = vm.createContext({})
const src = fs.readFileSync(new URL("./windowOpacity.js", import.meta.url), "utf8")
vm.runInContext(src.replace(/^\.pragma.*$/m, ""), ctx)
const { allAddresses, snapshotBatch, parseSnapshots,
  mergeHidden, monitorAddresses, restingLook } = ctx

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

// The pad hides every window on its monitor, not just the focused
// workspace: switching workspace while open must reveal nothing.
const onMon = (address, wsId, mon) => win(address, wsId, { monitor: mon })
assert.deepEqual([...monitorAddresses([onMon("0x1", 1, 1), onMon("0x2", 2, 1),
  onMon("0x3", 3, 0), onMon("0x4", 2, 1, ), win("0x5", 2, { monitor: 1, pinned: true })], 1)],
  ["0x1", "0x2", "0x4"])

// A copy at the window's real rect must look like the real window did:
// the active one plain, the others dimmed and at inactive alpha, where a
// window's own alpha multiplies the global inactive alpha.
const opts = { dimInactive: true, dimStrength: 0.3, inactiveOpacity: 0.82 }
assert.deepEqual({ ...restingLook(true, [1, 1, 1], opts) }, { alpha: 1, dim: 0 })
assert.deepEqual({ ...restingLook(false, [1, 1, 1], opts) }, { alpha: 0.82, dim: 0.3 })
assert.deepEqual({ ...restingLook(false, [1, 0.9, 1], opts) }, { alpha: 0.9 * 0.82, dim: 0.3 })
assert.deepEqual({ ...restingLook(false, [1, 1, 1], { ...opts, dimInactive: false }) },
  { alpha: 0.82, dim: 0 })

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
