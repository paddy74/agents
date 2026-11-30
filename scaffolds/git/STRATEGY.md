# Base Git branching strategy and agent rules

Version 1.0, 2026-11-29. Provenance and rationale: `provenance/knowledge-base.md`. Source notes: `provenance/source-notes/`. Tested 2026-11-29 in Windows Subsystem for Linux 2 (Ubuntu) with Claude Code and GitHub.

## Purpose
A reusable starting point for any Git repository worked on by people and coding agents. It is host-agnostic and harness-agnostic. Projects extend it; they do not edit the base.

Parts:
- `scaffold/AGENTS.md`: the Git section for a project AGENTS.md. This is the only text an agent reads.
- `scaffold/.claude/`, `scaffold/.githooks/`: the local enforcement, as harness settings and Git hooks.
- `github/`: the host requirements and the GitHub rulesets.
- `scripts/`: initialization scripts that set all of this up in a repository.
- This file: the model, the reasons, setup, and extension points. Agents do not need to read it.

## Enforcement layers
Instruction text is advisory: the model decides whether a rule applies. A rule that must never be broken is also enforced at the lowest layer every actor passes through.

| Layer | What it is | Applies to | Files |
|---|---|---|---|
| 0. Instructions | AGENTS.md Git section | Every harness that reads AGENTS.md | `scaffold/AGENTS.md` |
| 1. Harness | Claude Code permission rules and a `PreToolUse` guard hook | Claude Code sessions and sub-agents | `scaffold/.claude/` |
| 2. Git hooks | `pre-commit`, `commit-msg`, `pre-push` | Every tool and person on the machine | `scaffold/.githooks/` |
| 3. Server | Protected branch requirements on the host | Everything that reaches the remote | `github/` |

The user may bypass layer 2 deliberately with `--no-verify`. Layer 1 blocks agents from doing the same.

## Branch model

| Branch | Created from | Merges into | Created by | Lifetime | Merge method |
|---|---|---|---|---|---|
| `main` | repository start | none | repository setup | permanent | receives promotions and hotfixes only |
| `dev` | `main` | `main` (promotion) | user | permanent | receives squash merges and orchestrator integration commits; promoted by merge commit or fast-forward |
| `integration/<name>` | `dev` | `dev` (by the user) | user only | bounded by its recorded scope | receives squash merges and orchestrator integration commits; merged into `dev` by merge commit |
| `<type>/<description>` task branch | an integration branch | the same integration branch | agent or user | one day of work | squash |
| `experiment/<topic>-<variant>` | an integration branch | never | agent or user | until the user decides | none; rebuilt on a task branch |
| `hotfix/<description>` | `main` | `main`, then `main` into `dev` | user only; the orchestrator commits and pushes on it only when the user names it | hours | merge commit |
| `release/<major>.<minor>` (extension) | `main` at a release tag | never | user only | while that version is supported | fixes copied from `main` |

Task branch types are the Conventional Commits types: `feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `test`, `build`, `ci`, `chore`, `revert`. Harness-imposed names such as `worktree-<name>` (Claude Code) and `copilot/<name>` (GitHub Copilot) are allowed as task branches.

```mermaid
gitGraph
  commit id: "scaffold"
  branch dev
  checkout dev
  branch feat/42-login
  commit id: "add form"
  commit id: "add validation"
  checkout dev
  merge feat/42-login id: "squash: feat(auth)"
  branch experiment/cache-a
  commit id: "try a"
  checkout dev
  branch fix/7-timeout
  commit id: "fix timeout"
  checkout dev
  merge fix/7-timeout id: "squash: fix(api)"
  checkout main
  merge dev id: "promotion" tag: "v1.0.0"
```

Task merges into `dev` are squash merges. The diagram tool draws them as merge commits. The experiment branch never merges.

## Flows

Task. The orchestrator cuts a task branch from the target integration branch, a sub-agent works on it in its own worktree, the branch is rebased onto its integration branch, an independent reviewer sub-agent reviews it, the integration branch checks pass, and the orchestrator squash-merges it.

Experiments. Competing experiments start from the same commit, with criteria and a cap set by the user. The user picks a direction or a combination. An agent rebuilds the chosen design on a task branch under all rules. Discarded experiments are tagged `archive/experiment/<topic>-<variant>` and deleted. Option per project: "Merging a winning experiment: on" lets a winner merge directly when it was declared full-rules before the agents started.

Promotion. The user promotes a validated commit of `dev` to `main` after the promotion checks and the user's sign-off. Never squash. On GitHub, use a merge commit: GitHub has no fast-forward option for pull requests, and its rebase merge creates new commit identifiers, which would make `main` diverge from `dev`. Locally, `git merge --ff-only` or `git merge --no-ff` both work. The user tags `v<major>.<minor>.<patch>` on `main`.

Review rounds. An integration branch deploys to a review environment so users or clients review a batch of changes, typically a major version or a large refactor. When the user enables pre-release tags for a version, each round is tagged `v<version>-rc.<number>`. Merging continues during a round. The user promotes the reviewed commit, not the newest one; on GitHub, open the promotion pull request from a branch created at the reviewed tag.

Fixes. A fix lands on `dev` and ships with the next promotion. For a production emergency the user branches `hotfix/<description>` from `main`, merges it, tags a patch release, and merges `main` into `dev` the same day.

Environments. A branch maps to an environment (`dev` to review or staging, `main` to production). Environment differences live in configuration, never in commits on a branch.

## Project shapes
Declared in the AGENTS.md "Project settings" block.
- Small or narrowly scoped: `main` only. Set "Integration branches: none"; task branches are cut from `main` and only the user merges them, by squash. On the host, `main` then allows squash merges only. In no-push mode the user squash-merges locally and commits with `--no-verify`, because `pre-commit` refuses commits on `main`.
- Default: `main` and `dev`.
- Large: `main`, `dev`, and user-created `integration/<name>` branches, each with a recorded scope and exit condition, merging `dev` in at least daily.

## Remote modes
Pick one per project. The AGENTS.md section and the enforcement files each have a variant per mode. Paste in or install one; never both.
- Push allowed: agents push only their own task and experiment branches, open pull requests, and merge on the host. The orchestrator may also push its own integration commits to its integration branch, fast-forward only. Only the user creates integration branches on the remote.
- No push: agents never push. Merges happen locally. The orchestrator may commit integration work directly to an integration branch. The user pushes.

## Setup checklist
The scripts in `scripts/` do steps 1 to 4 and, with the GitHub option, step 6. See `README.md`. By hand:
1. Copy `scaffold/AGENTS.md` into the project as AGENTS.md, or paste its Git section into an existing AGENTS.md. Fill in "Project settings". Keep one "Remote" variant. Remove any older Git lines from the file, such as "Never push" or "Never commit to the main branch", so no rule contradicts the section.
2. Do not add a `CLAUDE.local.md`: it stops Claude Code from loading AGENTS.md unless the "Project instructions" setting reads both.
3. Copy `scaffold/.claude/settings.<mode>.json` to `.claude/settings.json` (merge with existing settings; it sets `worktree.baseRef` to `"head"` so sub-agent worktrees start from the orchestrator's integration branch, not from `main`) and `scaffold/.claude/hooks/git-guard.sh` to `.claude/hooks/`.
4. Copy `scaffold/.githooks/` to `.githooks/`. Rename the chosen `pre-push.<mode>` to `pre-push` and remove the other. Add the lines of `scaffold/.gitignore` and `scaffold/.gitattributes` to the project's files. Run `git config core.hooksPath .githooks` in each clone. On Windows, stage the hooks with `git add --chmod=+x` so they stay executable on Linux clones.
5. Add the integration branch checks to `.githooks/pre-commit` where it says "Project checks"; the rule "when the integration branch checks pass" depends on it. Add a pull request title check to the integration branch checks on the host, because a squash merge made on the host never runs the local `commit-msg` hook.
6. Apply `github/requirements.md` on the host, in either mode. On GitHub, import the rulesets in `github/rulesets/`.
7. Test: on a scratch clone, try a commit on `main`, a push to `dev`, a bad commit message, and `--no-verify` from Claude Code. Each must be refused.

## Known enforcement gaps
- Layer 2 cannot tell a person from an agent. It guards everyone against accidents; the user bypasses it deliberately.
- Layers 1 and 2 exist only where installed. Other harnesses (Codex, Cursor, GitHub Copilot) get layer 0 and layer 2; they can still use `--no-verify`. Layer 3 is the backstop in push-allowed mode. In no-push mode there is no backstop for other harnesses beyond their own sandboxing.
- Layer 3 can only distinguish agents from the user when agents push with their own identity (a GitHub App, preferred, or a separate machine account; a token from the user's own account is still the user). With the user's own credentials, the server sees one actor, and "only the user promotes" rests on layers 0 to 2.
- Integration branches accept direct pushes so the orchestrator can push integration work. With a single identity, the server cannot stop another agent or harness from pushing to them; it still refuses force pushes and deletion. Layer 1 refuses integration branch pushes from Claude Code sub-agents.
- Integration branches have no required checks on the server, because required checks refuse direct pushes of new commits. The checks still run; `main` keeps its required checks, so nothing reaches production unchecked.
- Command-pattern rules match command text, not intent. The guard hook parses commands, follows `checkout` and `switch` within one command line, and queries the host for a pull request's target, but it can be fooled by unusual quoting, shell grouping, or scripts that call Git. The Git hooks check the real branch and refs.
- The guard treats any Claude Code session without a sub-agent identifier as the orchestrator. A lone session can therefore commit any change to `dev`; "integration work only" is enforced by the instructions and by the user's promotion review.
- Worktrees isolate files, not permissions. Keep layer 3 on.
- Layer 3 depends on the host plan. On GitHub, private repositories need GitHub Pro, Team, or Enterprise Cloud for rulesets to be enforced; on GitHub Free only public repositories get layer 3.

## Extensions
Add, never edit the base.
- Language and framework: add commands and checks to the project AGENTS.md and to the Git hook checks. Nested AGENTS.md files cover subdirectories; Claude Code also reads `.claude/rules/` with `paths:` filters.
- Multi-version software: enable `release/<major>.<minor>` branches. Cut them late, from a release tag. Fix on `main` first, then copy the fix with `git cherry-pick -x`. Never merge a release branch back.
- Secret scanning: add a scanner to `pre-commit` and enable the host's push protection.
- Signed commits: add a host rule when the organization requires it. GitHub Copilot needs a bypass for it.
- Other hosts: write an adapter from `github/requirements.md`.
- Procedures with side effects (promotion, release): put them in a skill that only the user can start.

## Requirements this draft added
Each was not stated by the user. Basis in brackets.
- `integration/<name>` prefix for feature integration branches [my default].
- `experiment/<topic>-<variant>` and `archive/experiment/...` tag names [Fowler's experimental branch pattern; names are my default].
- `hotfix/<description>` prefix [Git Flow naming].
- First line of a commit message at most 72 characters [my default; Conventional Commits sets no limit].
- Task branch merged within one day of work [DevOps Research and Assessment program].
- Rebase the task branch onto its integration branch before merging [my default; keeps the squash diff current].
- Ask before any tag [my default].
- `pre-commit` refuses staged `.env` files and private key files [my default; no dependency needed].
- Git hooks in `.githooks/` activated with `core.hooksPath` [Git documentation; no hook manager dependency].
- Promotion on GitHub by merge commit [GitHub merge methods documentation].
- Only the user merges a feature integration branch into `dev` [my default].
- The orchestrator commits on and pushes a hotfix branch only when the user names it; sub-agents never do [user decision].
- `pre-merge-commit` refuses merge commits on `main` [my default; promotions go through pull requests].
- `worktree.baseRef` set to `"head"` [Claude Code worktree documentation].
- Only the orchestrator pushes tags: archive and pre-release tags, never release tags [user decision].

## Maintenance
- Branching model: review yearly.
- Agent rules and enforcement: review quarterly and after a major harness or model release. Remove rules a newer model no longer needs.
