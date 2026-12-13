## Git

### Terms
- **`main`:** always stable; holds the release tags `v<major>.<minor>.<patch>`. Only the user commits to, merges into, pushes or tags it.
- **Integration branch:** `dev`, or `dev/<name>` branches in its place (a repository has one or the other). It collects task branches until it is promoted. Only the user creates one.
- **Promotion:** merging an integration branch into `main`. User only.
- **Task branch:** one task, cut from an integration branch and squash-merged back within one day of work. Name it `<type>/<short-description>`, with the issue number when one exists (`feat/42-login-form`).
- **Experiment branch:** `experiment/<topic>-<variant>`. Exploratory; never merged.
- **Orchestrator:** the main agent session. It plans, starts sub-agents and merges task branches. Sub-agents commit only on task and experiment branches.
- **Integration checks:** the checks this file defines for the project (build, lint, tests and any others). If none are defined, ask the user.
- **Integration work:** resolving logical conflicts between merged task branches, fixing build or test failures from combining them, updating shared wiring (imports, registrations, configuration), back-merging `main`, and trivial fixes (spelling, grammar). It never adds a feature or changes behavior.

### Branches
- Until the user says otherwise, task branches, experiment branches and pull requests stay local. A local squash merge stands in for the pull request: its commit message is the pull request title and description, including the reviewer's result. Then delete the task branch with `git branch -D` (git sees a squash-merged branch as unmerged).
- Keep each local integration branch in sync with its remote: update it before cutting a task branch, and push it after each merge. Hold the push only while you intend to revise unpushed commits, and push before you report the work as done.
- If it is unclear which integration branch a task belongs on, or none exists, ask the user.
- Never rewrite a pushed commit on `main` or an integration branch, and never force-push those branches. You may rewrite unpushed integration-branch commits and your own task branch.
- Work in the main checkout. Use a separate worktree only when sub-agents work in parallel; a sub-agent rebases its branch onto the integration branch before handing it back.
- If the repository is in a state you did not expect (changes you did not make, a failed rebase or merge), stop and report. Discard nothing.

### Commits
- Conventional Commits 1.0.0, imperative mood, first line at most 72 characters. Allowed types are the standard set plus `merge`.
- Pull request titles use the same format. A hosted pull request title ends with ` (#N)`.
- One commit per coherent change, together with its tests and docs. Do not mix unrelated changes or split a change finer.
- Stage only files that belong to the change. Never commit secrets, `.env` files or private keys.

### Merge methods
| Merge                                    | Method                                         |
| ---------------------------------------- | ---------------------------------------------- |
| task → integration branch                | Squash, after rebasing the task branch onto it |
| promotion (user only)                    | Merge commit                                   |
| hotfix → `main` (user only)              | Squash                                         |
| `main` → integration branch (back-merge) | Merge commit                                   |

- Never use a fast-forward or rebase merge. Every merge leaves its own commit, so it can be traced and rolled back.
- A merge commit's message is `merge(<scope>): <description> (#N)`, for example `merge: promote dev to main (#57)` or `merge: back-merge main into dev`. The scope is optional and names a codebase area, never a commit type. Omit ` (#N)` when there is no hosted pull request. `merge` is non-releasing and is used only on merge commits.
- A merge commit into `main` or an integration branch contains no conflict resolution: `git show --cc <sha>` shows no diff. The exception is a back-merge into an integration branch, which resolves its conflicts in the merge commit itself. Resolve other conflicts on the task branch by rebasing it.
- Back-merge `main` into every integration branch after a hotfix, and into the other integration branches after a promotion. Before cutting a task branch, check whether `main` has such a commit that the integration branch lacks, and back-merge first. The user or the orchestrator does this, as integration work.

### Review and merging
- Squash-merge a task branch after the integration checks pass on the rebased branch and an independent reviewer sub-agent reports no blocking findings. This includes the orchestrator's own task branches. If no reviewer sub-agent is available, ask the user.
- A reviewer sub-agent leaves the checkout as it found it: it reads with `git diff` and `git show`, may run `pnpm test` (not the browser check, which rewrites `screenshots/`), and never checks out, commits, or edits.
- The orchestrator may commit integration work directly to an integration branch when the integration checks pass. Anything beyond a trivial fix still gets a reviewer.
- Fixes land on the integration branch and ship with its next promotion. When the user asks to prepare a promotion, list every direct commit to the branch since the last one.
- During a review round, keep merging into the integration branch. The user promotes the reviewed commit by its hash, not the newest one.

### Reverts
- A revert is a task. On a `revert/<short-description>` branch, revert the task's squash commit. Word the message `revert: <original description>` with a `Refs: <sha>` footer.
- Ask the user before reverting a merge commit.

### Experiments
- Start competing experiments from the same commit, each in its own worktree. Get the comparison criteria and the turn or spend cap from the user first. Tests and review are optional.
- To keep a result, rebuild it on a task branch under all the rules, and record the decision and its reason in the squash commit message.
- After the user decides, tag every experiment `archive/experiment/<topic>-<variant>` and delete its branch.

### Hotfixes
- For a production emergency the user creates `hotfix/<short-description>` from `main` and merges it, or pushes the fix directly to `main`. It lands as a single commit with a releasing type and a `Refs:` footer (issue or incident ID).
- The orchestrator commits on a hotfix branch only when the user's message names it. It may push that branch, never with force.

### CI and release tooling
When you set up or change them, make them enforce these rules:
- CI on pull requests lints the title and the commits that will land.
- CI on every push to `main` lints messages, requires two parents on a `merge` commit and one on any other, and runs the no-conflict-resolution check.
- Host merge-method settings are a secondary layer, not the enforcement.
- Release tooling reads all commits since the last tag, not first-parent only. Test this by promoting into a throwaway copy of `main`, never `main` itself.

### Ask first
- `git reset --hard`, `git clean`, `git stash drop`, `git worktree remove --force`
- `git checkout -- <path>` or `git restore` on uncommitted work
- `git branch -D`, except a task branch already squash-merged or an experiment branch already archived
- Any tag these rules do not call for
- Any push other than an integration branch or a hotfix branch the user named
- Once task branches are pushed: any force-push, which is only ever `--force-with-lease` on your own task branch
