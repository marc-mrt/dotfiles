// Plain-assert test for columnStagger.js. The file is a QML `.pragma library`
// (no `export`), so evaluate its source in a vm context and read the
// top-level functions back off it.
import assert from "node:assert/strict"
import fs from "node:fs"
import vm from "node:vm"

const ctx = vm.createContext({})
const src = fs.readFileSync(new URL("./columnStagger.js", import.meta.url), "utf8")
vm.runInContext(src.replace(/^\.pragma.*$/m, ""), ctx)
const { entryDelay, exitDelay, exitTotal, mapClientRect, interpolateRect,
  workspaceBounds, planList } = ctx

// Entry delay: top slot starts first after the source hold, the cascade
// steps down, and its cap bounds even a busy workspace.
assert.equal(entryDelay(0), 0)
assert.ok(entryDelay(1) > entryDelay(0), "cascade grows with index")
assert.equal(entryDelay(7), entryDelay(6), "cap: extra slots stop pushing later")
assert.ok(entryDelay(99) <= ctx.ENTRY_MAX_MS, "cap bounds the cascade")

// Exit: reversed cascade (bottom slot leaves first), single slot immediate.
assert.equal(exitDelay(0, 1), 0)
const n = 4
const delays = Array.from({ length: n }, (_, i) => exitDelay(i, n))
assert.equal(delays[n - 1], 0, "last slot leaves first")
assert.ok(delays[0] > delays[n - 1], "first slot leaves last")
for (let i = 1; i < n; i++)
  assert.ok(delays[i - 1] > delays[i], `reversed order at ${i}: ${delays}`)

// Hard deadline: every return flight finishes before the entries start their
// exit fade, and the close hold keeps the pad mapped through both phases.
assert.ok(ctx.ENTRY_HOLD_MS >= 100,
  "source pose survives long enough for the first captured frame")
// r6 (Marc): each direction 100 ms shorter than r4 (open 620, close 460).
assert.equal(ctx.ENTRY_HOLD_MS + ctx.ENTRY_MAX_MS + ctx.SLIDE_MS, 520)
assert.equal(ctx.EXIT_SPAN_MS + ctx.ENTRY_FADE_MS, 360)
assert.ok(ctx.HOLD_MS >= ctx.EXIT_SPAN_MS + ctx.ENTRY_FADE_MS + 20)
for (const count of [1, 2, 3, 4, 5, 8, 12, 30]) {
  const total = exitTotal(count)
  assert.ok(total <= ctx.EXIT_SPAN_MS,
    `count ${count}: total ${total} must fit the return-flight span`)
  assert.ok(total >= ctx.SLIDE_MS, `count ${count}: total ${total} keeps the full slide`)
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

// ── Workspace list (r4 W1) ─────────────────────────────────────────────

// Bounding box of a workspace's windows: the union of their rects (the
// switcher's windowBounds idea), null when the workspace holds none.
assert.deepEqual({ ...workspaceBounds([
  { at: [10, 10], size: [766, 1420] },
  { at: [786, 10], size: [1764, 1420] }
]) }, { minX: 10, minY: 10, w: 2540, h: 1420 })
assert.equal(workspaceBounds([]), null)

// planList lays the switcher-style entries out as one vertical column.
const opts = {
  x: 12, entryWidth: 308, cardPad: 16, captionGap: 6, captionH: 22,
  canvasMaxH: 150, entryGap: 14, containerH: 1440, tileGap: 6
}
const ws = (at, size) => ({ at: at, size: size })
const groups = [
  { wsId: 2, windows: [ws([10, 10], [766, 1420]), ws([786, 10], [1764, 1420])] },
  { wsId: 1, windows: [ws([10, 10], [2540, 1420])] }
]
const plan = planList(groups, 2, { x: 0, y: 0 }, opts)

// One entry per workspace, ascending, the focused one active.
assert.deepEqual([...plan.entries.map(e => e.wsId)], [1, 2])
assert.deepEqual([...plan.entries.map(e => e.active)], [false, true])
// Column is left-anchored at opts.x with the full entry width.
for (const e of plan.entries) {
  assert.equal(e.x, 12)
  assert.equal(e.width, 308)
}
// Both workspaces span the same 2540x1420 bounds, so both canvases hit the
// same fit: height-capped at canvasMaxH, width scaled to match.
const innerW = opts.entryWidth - 2 * opts.cardPad // 276
const fitScale = Math.min(innerW / 2540, opts.canvasMaxH / 1420)
for (const e of plan.entries) {
  assert.ok(Math.abs(e.canvasW - 2540 * fitScale) < 0.01, `canvasW ${e.canvasW}`)
  assert.ok(Math.abs(e.canvasH - opts.canvasMaxH) < 0.01, `canvasH ${e.canvasH}`)
}
// Entries stack top-to-bottom, vertically centred in the container.
const entryH = opts.cardPad + opts.canvasMaxH + opts.captionGap + opts.captionH
  + opts.cardPad // 210
const y0 = (opts.containerH - (2 * entryH + opts.entryGap)) / 2 // 503
assert.ok(Math.abs(plan.entries[0].y - y0) < 0.01)
assert.ok(Math.abs(plan.entries[1].y - (y0 + entryH + opts.entryGap)) < 0.01)

// Copies: one per window, in workspace then reading order, slots inset by
// tileGap inside the entry's canvas at the workspace's fitted scale.
assert.equal(plan.copies.length, 3)
const e1 = plan.entries[0]
const c0 = plan.copies[0]
assert.equal(c0.client, groups[1].windows[0])
// Only the focused workspace's copies fly from the real window rects; other
// workspaces' windows are not on screen, so their copies start in the slot.
assert.equal(c0.flies, false)
assert.deepEqual({ ...c0.sourceRect }, { ...c0.slot })
assert.equal(plan.copies[1].flies, true)
assert.deepEqual({ ...plan.copies[1].sourceRect }, { x: 10, y: 10, width: 766, height: 1420 })
assert.ok(Math.abs(c0.slot.x - (e1.canvasX + opts.tileGap / 2)) < 0.01)
assert.ok(Math.abs(c0.slot.y - (e1.canvasY + opts.tileGap / 2)) < 0.01)
assert.ok(Math.abs(c0.slot.width - (2540 * fitScale - opts.tileGap)) < 0.01)
assert.ok(Math.abs(c0.slot.height - (1420 * fitScale - opts.tileGap)) < 0.01)
// Second workspace's copies land inside the second entry.
assert.equal(plan.copies[1].client, groups[0].windows[0])
assert.ok(plan.copies[1].slot.y > plan.entries[1].y)
assert.ok(plan.copies[1].slot.y < plan.entries[1].y + plan.entries[1].height)

// A focused workspace with no windows still gets an entry (so the accent
// never disappears), inserted in sort position with a full-box canvas.
const planEmpty = planList(
  [{ wsId: 1, windows: [ws([10, 10], [2540, 1420])] },
   { wsId: 3, windows: [ws([10, 10], [1265, 1420])] }],
  2, { x: 0, y: 0 }, opts)
assert.deepEqual([...planEmpty.entries.map(e => e.wsId)], [1, 2, 3])
assert.deepEqual([...planEmpty.entries.map(e => e.active)], [false, true, false])
assert.equal(planEmpty.entries[1].canvasW, innerW)
assert.equal(planEmpty.entries[1].canvasH, opts.canvasMaxH)
assert.equal(planEmpty.copies.length, 2)

// SwitcherState's workspace-0 bucket (windows it cannot place) is never
// listed — the old current-workspace-only column never showed it either.
const planWs0 = planList([{ wsId: 0, windows: [ws([0, 0], [100, 100])] }], 1,
  { x: 0, y: 0 }, opts)
assert.deepEqual([...planWs0.entries.map(e => e.wsId)], [1])
assert.equal(planWs0.copies.length, 0)

console.log("ok")
