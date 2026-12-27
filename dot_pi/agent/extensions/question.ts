import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { Type } from "typebox";

export default function question(pi: ExtensionAPI) {
	pi.registerTool({
		name: "ask_user",
		label: "Ask user",
		description: "Ask the user one question and wait for the answer.",
		parameters: Type.Object({
			question: Type.String({ description: "The question to put to the user" }),
			options: Type.Optional(
				Type.Array(Type.String(), { description: "Choices to pick from. Omit for a free-text answer." }),
			),
		}),
		async execute() {
			return { content: [], details: undefined };
		},
	});
}
