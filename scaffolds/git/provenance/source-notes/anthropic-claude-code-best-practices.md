# Anthropic: Claude Code documentation, "Best practices"
- Address: https://code.claude.com/docs/en/best-practices
- Publication date: living page, undated; read 2026-11-27. Replaces the April 2025 engineering blog post.
- Verification: read directly by main session 2026-11-27.
- Claims: Every instruction is either non-deterministic (prompt, CLAUDE.md, skills; no guarantee) or deterministic (hooks, deny rules, managed settings; applied every time). "Who has the last word" is branch protection and a person approving the merge. Only write down what the agent cannot find by reading the repository. Adding emphasis such as IMPORTANT "probably won't fix it"; the file is too long or the rule belongs in a hook. Deny rules hold in every permission mode; rules match tool calls, not intent. Keep the enforced set small. Before unattended runs, protect main with a branch rule the task cannot bypass. Worktrees via `claude -w`, `.worktreeinclude` for gitignored files. Haiku suits simple subagent jobs.
- Summary: Anthropic's own split between advisory text and enforcement, and its case for short instruction files.
- Authority: high. Vendor's primary, current documentation.
