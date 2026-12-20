// Plain-assert test for windowGroups.js (QML `.pragma library`).
import assert from "node:assert/strict"
import fs from "node:fs"
import vm from "node:vm"

const ctx = vm.createContext({})
const src = fs.readFileSync(new URL("./windowGroups.js", import.meta.url), "utf8")
vm.runInContext(src.replace(/^\.pragma.*$/m, ""), ctx)
const { workspaceBounds, groupByWorkspace, cycleOrder } = ctx
const plain = (v) => JSON.parse(JSON.stringify(v))

// Bounds: the union of the windows' rects, null for none.
assert.deepEqual(plain(workspaceBounds([
  { at: [10, 10], size: [766, 1420] },
  { at: [786, 10], size: [1764, 1420] }
])), { minX: 10, minY: 10, w: 2540, h: 1420 })
assert.equal(workspaceBounds([]), null)

const c = (address, ws, at, extra = {}) =>
  ({ address, workspace: ws === null ? null : { id: ws }, at, size: [100, 100], class: "app", ...extra })
const groups = groupByWorkspace([
  c("0xb", 2, [500, 10]),
  c("0xa", 2, [10, 15]),      // same row as 0xb (within 20px): left first
  c("0xc", 2, [10, 600]),     // next row
  c("0xd", 1, [0, 0]),
  c("0xe", null, [0, 0]),     // no workspace: bucket 0
  c("0xf", 1, [0, 0], { pinned: true }),
  c("0x1", 1, [0, 0], { class: "org.quickshell" }),
  null
])
assert.deepEqual(plain(groups.map(g => g.wsId)), [0, 1, 2])
assert.deepEqual(plain(groups[2].windows.map(w => w.address)), ["0xa", "0xb", "0xc"])
assert.deepEqual(plain(groups[2].bounds), { minX: 10, minY: 10, w: 590, h: 690 })
assert.deepEqual(plain(cycleOrder(groups)), ["0xe", "0xd", "0xa", "0xb", "0xc"])

console.log("ok")
