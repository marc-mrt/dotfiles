// Plain-assert test for columnStagger.js. The file is a QML `.pragma library`
// (no `export`), so evaluate its source in a vm context and read the
// top-level functions back off it.
import assert from "node:assert/strict"
import fs from "node:fs"
import vm from "node:vm"

const ctx = vm.createContext({})
const src = fs.readFileSync(new URL("./columnStagger.js", import.meta.url), "utf8")
vm.runInContext(src.replace(/^\.pragma.*$/m, ""), ctx)
const { entryDelay, exitDelay, exitTotal, mapClientRect, interpolateRect } = ctx

// Entry delay: top slot starts first after the source hold, the cascade
// steps down, and its cap bounds even a busy workspace.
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

// Hard deadline: every return flight finishes before the scrim starts its
// exit fade, and the close hold keeps the pad mapped through both phases.
assert.ok(ctx.ENTRY_HOLD_MS >= 100,
  "source pose survives long enough for the first captured frame")
assert.ok(ctx.SCRIM_ENTRY_FADE_MS >= 80 && ctx.SCRIM_ENTRY_FADE_MS <= 120,
  "scrim entry stays in the 80-120 ms review budget")
assert.ok(ctx.SCRIM_ENTRY_FADE_MS <= ctx.ENTRY_HOLD_MS,
  "originals are covered before the first copy moves")
assert.equal(ctx.EXIT_SPAN_MS, 320)
assert.equal(ctx.SCRIM_FADE_MS, 140)
assert.ok(ctx.HOLD_MS >= ctx.EXIT_SPAN_MS + ctx.SCRIM_FADE_MS + 20)
for (const count of [1, 2, 3, 4, 5, 8, 12, 30]) {
  const total = exitTotal(count)
  assert.ok(total <= ctx.EXIT_SPAN_MS,
    `count ${count}: total ${total} must fit the return-flight span`)
  assert.ok(total >= 260, `count ${count}: total ${total} keeps the full slide`)
}

// Monotonic: more windows never make the exit slower than a smaller count.
assert.ok(exitTotal(30) >= exitTotal(1), "cascade never reverses at the cap")
assert.ok(exitTotal(30) <= exitTotal(4) + 1, "cap keeps big counts inside the hold")

// Hyprland client and monitor coordinates are already logical layout units.
// Remove the monitor origin, but never divide them by the output scale again:
// DP-1's 1.5 scale is already reflected in a 2540-wide client on its
// 2560-wide logical desktop.
assert.deepEqual({ ...mapClientRect(
  { at: [2570, 120], size: [1265, 1420] },
  { x: 2560, y: 100, scale: 1.5 }) },
  { x: 10, y: 20, width: 1265, height: 1420 })
assert.deepEqual({ ...mapClientRect(
  { at: [-1275, 30], size: [1265, 700] },
  { x: -1285, y: 10, scale: 2 }) },
  { x: 10, y: 20, width: 1265, height: 700 })

// Flight endpoints are exact: the first frame covers the real window and the
// last frame covers its slot, with linear interpolation of the eased progress.
const source = { x: 10, y: 20, width: 2540, height: 1420 }
const target = { x: 12, y: 400, width: 308, height: 210 }
assert.deepEqual({ ...interpolateRect(source, target, 0) }, source)
assert.deepEqual({ ...interpolateRect(source, target, 1) }, target)
assert.deepEqual({ ...interpolateRect(source, target, 0.5) },
  { x: 11, y: 210, width: 1424, height: 815 })

console.log("ok")
