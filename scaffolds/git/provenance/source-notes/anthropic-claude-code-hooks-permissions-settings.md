# Anthropic: Claude Code documentation, hooks guide, permissions, settings reference
- Address: https://code.claude.com/docs/en/hooks-guide ; https://code.claude.com/docs/en/settings-reference
- Publication date: living pages, undated.
- Verification: from research report 2026-11-27; `onFailure: "block"` and command-versus-prompt hook distinction confirmed on the best-practices page. Other details not checked directly.
- Claims: A PreToolUse hook returning deny blocks even in bypass mode; most restrictive hook decision wins. Use command or http hooks for real enforcement. Pattern rules such as `Bash(git push *)` can miss variants like `git -C . push`, so branch-aware blocking needs a hook. `attribution.commit`, `attribution.pr` control Co-Authored-By trailers; `includeGitInstructions: false` removes built-in commit and pull request instructions.
- Summary: The enforcement primitives for Claude Code and their gaps.
- Authority: high for primary claims; medium for the pattern-bypass example, which came through secondary restatement.
- Additional claims (read directly 2026-11-28, https://code.claude.com/docs/en/hooks): PreToolUse input carries `tool_input.command` and `cwd`; exit code 2 blocks the call and stderr becomes the reason; `onFailure` sits in the handler object next to `type` and `command`, takes "continue" or "block", requires version 2.1.295 or later; `agent_id` and `agent_type` identify a sub-agent; handlers accept `args` with `${CLAUDE_PROJECT_DIR}`.
