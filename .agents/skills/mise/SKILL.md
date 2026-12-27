---
name: mise
description: How to prepare a chezmoi dotfiles worktree and what proves a change in it.
---

## Install
None — no dependency install; the chef detector found no recognized manifest. Verify with `sh ~/.claude/skills/dev-worktree-toolkit/scripts/detect.sh <worktree>`.

## Services
None.

## Check
- `chezmoi --source <worktree> apply --dry-run` (add `--exclude=scripts,externals` to skip network and scripts).
- `chezmoi --source <worktree> managed` to see what the branch manages.
- `node .agents/checks/question-tool.mjs` checks Pi's `ask_user` tool with a fake `pi` and `ctx` (needs `pi` on PATH; no session, no model).
- No CI workflow, Makefile, pre-commit hook or test suite.

## Gate
```
chezmoi --source <worktree> apply --dry-run
node <worktree>/.agents/checks/question-tool.mjs
```
No pre-commit hook is configured and no dependency install is needed.

## Standards
`dot_agents/AGENTS.md` — pragmatic first-principles, systems over symptoms, speed plus quality (imported by `/home/marc/.agents/AGENTS.md`).
`dot_claude/CLAUDE.md` — draft PRs; imports AGENTS.md.
`README.md` — repo purpose and chezmoi bootstrap.
