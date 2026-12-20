// Plain-assert test for windowHiding.js (QML `.pragma library`).
import assert from "node:assert/strict"
import fs from "node:fs"
import vm from "node:vm"

const ctx = vm.createContext({})
const src = fs.readFileSync(new URL("./windowHiding.js", import.meta.url), "utf8")
vm.runInContext(src.replace(/^\.pragma.*$/m, ""), ctx)
const { allAddresses, snapshotBatch, parseSnapshots, mergeHidden,
  monitorAddresses, savedValues, emptyQueue, requestHide, cancelHide,
  markReady, snapshotFinished } = ctx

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

// The Control Pane hides every window on its monitor, not just the focused
// workspace: switching workspace while open must reveal nothing.
const onMon = (address, wsId, mon) => win(address, wsId, { monitor: mon })
assert.deepEqual([...monitorAddresses([onMon("0x1", 1, 1), onMon("0x2", 2, 1),
  onMon("0x3", 3, 0), onMon("0x4", 2, 1, ), win("0x5", 2, { monitor: 1, pinned: true })], 1)],
  ["0x1", "0x2", "0x4"])

// Startup recovery is broader than the hide plan: every real client may have
// been left transparent by a reload/crash, including a pinned one.
assert.deepEqual([...allAddresses(clients)],
  ["0xbbb", "0xaaa", "0xccc", "0xddd", "0xfff"])

// One JSON getprop per alpha state, in address/property order. The service
// uses this single batch before dispatching any hide, so saved values are the
// user's normal opacities rather than the Control Pane's zeroes.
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
// the first saved values: a second snapshot sees the Control Pane's zeroes instead.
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

// Saved values: zero, garbage and missing rows fall back to fully opaque.
assert.deepEqual(JSON.parse(JSON.stringify(savedValues(
  [{ opacity: 0.9 }, { opacity_inactive: 0 }, { opacity_fullscreen: "x" }, { opacity: 2 }], 2))),
  [[0.9, 1, 1], [1, 1, 1]])

const plain = (step) => JSON.parse(JSON.stringify(step))

// Nothing starts before the startup sweep; the request waits for it.
let step = requestHide(emptyQueue(), ["0xa"])
assert.equal(step.start, null)
step = markReady(step.queue)
assert.deepEqual(plain(step.start), ["0xa"])

// While a snapshot runs, the latest request waits and earlier ones drop.
step = requestHide(step.queue, ["0xb"])
step = requestHide(step.queue, ["0xc"])
assert.equal(step.start, null)
// The finished snapshot is stale (newer requests bumped the epoch): not
// applied, and the newest pending request starts.
step = snapshotFinished(step.queue)
assert.equal(step.apply, null)
assert.deepEqual(plain(step.start), ["0xc"])
step = snapshotFinished(step.queue)
assert.deepEqual(plain(step.apply), ["0xc"])
assert.equal(step.start, null)

// A cancel while a snapshot is in flight: it lands as a no-op.
step = requestHide(step.queue, ["0xd"])
assert.deepEqual(plain(step.start), ["0xd"])
step = cancelHide(step.queue)
step = snapshotFinished(step.queue)
assert.equal(step.apply, null)
assert.equal(step.start, null)

// An empty request clears what was pending.
step = requestHide(markReady(emptyQueue()).queue, [])
assert.equal(step.start, null)

console.log("ok")
