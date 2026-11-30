# Anthropic: Claude Code documentation, "How Claude remembers your project"
- Address: https://code.claude.com/docs/en/memory
- Publication date: living page, undated; read 2026-11-27.
- Verification: read directly by main session 2026-11-27.
- Claims: Keep each CLAUDE.md under about 200 lines. CLAUDE.md is guidance, not enforced; use a PreToolUse hook or managed `permissions.deny` to block. Claude Code (version 2.1.277 or later) reads AGENTS.md when no CLAUDE.md, `.claude/CLAUDE.md`, or CLAUDE.local.md exists in the working directory or above; the "Project instructions" setting can read both. It does not read AGENTS.local.md, AGENTS.override.md, or `.agents/`. `@AGENTS.md` in a CLAUDE.md imports it; symbolic links break on Windows clones without symlinks enabled. Adding a CLAUDE.local.md stops AGENTS.md loading by default. `.claude/rules/` files with `paths:` load only for matching files.
- Summary: Mechanics for making AGENTS.md the portable base with a thin CLAUDE.md adapter.
- Authority: high. Vendor's primary documentation.
