### How CLAUDE.md files load

Claude Code loads `CLAUDE.md` and `CLAUDE.local.md` from your current working directory and the directories above it. If you start in `/app`, put your instructions in `/app/CLAUDE.md` instead of `/CLAUDE.md`, because Claude Code skips the filesystem root when it checks parent directories.

All discovered files are concatenated into context rather than overriding each other. Across the directory tree, content is ordered from the highest directory down to your working directory, so instructions closer to where you launched Claude are read last. Within each directory, `CLAUDE.local.md` is appended after `CLAUDE.md`, so your personal notes are the last thing Claude reads at that level.

Claude also discovers `CLAUDE.md` and `CLAUDE.local.md` files in subdirectories under your current working directory. Instead of loading them at launch, Claude Code loads each one once Claude reads, writes, or edits another file in that subdirectory. Reading includes viewing the file with a Bash command that [counts as a read](https://code.claude.com/docs/en/tools-reference.md#edit-tool-behavior), such as `cat` or `head` on a single file. For files inside a worktree under `.claude/worktrees/`, see [Isolate subagents with worktrees](https://code.claude.com/docs/en/worktrees.md#isolate-subagents-with-worktrees).

For example, if your repository is `shop/` and you start Claude Code in `shop/api/`, the files load at two different times:

* **At launch**: Claude Code loads the repository-wide `shop/CLAUDE.md` first, then `shop/api/CLAUDE.md`, then your personal notes in `shop/api/CLAUDE.local.md`.
* **Later**: Claude Code loads `shop/api/tests/CLAUDE.md` once Claude reads, writes, or edits another file in `tests/`.

This diagram shows where each of those files is and when it loads:

![Diagram of nested directories shop, api, and tests. Starting in api loads three files at launch, top directory first. The file in tests loads once Claude reads, writes, or edits a file there.](https://mintcdn.com/claude-code/ZNZmIlCWqdNcjk7m/images/claude-md-load-order.svg?fit=max\&auto=format\&n=ZNZmIlCWqdNcjk7m\&q=85\&s=1536891041de9e323ea3387fe592a716)

If you work in a large monorepo where other teams' CLAUDE.md files get picked up, use [`claudeMdExcludes`](#exclude-specific-claude-md-files) to skip them. For the full layout of root and per-directory CLAUDE.md files and rules, see [Monorepos and large repos](https://code.claude.com/docs/en/large-codebases.md).

Block-level HTML comments (`<!-- maintainer notes -->`) in CLAUDE.md files are stripped before the content is injected into Claude's context. Use them to leave notes for human maintainers without spending context tokens on them. Comments inside code blocks are preserved. When you open a CLAUDE.md file directly with the Read tool, comments remain visible.

#### Load from additional directories

The `--add-dir` flag gives Claude access to additional directories outside your main working directory. By default, CLAUDE.md files from these directories are not loaded.

To also load memory files from additional directories, set the `CLAUDE_CODE_ADDITIONAL_DIRECTORIES_CLAUDE_MD` environment variable:

```bash theme={null}
CLAUDE_CODE_ADDITIONAL_DIRECTORIES_CLAUDE_MD=1 claude --add-dir ../shared-config
```

The inline form sets the variable for that one launch in Bash or Zsh. To keep it on for every session, add it to the `env` block in `~/.claude/settings.json` as shown in [Set environment variables](https://code.claude.com/docs/en/env-vars.md#set-environment-variables).

With the variable set, Claude Code loads the additional directory's `CLAUDE.md`, `.claude/CLAUDE.md`, `CLAUDE.local.md`, and `.claude/rules/*.md` files except rules that set a [`paths` field](#path-specific-rules). `CLAUDE.local.md` is skipped if you exclude `local` from [`--setting-sources`](https://code.claude.com/docs/en/cli-reference).
