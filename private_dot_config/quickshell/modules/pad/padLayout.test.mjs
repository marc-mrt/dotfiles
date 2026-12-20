// Plain-assert test for padLayout.js (QML `.pragma library`, see searchScore.test.mjs).
import assert from "node:assert/strict"
import fs from "node:fs"
import vm from "node:vm"

const ctx = vm.createContext({})
const src = fs.readFileSync(new URL("./padLayout.js", import.meta.url), "utf8")
vm.runInContext(src.replace(/^\.pragma.*$/m, ""), ctx)
const { compute } = ctx

const m = { gap: 14, tileSide: 360, stripTile: 72, stripOffset: 32, clockGap: 36,
    clockBlockH: 175, contentLeft: 372 }

for (const [w, h] of [[2560, 1440], [1920, 1080], [3840, 2160]]) {
    const L = compute(w, h, m)
    // cluster is 2x2 squares and sits inside the content area, left of nothing it overlaps
    assert.equal(L.cluster.width, 2 * 360 + 14)
    assert.equal(L.cluster.height, L.cluster.width)
    assert.ok(L.cluster.x >= m.contentLeft, "cluster clears the window column")
    // r3: the whole composition (cluster + rail, the Power/Reboot column
    // included) is centred on the screen itself — the window column is a
    // transient overlay, not part of the visual group.
    const right = L.rail.x + L.rail.width
    assert.ok(Math.abs(L.cluster.x - (w - right)) < 1e-6, "composition centred on screen")
    // rail: four squares exactly fill the cluster height
    assert.equal(L.rail.height, L.cluster.height)
    assert.equal(L.rail.width * 4 + 3 * 14, L.cluster.height)
    // strip: 7 square tiles + 6 gaps (r5 adds Games); (round 2: the 3-tile brightness
    // slider became a 1-tile card)
    assert.equal(L.strip.width, 7 * m.stripTile + 6 * m.gap)
    // strip: under the cluster at the offset; centred on the composition
    // centre (asserted above), no longer on the cluster alone (r3)
    assert.equal(L.strip.y, L.cluster.y + L.cluster.height + 32)
    // clock: clockGap above the cluster
    assert.equal(L.clock.y + L.clock.height + 36, L.cluster.y)
    // r3 fix (Marc: "consider all widgets to align"): clock/date/dots and
    // strip are centred on the composition centre — the screen centre —
    // not on the cluster alone.
    assert.ok(Math.abs(L.clock.x + L.clock.width / 2 - w / 2) < 1e-6, "clock centred on composition")
    assert.ok(Math.abs(L.strip.x + L.strip.width / 2 - w / 2) < 1e-6, "strip centred on composition")
    // whole stack (clock..strip) vertically centred on screen
    const top = L.clock.y, bottom = L.strip.y + L.strip.height
    assert.ok(Math.abs(top - (h - bottom)) < 1e-6, "stack centred")
    // panel rect = cluster + rail wide, down to strip bottom
    assert.equal(L.panel.x, L.cluster.x)
    assert.equal(L.panel.width, right - L.cluster.x)
    assert.equal(L.panel.height, bottom - L.cluster.y)
}
