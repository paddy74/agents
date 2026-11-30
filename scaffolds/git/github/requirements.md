# Server requirements (host-agnostic)

Apply in both remote modes. Each host implements these with its own feature: GitHub rulesets, GitLab protected branches and merge request settings, Azure DevOps branch policies, Bitbucket branch restrictions.

## Plan availability
On GitHub, rulesets are enforced on public repositories with every plan, and on private repositories only with GitHub Pro, GitHub Team, or GitHub Enterprise Cloud. A private repository on GitHub Free has no server layer: the rules rest on the AGENTS.md section, the harness hook, and the Git hooks. Check the equivalent limit on other hosts.

## Agent identity
Server rules can only tell agents from the user when agents act under their own identity: a GitHub App installed on the repositories (preferred: no seat, short-lived tokens, fine-grained permissions) or a separate machine account. A token issued from the user's own account is still the user. Give agents their own identity whenever the host allows it, and never add that identity to a bypass list. With the user's own credentials, the server sees one actor; "only the user promotes" then rests on the AGENTS.md rules, the harness hook, and the Git hooks.

## Main branch (`main`)
- Changes arrive only through a pull request. No direct pushes. In no-push mode, the user promotes by pushing a promotion branch and merging its pull request, never by pushing `main`.
- Allowed merge method: merge commit only. Do not require linear history. In the main-only project shape, allow squash only instead, because task branches merge straight into `main`.
- Required checks: the promotion checks, run against the latest commit of the target branch.
- Block force pushes. Block deletion.
- Approvals: when agents have their own identity, require one approval from someone other than the last person to push. With a single identity, require zero approvals and rely on the local layers.
- Bypass list: empty.

## Integration branches (`dev`, `integration/**`)
- Direct pushes allowed: the orchestrator pushes its own integration work in push-allowed mode, and the user pushes in no-push mode. The AGENTS.md rules route task branches through pull requests; the server does not enforce that.
- No required checks on the branch itself: a new local commit has no check results yet, so required checks would refuse the orchestrator's direct pushes. Run the integration branch checks on pull requests and on every push, without making them required.
- Block force pushes. Block deletion.
- Bypass list: empty.

## Hotfix branches (`hotfix/**`)
- Block force pushes. Deletion stays allowed so the branch can be removed after it merges.

## Optional
- Merge queue on busy integration branches.
- Signed commits, when the organization requires them.
- Code owner review for `AGENTS.md`, `.claude/`, `.githooks/`, and host configuration files, when more than one person maintains the repository.

## GitHub adapter
Import `rulesets/main.json`, `rulesets/integration.json`, and `rulesets/hotfix.json` under Settings, Rules, Rulesets, Import a ruleset. Then replace the check name `promotion-checks` with the job names of the project's workflows. When agents have their own identity, set `required_approving_review_count` to 1 and `require_last_push_approval` to true. For the main-only shape, set `allowed_merge_methods` to `["squash"]`. Tested 2026-11-29: all three files import, and the merge method restriction holds.
