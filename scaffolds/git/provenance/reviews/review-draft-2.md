# Independent review of draft 2: Git branching strategy and agent rules

Scope: correctness gaps only. Files reviewed: knowledge-base.md (Decisions, Current state, User context), agents-md-git-section.md, git-strategy.md, and everything under enforcement/ except _to_delete. Shell scripts were exercised in a scratch repository under the home directory (outside the mounted folder); Claude Code itself was not run. Short names: "section" means agents-md-git-section.md; "guard" means enforcement/claude/hooks/git-guard.sh; "strategy" means git-strategy.md.

Line numbers refer to the files as read (agents-md-git-section.md, git-strategy.md, git-guard.sh, settings files).

---

## Blocking

### 1. The push-allowed settings deny rule refuses the force-with-lease push that the section requires
- Where: enforcement/claude/settings.push-allowed.json, deny entries `Bash(git push --force*)` and `Bash(git push -f*)`; section lines 77 and 74-77.
- Problem: the wildcard `--force*` also matches `--force-with-lease`. The section requires `git push --force-with-lease` after rebasing a task branch (line 77), and the guard explicitly allows lease pushes on non-protected branches (guard lines 46, 74). Deny rules are evaluated before the hook runs and win.
- Failure scenario: a sub-agent rebases its task branch onto `dev`, then runs `git push --force-with-lease origin feat/42-login-form`. Claude Code refuses it by the deny rule. The only way through is putting the flag after the branch name (`git push origin feat/x --force-with-lease`), which no rule tells the agent to do, so the agent either stalls or hunts for a workaround, which the section also forbids (line 53). Not verified inside Claude Code; this follows from how prefix wildcards in permission rules are documented to match.
- Fix: delete both deny entries (the guard already blocks plain `--force`, `-f`, and force refspecs), or replace them with patterns that cannot match the lease flag.

### 2. The "main only" project shape cannot follow its own rules in either remote mode
- Where: section line 32 and git-strategy.md line 78; enforcement/server/github/main.json (`allowed_merge_methods: ["merge"]`); git-guard.sh lines 101, 106; pre-commit lines 6-9; section line 56.
- Problem: in the main-only shape, task branches are cut from `main` and merged by the user through a pull request. (a) The server rule for `main` allows only merge commits, but the section says every task branch is squash-merged with a Conventional Commits title (line 56). Squash is impossible for these pull requests, so `main` receives unsquashed atomic commits plus a merge commit, contrary to the decision "task branch merge method: squash". (b) In no-push mode there is no way to open a pull request, and the guard and pre-commit hook forbid local merges into `main`, so there is no defined path at all for work to reach `main`. (c) The line "Open a pull request for every task branch, targeting its integration branch" has no target when no integration branch exists. (d) The required status check on `main` is named "promotion checks", but in this shape it gates every task pull request; the project settings have no separate set for that.
- Failure scenario: a small project sets "Integration branches: none" in no-push mode. The agent finishes a task branch and has nowhere to put it; the user, trying the GitHub route in push-allowed mode, finds the squash option greyed out.
- Fix: state the main-only flow explicitly per mode (for example: no-push means the user merges locally with a squash and a Conventional Commits title, as the user; push-allowed means the `main` ruleset also allows squash for this shape, or this shape gets its own ruleset file). Say which checks apply. Reword line 78 of the Remote section to "targeting its integration branch, or `main` when there is none".

---

## Should fix

### 3. Decision on history rewriting is only partly implemented
- Where: knowledge-base.md Decisions ("History rewrite: new or never-pushed repositories; on explicit user request; or within a task branch"); section line 52; guard lines 98, 111, 114-123.
- Problem: the section says only "Never rewrite history on main or on an integration branch", with no exception for a new or never-pushed repository or for an explicit user request. The guard refuses `--amend`, `rebase`, and `reset` on `dev` and `main` unconditionally (tested: `git commit --amend` on `dev` returns exit code 2).
- Failure scenario: in a fresh repository on `dev`, the user says "amend that last commit"; the agent follows the section and refuses, or the hook blocks it with no documented override.
- Fix: add both exceptions to the section ("unless the repository has never been pushed, or the user explicitly asks in this session") and document that the user performs the guarded cases outside the agent, or add a documented user-controlled switch to the guard.

### 4. Merging a feature integration branch into `dev` has no owner, checks, or method in the agent text
- Where: git-strategy.md line 31 ("merged into `dev` by merge commit"); section lines 14, 17, 30-33, 59-61.
- Problem: "Promotion" is defined only as integration branch to `main`. "Integration work" lists merging `dev` into a feature branch but not merging a feature branch into `dev`. No sentence says who performs it, after which checks or sign-off, or whether it needs the user. The guard permits any non-sub-agent session to do it, and the server has no rule for it.
- Failure scenario: the orchestrator finishes `integration/checkout`, sees no rule against it, and merges it into `dev` and pushes, so unreviewed feature-scale work lands on `dev`, which then goes to `main` at the next promotion.
- Fix: add one line to the section (for example "Only the user merges a feature integration branch into `dev`, with a merge commit") and, if wanted, a guard rule for `git merge integration/*` into `dev`.

### 5. The condition "when the local Git hooks pass" is empty as shipped
- Where: pre-commit lines 20-21 (commented placeholder); section lines 79, 87; knowledge-base.md Decisions ("orchestrator only for integration work when local Git hooks pass"); git-strategy.md setup checklist (lines 88-93).
- Problem: the only gate on direct commits to an integration branch is the hooks, yet the shipped `pre-commit` runs no project checks, and the setup checklist never tells anyone to fill them in. The project setting "Integration branch checks: lint, unit tests" is not wired to anything. It is also unstated whether those checks run on every commit on every branch (slow) or only on integration branches.
- Failure scenario: the orchestrator commits broken integration work directly to `dev`; the hook "passes" because it checks nothing.
- Fix: add a setup step "put the integration branch checks into pre-commit", and make the hook run them at least when the current branch is `dev` or `integration/*`.

### 6. The guard decides the branch before earlier commands in the same line run, and it does not cover several ways to change `main`
- Where: guard line 92 (branch read once, from the working directory), lines 168-182 (segments), lines 93-150 (no `cherry-pick`, `revert`, `pull`, `am`); no `pre-merge-commit` hook in git-hooks/.
- Tested: with the agent on `feat/x`, the guard allows `git checkout main && git merge feat/x` and `git switch main && git commit -m x` (exit code 0 for both). Separately, with the shipped Git hooks active, `git cherry-pick` and `git revert` on `main` and `git merge dev` on `main` all succeeded: `pre-commit` does not run for them, and there is no `pre-merge-commit` hook.
- Failure scenario: an agent in push-allowed or no-push mode runs `git checkout main && git merge dev` (or cherry-picks onto `main`). Local `main` now holds unpromoted commits; in no-push mode the user may then push it unknowingly. Pushing `main` is still stopped in push-allowed mode.
- Fix: add a `pre-merge-commit` hook and a `post-checkout` or check-in-`pre-commit` equivalent that refuses to modify `main`; in the guard, refuse any command line that mixes `checkout` or `switch` with a history-changing command, and add `cherry-pick`, `revert`, `am`, and `pull` to the branch-aware checks. Note: the "unusual quoting" gap listed in git-strategy.md does not describe this case, which is plain, normal syntax.

### 7. Combined short flags slip past the guard
- Where: guard lines 48, 97.
- Tested: `git commit -nm x` and `git commit -anm x` (exit code 0: `--no-verify` bypass) and `git push -fu origin feat/x` (exit code 0: a plain force push on a task branch, which the section forbids).
- Failure scenario: an agent writes `git commit -anm "fix: x"`, skipping every Git hook, including the Conventional Commits check; or force-pushes without the lease.
- Fix: for `commit` and `push`, also match option bundles (short options that contain `n`, or `f`, anywhere in a single-dash token) before the `-*` skip.

### 8. Tag handling is inconsistent between the section, the guard, and the settings
- Where: section lines 43, 64-65, 71; guard lines 49, 63; settings `ask` entry `Bash(git tag *)`.
- Problem: (a) the guard blocks `git push origin refs/tags/x` and `--tags`, but `git push origin archive/experiment/a` (bare tag name) is allowed (tested, exit code 0), so the rule "only the user pushes tags" depends on spelling. (b) Section line 43 tells the agent to tag each discarded experiment and delete its branch, yet in push-allowed mode the agent cannot push that tag (explicit form is blocked), while `git push origin --delete experiment/a` is allowed (tested). The branch can vanish from the remote with its archive tag only local. (c) "Pre-release tags: create ... only when ..." (line 65) does not say who creates them, while line 64 says only the user creates release tags.
- Failure scenario: the user picks a winning experiment; the agent tags and deletes the losers on the remote; the archive tags exist only in one clone, which is later discarded.
- Fix: decide whether agents may push archive tags (allow `archive/experiment/*` explicitly in the guard and server) or whether the user pushes them; make the guard treat bare tag names the same as `refs/tags/`; state who creates pre-release tags; and order the steps "push tag, then delete branch".

### 9. `gh pr merge` is not role-aware or target-aware, so the reviewer gate can be skipped
- Where: guard lines 154-166; section lines 57, 59; push-allowed settings (no deny for `gh pr merge`).
- Tested: `gh pr merge 5 --squash` by a sub-agent (agent identifier set) returns exit code 0, as does adding `--base main`.
- Problem: the section says only the orchestrator merges, after checks and an independent reviewer pass. The guard applies `agent_id` to commits and merges but not to `gh pr merge`. The integration ruleset has no pull request rule and no required checks, so nothing stops a sub-agent merging its own pull request immediately. A squash merge into `main` is refused only by the server's merge-method list, and only if the server rules are installed.
- Failure scenario: a sub-agent finishes, opens its pull request, and runs `gh pr merge --squash` on it with no review.
- Fix: refuse `gh pr merge` when `agent_id` is set; optionally refuse it when the pull request targets `main`.

### 10. The orchestrator role is assumed, not defined, and the guard treats every main session as the orchestrator
- Where: section lines 16, 35-37, 57-61, 79; guard lines 66, 102, 107.
- Problem: unstated: (a) who is the orchestrator in a single-agent session with no sub-agents (the common case)? The guard grants the full orchestrator powers (commit to `dev`, push `dev`, merge into `dev`) to any session whose hook input has no agent identifier, so a lone agent doing feature work can commit features directly to `dev`, where the section only allows integration work, and nothing checks that. (b) The merge requires "an independent reviewer sub-agent"; a session that cannot start sub-agents has no way to comply. (c) "Before you merge a task branch, rebase it": the orchestrator merges, but the sub-agent owns the worktree where the branch is checked out, and Git refuses to rebase a branch checked out elsewhere; the text does not say who rebases or when.
- Fix: add a short definition ("a session you start without sub-agents acts as both; then do X"), say who rebases and when, and say what to do when sub-agents are unavailable (for example, ask the user to review).

### 11. Task branches created by Claude Code worktrees start from the default branch, not the integration branch
- Where: section lines 34-35; git-strategy.md line 37; settings files (no `worktree.baseRef`); source note anthropic-claude-code-worktrees.md.
- Problem: the section says to cut task branches from the integration branch, and `worktree-<name>` branches are accepted as task branches. By the recorded source note, those worktrees start from the default branch unless `worktree.baseRef` is set to "head".
- Failure scenario: a sub-agent's `worktree-login` branch starts from `main`, missing everything on `dev`; the rebase before merging then replays a large diff or conflicts, and the agent may rebase onto the wrong branch.
- Fix: add the `worktree.baseRef` setting (or a documented first command, `git rebase --onto`/`git reset` safe form on the new branch) to the settings files and the setup checklist. Unverified: the source note marks this claim as from the research report only.

### 12. The Conventional Commits pull request title is stated but not enforced on the server
- Where: section line 56; knowledge-base.md Decisions ("squash with a Conventional Commits pull request title"); enforcement/server/requirements.md.
- Problem: the `commit-msg` hook does not run on the host. No server requirement validates the pull request title, and integration branches have no required checks. The squash commit that lands on `dev` (and later on `main`) can therefore have any title.
- Fix: add a "pull request title check" to the server requirements (run on pull requests, not required, as with the other integration checks) and mention it in the adapter section.

---

## Minor

### 13. `git reset HEAD <file>` is blocked on `dev` and `main`
- guard lines 113-123. Tested: `git reset HEAD src/a.txt` on `dev` returns exit code 2 ("never move dev"), while `git reset -- src/a.txt` is allowed. The orchestrator committing integration work cannot unstage a file in the usual way. Fix: treat a revision followed by paths, or any command without `--hard`, `--soft`, `--mixed`, `--keep`, `--merge`, as path-only when `--` is absent but the argument is not a commit; or advise `git restore --staged` (which then hits the `ask` rule for `git restore`).

### 14. The "Project settings" block has no place for a feature integration branch's scope and exit condition
- Section lines 19-27 versus line 33, which says the user records them "in Project settings or a linked issue". Fix: add a settings line (for example "Feature integration branch scope: <name>: <scope>; exit: <condition>").

### 15. The server template for `main` encodes only the single-identity variant
- main.json sets `required_approving_review_count: 0` and `require_last_push_approval: false`, while requirements.md lines 13 says to require one approval when agents have their own identity. The GitHub adapter text does not say to edit those values. Fix: one sentence in the adapter section.

### 16. `~DEFAULT_BRANCH` assumes the default branch is `main`
- main.json. If a project sets `dev` as the default branch (common in two-branch setups), the "main" ruleset protects `dev` (pull request required, merge method restricted, required checks), breaking the direct-push model, and `main` is left unprotected. Fix: use `refs/heads/main` explicitly, or note the assumption.

### 17. Pre-commit secret patterns are both too narrow and too broad
- pre-commit lines 12-13: `.env.sample`, `.env.template`, and `.env.dist` are blocked while only `.env.example` is exempt; any `*.key` file (for example a translation keys file) is blocked. Fix: widen the exemption list or document it.

### 18. The splitting of commands into segments can misread commit messages
- guard lines 168-170: the text is split on `;`, `|`, and `&` even inside quotes, and escaped newlines become `;`. A commit message line that begins with the word `git push` (not followed by a closing quote), for example in a multi-line body written with a here-document, is parsed as a push command and, in no-push mode, blocks the commit. Low frequency; also the `{ ...; }` grouping form bypasses the guard (belongs to the already listed quoting gap).

### 19. The `ask` rules also fire on harmless read-only forms
- settings `ask`: `Bash(git tag *)` prompts for `git tag --list`; `Bash(git restore *)` prompts for `git restore --staged`. Not a correctness error, but it trains the user to approve prompts quickly. Fix: narrow the patterns.

### 20. The hotfix branch has no stated author
- Section lines 67 and git-strategy.md line 72: the user "creates `hotfix/<description>` from `main` and merges it", but who commits the fix on it is unstated, and the guard has no rules for `hotfix/*` (so a sub-agent's commits there are allowed while the section is silent). Fix: say whether agents may commit on a hotfix branch the user created.

---

## Checked and consistent (no finding)
- Remote-mode variants in the section, strategy, guard, settings, and `pre-push` agree on: no agent push of `main`, integration push fast-forward only for the orchestrator, force-with-lease only on own task branch (apart from finding 1), and no-push refusing every push.
- The `pre-push` push-allowed hook correctly refuses creation, deletion, and non-fast-forward of `dev` and `integration/*`, and blocks `main`.
- Commit message rules in the section match the `commit-msg` hook (types, breaking-change footer, 72-character limit).

## Could not verify
- Claude Code loading the guard hook, the `args` and `onFailure` handler fields, and the presence of `agent_id` in hook input (the source note records these as read from the vendor documentation on 2026-11-28; not exercised here).
- Behavior on Windows (path handling for `-C`, whether `sh` is on the path for the hook handler).
- GitHub ruleset import, including `allowed_merge_methods` and `~DEFAULT_BRANCH`.
- Whether the permission rule wildcard in finding 1 matches as described (inferred from documented prefix-matching behavior).
