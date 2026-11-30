<!--
Paste-in Git section for a project AGENTS.md. Version 1.0, 2026-11-29.
Setup: fill in "Project settings". Keep exactly one "Remote" section: delete the other
variant, including its marker comments. Remove this comment block after pasting.
-->

## Git

Terms:
- Main branch: `main`. Always stable. Holds the final release tags.
- Integration branch: `dev`, or a feature integration branch named `integration/<name>`. Collects task branches before promotion.
- Task branch: one task. Cut from an integration branch. Merged back into the same integration branch.
- Experiment branch: `experiment/<topic>-<variant>`. Exploratory work. Never merged.
- Promotion: moving a validated commit from an integration branch to `main`.
- Pull request: the review unit on the host. GitLab calls it a merge request.
- Orchestrator: the main agent session. It plans the work, starts sub-agents, and merges their task branches. Sub-agents work only on task branches and experiment branches.
- Integration work: resolving conflicts between merged task branches, fixing build or test failures caused by combining them, updating shared wiring (imports, registrations, configuration) that connects them, merging `main` into `dev` after a hotfix, and merging `dev` into a feature integration branch. Integration work never adds a feature or changes behavior.

Project settings (project):
- Integration branches: `dev`
- Feature integration branches: none (for each: `integration/<name>`, its scope, its exit condition)
- Integration branch checks: lint, unit tests
- Promotion checks: full test suite, deployment to the review environment
- Promotion cadence: at releases
- Review sign-off role: the user
- Pre-release tags: off
- Merging a winning experiment: off

### Branches
- Never commit to `main`. Never merge into `main`. Only the user promotes to `main`.
- Do not create an integration branch. Only the user creates integration branches.
- When "Integration branches" is none, cut task branches from `main` and open a pull request for each. Only the user merges into `main`.
- For each feature integration branch, the user records its scope and exit condition in "Project settings" or a linked issue. Merge `dev` into it at least once per day of work.
- Only the user merges a feature integration branch into `dev`, by merge commit, after its exit condition is met.
- Cut a task branch from the integration branch that the task targets. Name it `<type>/<short-description>`, where `<type>` is a Conventional Commits type. Add an issue number when one exists: `feat/42-login-form`. Use lowercase words joined by hyphens.
- Work on one task per branch, in your own worktree. Create it from the integration branch: `git worktree add -b <branch> <path> <integration branch>`.
- Keep a task branch short-lived. Merge it within one day of work.
- A sub-agent rebases its own task branch onto its integration branch, in its own worktree, before handing it back.

### Experiments
- Start competing experiments from the same commit of the same integration branch, each in its own worktree. Get the comparison criteria and the turn or spend cap from the user before you start.
- Tests and review are optional on an experiment branch.
- Never merge an experiment branch, unless "Merging a winning experiment" is on and the user declared that experiment full-rules before it started. To keep a result, rebuild it on a task branch under all rules, using the experiment branches as reference. Record the decision and its reason in the task branch pull request.
- After the user decides, tag each discarded experiment `archive/experiment/<topic>-<variant>` and delete its branch.

### Commits
- Commit after each logical change. One logical change per commit.
- Write Conventional Commits 1.0.0 messages: `<type>(<scope>): <description>`. The scope is optional. Use the imperative mood. Keep the first line at most 72 characters.
  - `feat(auth): add token refresh on session timeout`
  - `fix(parser): reject empty input with a specific error`
- Mark a breaking change with `!` after the type or scope and a `BREAKING CHANGE:` footer.
- Never commit secrets, `.env` files, or private keys.
- Never rewrite history on `main` or on an integration branch. You may rewrite your own task branch before it merges.
- If the user explicitly asks to rewrite history on `main` or an integration branch, or the repository has never been pushed, the hooks still refuse it. Give the user the commands to run.
- Never use `--no-verify`. Never change `core.hooksPath`. Never work around a hook or a permission rule.

### Merging
- Merge a task branch into its integration branch with a squash merge. Use the pull request title, in Conventional Commits format, as the squash commit title.
- The orchestrator merges a sub-agent task branch after the integration branch checks pass and an independent reviewer sub-agent reports no blocking findings. Record the reviewer result in the pull request. If no independent reviewer sub-agent is available, do not merge; ask the user.
- The orchestrator may approve sub-agent work. It never approves its own work.
- Sub-agents never commit to an integration branch.
- Promotion is done by the user. Never squash a promotion.
- When the user asks to prepare a promotion, list every direct commit to the integration branch since the last promotion.

### Releases and fixes
- Only the user creates release tags `v<major>.<minor>.<patch>`, on `main`.
- The orchestrator creates pre-release tags `v<version>-rc.<number>` on an integration branch, only when "Pre-release tags" names a version or the user asks.
- Only the orchestrator pushes tags, and only archive experiment tags and pre-release tags. Never push a release tag.
- Land a fix on `dev`. It ships with the next promotion.
- For a production emergency, the user creates `hotfix/<short-description>` from `main` and merges it. The orchestrator commits on a hotfix branch only when the user's message names that branch. Sub-agents never commit on a hotfix branch. Then `main` is merged into `dev` the same day, by the user or by the orchestrator as integration work.
- During a review round, keep merging into the integration branch. The user promotes the reviewed commit, not the newest one.

### Ask first
- Ask before: `git reset --hard`, `git clean`, `git branch -D`, `git stash drop`, `git checkout -- <path>`, `git restore` on uncommitted work, `git worktree remove --force`, and any tag that these rules do not already call for.

<!-- remote: push-allowed START -->
### Remote: push allowed
- Push only your own task branches and experiment branches. Never push `main`.
- Only the orchestrator pushes an integration branch: the one it is working on, with its own integration work only. Never force-push or delete an integration branch.
- The orchestrator may push a hotfix branch that the user's message names, fast-forward only.
- After a rebase, push your own task branch only with `--force-with-lease`. Never use `--force`.
- Open a pull request for every task branch, targeting the branch it was cut from.
- The orchestrator may commit integration work directly to its integration branch when the integration branch checks pass and the local Git hooks accept the commit.
- Merge on the host. Delete the remote task branch after it merges.
<!-- remote: push-allowed END -->

<!-- remote: no-push START -->
### Remote: no push
- Never run `git push`. The user pushes.
- Merge a task branch locally: `git merge --squash <branch>`, then commit with the Conventional Commits title. Record the reviewer result in the commit body.
- The orchestrator may commit integration work directly to an integration branch when the integration branch checks pass and the local Git hooks accept the commit.
<!-- remote: no-push END -->
