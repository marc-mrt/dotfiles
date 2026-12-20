// Plain-assert test for columnStagger.js. The file is a QML `.pragma library`
// (no `export`), so evaluate its source in a vm context and read the
// top-level functions back off it.
import assert from "node:assert/strict"
import fs from "node:fs"
import vm from "node:vm"

const ctx = vm.createContext({})
const src = fs.readFileSync(new URL("./columnStagger.js", import.meta.url), "utf8")
vm.runInContext(src.replace(/^\.pragma.*$/m, ""), ctx)
const { entryDelay, exitDelay, exitTotal } = ctx

// Entry: top slot starts immediately, cascade steps down, capped so a busy
// workspace never leaves slots flying in long after the pad opened.
assert.equal(entryDelay(0), 0)
assert.ok(entryDelay(1) > entryDelay(0), "cascade grows with index")
assert.equal(entryDelay(7), entryDelay(6), "cap: extra slots stop pushing later")
assert.ok(entryDelay(99) <= 240 + entryDelay(5), "cap bounds the cascade")

// Exit: reversed cascade (bottom slot leaves first), single slot immediate.
assert.equal(exitDelay(0, 1), 0)
const n = 4
const delays = Array.from({ length: n }, (_, i) => exitDelay(i, n))
assert.equal(delays[n - 1], 0, "last slot leaves first")
assert.ok(delays[0] > delays[n - 1], "first slot leaves last")
for (let i = 1; i < n; i++)
  assert.ok(delays[i - 1] > delays[i], `reversed order at ${i}: ${delays}`)

// Hard deadline: with the slide duration the whole exit fits inside the
// close hold minus a safety margin, for any count (spec: slots finish
// before the pad window unmaps).
for (const count of [1, 2, 3, 4, 5, 8, 12, 30]) {
  const total = exitTotal(count)
  assert.ok(total < 340, `count ${count}: total ${total} must fit the 340 ms hold`)
  assert.ok(total >= 260, `count ${count}: total ${total} keeps the full slide`)
}

// Monotonic: more windows never make the exit slower than a smaller count.
assert.ok(exitTotal(30) >= exitTotal(1), "cascade never reverses at the cap")
assert.ok(exitTotal(30) <= exitTotal(4) + 1, "cap keeps big counts inside the hold")

console.log("ok")
