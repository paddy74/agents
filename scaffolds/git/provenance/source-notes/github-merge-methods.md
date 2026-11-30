# GitHub Docs: "About merge methods on GitHub"
- Address: https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/about-merge-methods-on-github
- Publication date: living documentation; read directly 2026-11-28.
- Claims: The default merge method uses `--no-ff` (a merge commit). There is no standalone fast-forward option for pull requests. "Rebase and merge" always updates committer information and creates new commit identifiers.
- Summary: On GitHub, promotion from an integration branch to main must use a merge commit; rebase merge would make main's history diverge from the integration branch.
- Authority: high.
