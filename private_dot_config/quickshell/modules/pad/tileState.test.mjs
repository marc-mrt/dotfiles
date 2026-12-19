// Plain-assert test for tileState.js (QML `.pragma library`, see searchScore.test.mjs).
import assert from "node:assert/strict"
import fs from "node:fs"
import vm from "node:vm"

const ctx = vm.createContext({})
const src = fs.readFileSync(new URL("./tileState.js", import.meta.url), "utf8")
vm.runInContext(src.replace(/^\.pragma.*$/m, ""), ctx)
const { pushSample, formatRate } = ctx

// history: oldest first, newest last, never more than capacity
let h = []
for (let i = 1; i <= 3; i++) h = pushSample(h, i, 40)
assert.deepEqual([...h], [1, 2, 3], "order kept below capacity")

h = []
for (let i = 1; i <= 40; i++) h = pushSample(h, i, 40)
assert.equal(h.length, 40, "fills to capacity")
assert.equal(h[0], 1)

h = pushSample(h, 41, 40)
assert.equal(h.length, 40, "wraps at capacity")
assert.equal(h[0], 2, "oldest sample dropped")
assert.equal(h[39], 41, "newest last")

const before = [1, 2]
pushSample(before, 3, 40)
assert.deepEqual(before, [1, 2], "input not mutated (QML needs a new array to notify)")

// rate: bytes/s to a short human string
assert.equal(formatRate(0), "0 B/s")
assert.equal(formatRate(900), "900 B/s")
assert.equal(formatRate(1536), "1.5 KB/s")
assert.equal(formatRate(25 * 1024 * 1024), "25.0 MB/s")
