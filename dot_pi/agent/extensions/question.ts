import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { Type } from "typebox";

export default function question(pi: ExtensionAPI) {
	pi.registerTool({
		name: "ask_user",
		label: "Ask user",
		description: "Ask the user one question and wait for the answer.",
		promptSnippet: "Ask the user a question, with optional choices",
		parameters: Type.Object({
			question: Type.String({ description: "The question to put to the user" }),
			options: Type.Optional(
				Type.Array(Type.String(), { description: "Choices to pick from. Omit for a free-text answer." }),
			),
		}),
		// One dialog at a time.
		executionMode: "sequential",
		async execute(_toolCallId, { question, options }, signal, _onUpdate, ctx) {
			if (!ctx.hasUI) {
				throw new Error("Cannot ask: this run has no user interface. Decide without the user, or stop.");
			}
			const answer = options?.length
				? await ctx.ui.select(question, options, { signal })
				: await ctx.ui.input(question, undefined, { signal });
			const text =
				answer === undefined
					? "No answer: the user cancelled the prompt or it timed out."
					: `User answered: ${answer}`;
			return { content: [{ type: "text", text }], details: { answer } };
		},
	});
}
