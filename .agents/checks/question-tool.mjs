// Check for dot_pi/agent/extensions/question.ts: fake `pi` and `ctx`, no Pi
// session, no model. jiti and typebox are the ones Pi bundles.
import assert from "node:assert/strict";
import { execSync } from "node:child_process";
import { existsSync } from "node:fs";
import { createRequire } from "node:module";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";

const bin = execSync('readlink -f "$(command -v pi)"', { encoding: "utf8" }).trim();
// Nix wraps a shell script; an npm install links straight into the package.
const nixRoot = resolve(bin, "../../lib/node_modules/pi-monorepo/package.json");
const require = createRequire(existsSync(nixRoot) ? nixRoot : bin);
const { createJiti } = await import(require.resolve("jiti"));
const jiti = createJiti(import.meta.url, { alias: { typebox: require.resolve("typebox") } });

const extension = await jiti.import(
	fileURLToPath(new URL("../../dot_pi/agent/extensions/question.ts", import.meta.url)),
	{ default: true },
);
const tools = [];
extension({ registerTool: (tool) => tools.push(tool) });
assert.equal(tools.length, 1);

async function ask(params, { hasUI = true, reply } = {}) {
	const calls = [];
	const dialog = (kind) => async (title, extra) => {
		calls.push([kind, title, kind === "select" ? extra : undefined]);
		return reply;
	};
	const ctx = { hasUI, ui: { input: dialog("input"), select: dialog("select") } };
	try {
		const result = await tools[0].execute("id", params, undefined, undefined, ctx);
		return { calls, text: result.content[0]?.text };
	} catch (error) {
		return { calls, error: error.message };
	}
}

const typed = await ask({ question: "Name?" }, { reply: "blue" });
assert.equal(typed.text, "User answered: blue");
assert.deepEqual(typed.calls, [["input", "Name?", undefined]]);

const chosen = await ask({ question: "Which?", options: ["a", "b"] }, { reply: "b" });
assert.equal(chosen.text, "User answered: b");
assert.deepEqual(chosen.calls, [["select", "Which?", ["a", "b"]]]);

const headless = await ask({ question: "Name?" }, { hasUI: false, reply: "blue" });
assert.match(headless.error, /no user interface/i);
assert.deepEqual(headless.calls, []);

for (const params of [{ question: "Name?" }, { question: "Which?", options: ["a"] }]) {
	const cancelled = await ask(params, { reply: undefined });
	assert.equal(cancelled.text, "No answer: the user cancelled the prompt or it timed out.");
}

console.log("question tool: ok");
