# GitHub Docs: protected branches, rulesets, merge queue
- Address: https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/about-rulesets
- Publication date: living documentation, current November 2026.
- Verification: from research report.
- Claims: Rulesets can block force pushes, restrict deletions, require pull requests, status checks, signed commits, linear history, merge queue, and code scanning. Rulesets and branch protection combine and the most restrictive wins. Linear history requires squash or rebase merging.
- Summary: The server-side enforcement layer that no local agent can bypass.
- Authority: high. Platform vendor documentation.
- Additional claims (read directly 2026-11-28): the pull request rule can require a merge method (merge, squash, or rebase); it can require approval from someone other than the last person to push; "Require linear history" prevents merge commits.
- Additional claim (read directly 2026-11-28, about protected branches): with required status checks, commits must pass the checks before they can be pushed directly or merged; a new local commit has no results, so required checks effectively refuse direct pushes of new commits (inference by the main session).
- Additional claim (searched 2026-11-29): rulesets are available in public repositories with GitHub Free, and in public and private repositories with GitHub Pro, Team, and Enterprise Cloud. Confirmed by the user's test: private repository on GitHub Free shows rulesets as not enforced.
