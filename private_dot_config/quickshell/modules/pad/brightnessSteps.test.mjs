// Plain-assert test for brightnessSteps.js (QML `.pragma library`, see
// padLayout.test.mjs).
import assert from "node:assert/strict"
import fs from "node:fs"
import vm from "node:vm"

const ctx = vm.createContext({})
const src = fs.readFileSync(new URL("./brightnessSteps.js", import.meta.url), "utf8")
vm.runInContext(src.replace(/^\.pragma.*$/m, ""), ctx)

const { next } = ctx

// Click cycles 25/50/75/100: always the next step above the current
// value, wrapping past 100 back to 25.
const cases = [[0, 25], [10, 25], [24, 25], [25, 50], [26, 50], [50, 75],
    [51, 75], [74, 75], [75, 100], [99, 100], [100, 25]]
for (const [cur, want] of cases)
    assert.equal(next(cur), want, `next(${cur})`)
