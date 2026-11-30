# Git scaffold

Base Git and GitHub rules for repositories worked on by people and coding agents. Version 1.0, 2026-11-29. Scope: Git and GitHub only. Language, framework, and project checks are placeholders that each project fills in.

## Layout

| Path | Contents |
|---|---|
| `STRATEGY.md` | The branching model, flows, setup by hand, known gaps, and every requirement added beyond the user's own. |
| `scaffold/` | The files that go into a project: `AGENTS.md`, `.claude/`, `.githooks/`, `.gitignore`, `.gitattributes`. |
| `github/` | Host requirements (`requirements.md`) and the GitHub rulesets (`rulesets/`). |
| `scripts/` | `init-git-scaffold.sh` (Bash) and `init-git-scaffold.ps1` (PowerShell). |
| `provenance/` | Research, decisions, and review. Not needed to use the scaffold. |

## Use 1: copy the whole scaffold

Copy the contents of `scaffold/` into the project root, then follow "Setup checklist" in `STRATEGY.md`. In short: keep one remote variant of `.claude/settings.<mode>.json` and `.githooks/pre-push.<mode>` and rename it, fill in "Project settings" in `AGENTS.md`, and run `git config core.hooksPath .githooks`.

## Use 2: copy only the AGENTS.md rules

Copy `scaffold/AGENTS.md`, or paste everything below its comment block into an existing AGENTS.md. Keep one "Remote" section, fill in "Project settings", and remove any older Git rules that contradict it. Without the hooks, every rule is advisory: the agent decides whether to follow it.

## Use 3: run the initialization script

From the folder to set up, or with a target folder:

```bash
scaffolds/git/scripts/init-git-scaffold.sh --dry-run
scaffolds/git/scripts/init-git-scaffold.sh --target ~/Projects/new-app --remote-mode push-allowed --github
```

```powershell
scaffolds\git\scripts\init-git-scaffold.ps1 -DryRun
scaffolds\git\scripts\init-git-scaffold.ps1 -Target E:\Projects\new-app -RemoteMode push-allowed -GitHub
```

| Bash option | PowerShell parameter | Default | Effect |
|---|---|---|---|
| `--target <folder>` | `-Target` | current folder | Folder to set up; created if missing. |
| `--remote-mode <mode>` | `-RemoteMode` | `no-push` | `push-allowed` or `no-push`: picks the settings file, the `pre-push` hook, and the "Remote" section. |
| `--shape <shape>` | `-Shape` | `main-dev` | `main-dev` creates `dev`; `main-only` sets "Integration branches: none" and squash-only merges on `main`. |
| `--integration-checks <text>` | `-IntegrationChecks` | `lint, unit tests` | "Project settings" value. |
| `--promotion-checks <text>` | `-PromotionChecks` | `full test suite, deployment to the review environment` | "Project settings" value. |
| `--promotion-cadence <text>` | `-PromotionCadence` | `at releases` | "Project settings" value. |
| `--review-role <text>` | `-ReviewRole` | `the user` | "Project settings" value. |
| `--pre-release <version or off>` | `-PreRelease` | `off` | "Project settings" value. |
| `--merge-winning-experiment <on or off>` | `-MergeWinningExperiment` | `off` | "Project settings" value. |
| `--github` | `-GitHub` | off | Creates the GitHub repository after a confirmation, pushes `main` and `dev` if they exist, and applies the rulesets. |
| `--owner <owner>` | `-Owner` | signed-in user | GitHub owner. |
| `--name <name>` | `-Name` | folder name | GitHub repository name: letters, digits, `.`, `_`, `-`. A folder name with spaces needs this option. |
| `--visibility <private or public>` | `-Visibility` | `private` | GitHub visibility. |
| `--dry-run` | `-DryRun` | off | Prints the plan and changes nothing. |

Behavior:
- Changes nothing and exits with an error if any scaffold file already exists, if `core.hooksPath` is already set to another folder, if the target is a file, if the target is or would be inside another repository, or if the project's ignore rules would ignore a scaffold file.
- In an existing repository, also changes nothing and exits with an error if there are staged or unstaged changes, a rebase, merge, cherry-pick, revert, bisect, or patch application is in progress, or `HEAD` is detached. Untracked files do not block it and are left alone.
- If only `AGENTS.md` exists, writes the Git section to `AGENTS.git.md` with a warning and continues. Merge it into `AGENTS.md` afterwards: agents do not read `AGENTS.git.md`.
- Adds missing lines to an existing `.gitignore` and `.gitattributes` instead of treating them as conflicts.
- New repository, or one with no commits: commits the scaffold on `main` and creates `dev`. Repository with commits: stages the scaffold and leaves the commit to you, on a task branch; `dev`, if created, starts from `main` without the scaffold until you merge it. Warns if the repository has no `main` branch.
- With the GitHub option: if `origin` already exists, skips creation and applies the rulesets to it; otherwise asks for confirmation before creating the repository. Warns when the repository is private on GitHub Free, where rulesets are not enforced. Rulesets that already exist by name are skipped. A failed GitHub step does not undo the local setup; the script finishes and prints the command to complete that step by hand.
- Needs `git`. The GitHub option also needs `gh`, signed in.

Tested: the Bash script in 17 scenarios on Ubuntu, with GitHub calls through a stand-in for `gh`, after an independent review (`provenance/reviews/review-scripts.md`). The PowerShell script is not yet tested; it is written for Windows PowerShell 5.1 and PowerShell 7.
