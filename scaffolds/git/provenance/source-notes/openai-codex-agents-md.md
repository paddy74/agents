# OpenAI: Codex "Custom instructions with AGENTS.md"
- Address: https://developers.openai.com/codex/guides/agents-md
- Publication date: living page, 2026.
- Verification: from research report.
- Claims: Reads a global `~/.codex/AGENTS.md`, then one file per directory from the repository root down; `AGENTS.override.md` takes precedence per level. Stops adding files past `project_doc_max_bytes`, default 32 kibibytes.
- Summary: Design the base file well under 32 kibibytes or Codex silently truncates.
- Authority: high.
