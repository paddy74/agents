# Anthropic: Claude Code documentation, worktrees
- Address: https://code.claude.com/docs/en/worktrees
- Publication date: living page, undated.
- Verification: `claude -w`, `.worktreeinclude`, cleanup behavior confirmed on best-practices page; branch name pattern and `worktree.baseRef` from research report only.
- Claims: `claude --worktree <name>` creates `.claude/worktrees/<name>/` on branch `worktree-<name>`. Subagents can declare `isolation: worktree`. Worktrees branch from the default branch unless `worktree.baseRef` is "head". Clean worktrees are removed automatically. A secondary changelog summary reports a July 2026 fix for subagents escaping worktree isolation (unverified).
- Summary: Worktrees are the standard isolation primitive for parallel agents, but a convenience boundary, not a security boundary.
- Authority: high (primary); the isolation-fix claim is low until verified.
