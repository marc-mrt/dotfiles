// Plain-assert test for armMachine.js (QML `.pragma library`, see searchScore.test.mjs).
// Drives only the public functions: create(), click(), remaining().
import assert from "node:assert/strict"
import fs from "node:fs"
import vm from "node:vm"

const ctx = vm.createContext({})
const src = fs.readFileSync(new URL("./armMachine.js", import.meta.url), "utf8")
vm.runInContext(src.replace(/^\.pragma.*$/m, ""), ctx)
const { create, click, remaining } = ctx

// immediate actions (Lock, Suspend) run on the first click, leaving nothing armed
let r = click(create(), "lock", false, 1000)
assert.equal(r.effect, "lock")
assert.equal(r.state.armed, "", "immediate click leaves nothing armed")

// confirm actions (Reboot, Power off) arm on the first click and run nothing
r = click(create(), "reboot", true, 5000)
assert.equal(r.effect, "", "arming runs nothing")
assert.equal(r.state.armed, "reboot")
assert.equal(remaining(r.state, 5000), 1, "full ring at arm time")

// a second click inside the 3 s window runs it and leaves nothing armed
r = click(r.state, "reboot", true, 5000 + 2999)
assert.equal(r.effect, "reboot")
assert.equal(r.state.armed, "", "confirm click leaves nothing armed")
assert.equal(remaining(r.state, 5000 + 2999), 0)

// at the deadline the arm is gone and stays gone; a click then arms afresh
const first = click(create(), "poweroff", true, 1000)
assert.equal(remaining(first.state, 1000 + 3000), 0, "expired at the deadline")
assert.equal(remaining(first.state, 1000 + 4500), 0, "stays expired")
r = click(first.state, "poweroff", true, 1000 + 3000)
assert.equal(r.effect, "", "an expired arm does not run")
assert.equal(remaining(r.state, 1000 + 3000), 1, "re-armed from full")

// clicking a different confirm action moves the arm and runs nothing
r = click(first.state, "reboot", true, 1500)
assert.equal(r.effect, "")
assert.equal(r.state.armed, "reboot")
assert.equal(remaining(r.state, 1500), 1)
// and the displaced arm can no longer confirm
assert.equal(click(r.state, "poweroff", true, 2000).effect, "")

// an immediate action while armed disarms and runs at once
r = click(r.state, "suspend", false, 2000)
assert.equal(r.effect, "suspend")
assert.equal(r.state.armed, "")

// the ring drains linearly to zero at the deadline
const arm = click(create(), "poweroff", true, 0)
assert.equal(remaining(arm.state, 1500), 0.5)
assert.ok(remaining(arm.state, 2999) > 0 && remaining(arm.state, 2999) < 1)

console.log("ok")
