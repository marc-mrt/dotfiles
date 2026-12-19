.pragma library

// Arm-and-confirm for the pad rail (tested by armMachine.test.mjs). Pure
// logic: time enters as `now` (ms) and Date is never read, so the test owns
// the clock and QML just samples it.
//
// Two kinds of action: immediate (Lock, Suspend) run on the first click;
// confirm (Reboot, Power off) arm on the first click and run on a second
// click inside CONFIRM_MS. A confirm click always leaves nothing armed, an
// expired arm counts as unarmed (so clicking after the deadline re-arms),
// and arming another action displaces the previous one.
//
// State is { armed, deadline }: the armed action id ("" = none) and the
// absolute ms at which the arm expires. click() returns { state, effect }
// where effect is the action id to run now or "" for none — the caller
// runs the action, the machine never does.

// How long an arm waits for its confirming click (spec user story 19).
var CONFIRM_MS = 3000

// Fresh state: nothing armed.
function create() {
    return { armed: "", deadline: 0 }
}

// Handle one click on action `id`; `confirm` false marks an immediate
// action. Returns { state, effect } — see header.
function click(state, id, confirm, now) {
    if (!confirm)
        return { state: create(), effect: id }
    if (state.armed === id && now < state.deadline)
        return { state: create(), effect: id }   // confirmed: run and clear
    return { state: { armed: id, deadline: now + CONFIRM_MS }, effect: "" }
}

// Remaining arm fraction for the draining ring: 1 just after arming, 0 at
// or past the deadline, 0 when nothing is armed.
function remaining(state, now) {
    if (state.armed === "" || now >= state.deadline)
        return 0
    return (state.deadline - now) / CONFIRM_MS
}
