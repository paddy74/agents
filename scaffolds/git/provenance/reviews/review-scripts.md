# Review of the Git scaffold initialization scripts

Scope: scaffolds/git/scripts/init-git-scaffold.sh (Bash) and init-git-scaffold.ps1 (PowerShell), checked against README.md, the scaffold files, the rulesets, and the 2026-11-29 decisions in provenance/knowledge-base.md.

Method: the Bash script was run in a scratch folder (deleted afterwards) with a stand-in `gh` and an isolated Git configuration, in about fourteen scenarios. The PowerShell script was reviewed by reading only: there is no PowerShell on the machine.

Summary: 2 blocking, 7 should fix, 6 minor. Line numbers: ".sh" and ".ps1" refer to the two script files.

## Blocking

### B1. PowerShell: an absolute `-Target` path is mangled, so the README's own example fails
- File and line: init-git-scaffold.ps1, line 48.
- Problem: `Join-Path (Get-Location) $Target` does not treat a rooted second argument as absolute. It concatenates the two.
- Failure scenario: from `C:\work`, `-Target E:\Projects\new-app` becomes `C:\work\E:\Projects\new-app`. On Windows, `[System.IO.Path]::GetFullPath` then throws because of the colon in the middle of the path. On PowerShell 7 under Linux or macOS, `-Target /home/u/app` becomes `<current folder>/home/u/app`, which silently targets the wrong folder, and with a missing target the script creates it there. The README example `-Target E:\Projects\new-app -RemoteMode push-allowed -GitHub` is affected. Only relative targets work.
- Reproduced: no (no PowerShell here). Documented behavior of `Join-Path`.
- Fix: `$TargetPath = if ([System.IO.Path]::IsPathRooted($Target)) { [System.IO.Path]::GetFullPath($Target) } else { [System.IO.Path]::GetFullPath([System.IO.Path]::Combine((Get-Location).ProviderPath, $Target)) }`. `[System.IO.Path]::Combine` returns the second argument when it is rooted. Use `ProviderPath` so a non-file-system location does not leak in.

### B2. Windows PowerShell 5.1: native command error output becomes a terminating error under `$ErrorActionPreference = "Stop"`
- File and line: init-git-scaffold.ps1, lines 31, 39, 43, 79, 260, 272, 274, 275 (every `2>&1`, `2>$null`, and `*> $null` on a native command).
- Problem: in Windows PowerShell 5.1, any text a native command writes to standard error, when redirected, is converted to an error record, and with the preference set to Stop it terminates the script even when the exit code is 0 or the failure was expected. PowerShell 7.2 and later do not do this.
- Failure scenarios (all on 5.1):
  - `Test-Git rev-parse --git-dir` on a folder that is not a repository: Git prints "fatal: not a git repository" to standard error, so the script dies instead of returning false. The most common case (a new or plain folder) fails.
  - Line 79: an existing repository without `origin` prints "error: No such remote 'origin'", so the script dies on every repository that has no remote.
  - `Invoke-Git add` with `core.autocrlf=true` (the Windows default) prints "LF will be replaced by CRLF" warnings to standard error, so the script dies after writing files and before the commit. The folder is left with written files, an initialized repository, and nothing committed.
  - Line 260: a failing `gh api` listing is meant to be tolerated (the Bash version uses `|| true`) but throws.
- Reproduced: no. Known 5.1 behavior.
- Fix: set `$ErrorActionPreference = "Continue"` around native calls, or wrap every native call in one helper that saves the preference, sets it to Continue, runs the command with `2>&1`, restores it, and checks only `$LASTEXITCODE`. Alternatively state that PowerShell 7 or later is required and add `#Requires -Version 7.2`. The README must say which.

## Should fix

### S1. Failure after the local changes leaves no way to finish the GitHub step, and gives no guidance (both scripts)
- File and line: init-git-scaffold.sh lines 257-264 and 278 (silent exit under `set -e`); init-git-scaffold.ps1 lines 241 and 254.
- Problem: the local scaffold is written and committed first. If a later step fails, a re-run is refused because the scaffold files now exist (requirement 4), so the script cannot resume.
- Failure scenarios (reproduced in Bash with the stand-in): (a) `gh repo create` succeeds, then `git push` fails (no credentials): the script exits with status 128, the repository exists on GitHub, origin is set, nothing is pushed, no rulesets are applied, and no Next steps are printed. (b) A ruleset POST fails (HTTP 403): the script stops after possibly applying the first ruleset, the remaining rulesets and the warning are skipped, and a re-run is refused.
- Fix: catch each GitHub step, print what completed and the exact remaining commands, and continue to the Next steps. Optionally add a `--github-only` mode that skips the scaffold files when everything already matches. At minimum, make the failure message name the manual commands.

### S2. Repository name derived from the folder name is not validated before the confirmation dialog (both scripts)
- File and line: init-git-scaffold.sh line 148; init-git-scaffold.ps1 line 115.
- Problem: a folder named `my new app` yields the name `my new app`.
- Failure scenario (reproduced in Bash): the dialog prints `https://github.com/me/my new app`, the user confirms, and then repository creation or the push fails (GitHub rejects spaces), after the local commit. Also `.` or `..` as a name when the target is `..`-style and missing.
- Fix: validate against `^[A-Za-z0-9._-]+$` (and not `.` or `..`) for the owner and the name before the dialog and before any change, and tell the user to pass `--name`.

### S3. Target folder that does not exist yet but lies inside an existing repository creates a nested repository (both scripts)
- File and line: init-git-scaffold.sh lines 88-89 and 109; init-git-scaffold.ps1 lines 49 and 68.
- Problem: the repository inspection runs only when the target exists, so the "inside another repository" refusal promised by the README is skipped.
- Failure scenario (reproduced in Bash): `--target outer/sub` where `outer` is a repository with commits and `sub` is missing: exit 0, a new nested repository is initialized in `outer/sub`, and `outer` sees an untracked folder. Also a target that exists but is a file fails late (reproduced): the script prints the plan, then `mkdir` fails with "Not a directory" after the conflict check.
- Fix: find the nearest existing ancestor, run `git rev-parse --show-toplevel` there, and refuse if it is inside a repository; refuse early if the target exists and is not a folder.

### S4. Scaffold paths ignored by the target's own `.gitignore` abort the script midway, after files are written and the repository is initialized (both scripts)
- File and line: init-git-scaffold.sh lines 223-226; init-git-scaffold.ps1 lines 203-205.
- Problem: `git add -- .claude/...` fails when the target `.gitignore` (or a global exclude file) ignores `.claude/` or `.githooks`.
- Failure scenario (reproduced in Bash): an existing `.gitignore` containing `.claude/`: files are written, `git init` has run, `git add` exits non-zero, nothing is committed, `core.hooksPath` is not set, and the staged index is partial (some files staged, `.claude/*` not). A re-run is refused.
- Fix: detect with `git check-ignore -q` on each scaffold path before writing anything and refuse with a clear message, or force-add with `git add -f` for the managed paths.

### S5. Windows PowerShell 5.1 and PowerShell 7 differ for non-interactive confirmation, and the answer parsing differs (requirement 7)
- File and line: init-git-scaffold.ps1 lines 233-234 versus init-git-scaffold.sh lines 254-256.
- Problem: when no input is available, Bash treats end of input as "no" and continues. `Read-Host` in a non-interactive host throws, after the local commit. Bash accepts only `y`, `Y`, `yes`, `Yes`; PowerShell `-match` is case-insensitive and also accepts `YES`, `Yes`, `Y`.
- Failure scenario: a scheduled or piped run with `-GitHub` ends with an error trace in PowerShell and a clean "Skipped" in Bash.
- Fix: wrap `Read-Host` in try/catch and treat failure as "no"; make both accept the same set (lower-case the answer in Bash).

### S6. Bash corrupts placeholder values that contain a backslash; PowerShell does not (requirement 7)
- File and line: init-git-scaffold.sh lines 176-178 (`awk -v`).
- Problem: `awk -v name=value` interprets escape sequences in the value. Windows paths and commands are plausible in these settings.
- Failure scenario (reproduced): `--promotion-checks 'run C:\tests\new'` writes `- Promotion checks: run C:<TAB>ests` and the `\n` becomes a line feed, so the setting is split across two lines. PowerShell writes the text literally.
- Fix: pass the values through the environment (`ENVIRON["..."]`) instead of `-v`.

### S7. Existing repository on a default branch other than `main` (or with commits and no `dev`): README and behavior differ, and GitHub steps become hollow
- File and line: init-git-scaffold.sh lines 234-241 and 260-265; init-git-scaffold.ps1 lines 215-222 and 239-244; README "Behavior".
- Problem: with commits on `master`, no `main` or `dev` is created; only a warning is printed (reproduced). With `--github` and no origin, repository creation proceeds but nothing is pushed ("pushes `main` and `dev`" in the README is not true), then rulesets for `main` and `dev` are applied to a repository that has no such branches. When `main` exists with commits, `dev` is created from `main` without the scaffold (the scaffold is only staged), and `main` is pushed without the scaffold.
- Fix: say so in the README, and with `--github` either refuse in these cases or skip push and rulesets with a warning that names the missing branches. Consider telling the user which branch to target for the scaffold pull request.

## Minor

### M1. Symbolic link as target is wrongly refused (Bash)
- File and line: init-git-scaffold.sh lines 89 and 111.
- Problem: `cd ... && pwd` returns the logical path, `git rev-parse --show-toplevel` returns the physical path, and the two are compared as strings.
- Failure scenario (reproduced): `--target link3` where `link3` is a symbolic link to a repository top folder: "is inside another repository (.../real3)". The same happens on macOS under `/tmp`. PowerShell can hit it with junctions or `subst` drives.
- Fix: use `pwd -P` (Bash) and resolve the final path in PowerShell (for example `(Get-Item -LiteralPath $p).ResolveLinkTarget($true)` or compare after `git -C` resolution on both sides).

### M2. Existing `.gitignore` or `.gitattributes` with Windows line endings (Bash versus PowerShell)
- File and line: init-git-scaffold.sh lines 198-201; init-git-scaffold.ps1 lines 174-182.
- Problem: Bash matches whole lines including a trailing carriage return, so it appends duplicates and mixes line endings (reproduced: `.env` was appended again to a file that already had `.env` with a carriage return). PowerShell splits on `\r?\n` and finds the line, but rewrites the whole file, drops any byte order mark, and appends with bare line feeds. PowerShell comparison is also case-insensitive while Bash is case-sensitive.
- Fix: strip carriage returns before comparing in Bash; in PowerShell append instead of rewriting, and match the file's existing line ending.

### M3. Option validation differs between the scripts
- File and line: init-git-scaffold.sh lines 57 and 80-83; init-git-scaffold.ps1 lines 14-29.
- Problem: Bash rejects empty values; PowerShell accepts empty strings and writes an empty setting. PowerShell `ValidateSet` is case-insensitive and keeps the typed case, so `-RemoteMode No-Push` fails on Linux or macOS at `Copy-Item` (case-sensitive file names) after the target folders were created. `--pre-release` accepts any text in both scripts although the README says "version or off". Owner and name are not validated.
- Fix: normalize to lower case after parameter binding, reject empty strings in both, validate the pre-release value (`off` or a version).

### M4. The GitHub address pattern is loose and misses valid forms (both scripts)
- File and line: init-git-scaffold.sh line 249; init-git-scaffold.ps1 line 230.
- Problem: the pattern is not anchored to the host, so `notgithub.com` matches; a trailing slash (`https://github.com/me/repo/`) or a Secure Shell host alias is reported as "not a GitHub repository" (reproduced for the trailing slash: no ruleset call was made).
- Fix: anchor with `(^|[/@])github\.com[:/]`, strip a trailing slash and `.git`, and print the skip reason as a warning in the final summary.

### M5. Final output and dry run
- File and line: init-git-scaffold.sh lines 144-149, 312; init-git-scaffold.ps1 lines 110-116, 286.
- Problem: `--dry-run --github` calls `gh auth status` and `gh api user` (network calls) although the README says the dry run "changes nothing" and prints the plan; acceptable but undocumented. The Next steps line about the pull request title check and the main ruleset prints even when the user declined repository creation (reproduced) or the origin was not on GitHub.
- Fix: print that line only when `repo_slug` is set.

### M6. Rulesets: listing is limited to the first page, and the Free-plan warning may never be reached
- File and line: init-git-scaffold.sh lines 284 and 302-304; init-git-scaffold.ps1 lines 260 and 276.
- Problem: `gh api repos/.../rulesets` returns 30 results by default and the script does not paginate, so a ruleset beyond the first page would be posted again. Separately, the "rulesets are not enforced on private repositories on GitHub Free" warning comes after the POST calls; if GitHub refuses ruleset creation on a private Free repository (I believe it does, with HTTP 403; I could not verify), the script stops at the first POST (see S1) and the warning is never shown. provenance says the rulesets were tested on 2026-11-29 but not on which plan.
- Fix: add `--paginate` and `--jq`; compute the plan warning before the POST calls and treat a 403 as a warning.

## Requirements check

| Requirement | Result |
|---|---|
| 1. Current folder default, flag for target | Met in Bash. PowerShell broken for absolute targets (B1). |
| 2. Local by default, GitHub behind flag with dialog showing the remote address | Met in both; the dialog shows `https://github.com/owner/name`. Name not validated (S2). |
| 3. `git init` already run, origin exists | Met in Bash (reproduced, including no commits and non-GitHub origin). PowerShell dies on 5.1 (B2). |
| 4. Existing scaffold file stops the script; only AGENTS.md goes to AGENTS.git.md | Met for the managed files (reproduced). `.gitignore` and `.gitattributes` are merged instead of refused, a documented decision that differs from the literal wording of the requirement. |
| 5. Refuse with staged or unstaged changes or operation in progress | Met (reproduced for staged changes in a repository without commits). Untracked files allowed by decision. |
| 6. Parameters for variants and placeholders | Met; weak validation (M3). |
| 7. Same behavior in both | Differences in S5, S6, M2, M3, B1, B2. |
| 8. Scope Git and GitHub only | Met. |

## Not verified
- All PowerShell behavior (no PowerShell on the machine), including whether `--` and dash-prefixed arguments survive being passed through a function that uses `$args` and splatting (`Invoke-Git add -- ...`). The calls look safe because the paths never start with a dash, but I did not run them.
- Real `gh` behavior: repository creation with spaces in the name, ruleset creation on a private repository on GitHub Free, the plan field returned by `gh api user` (it may be absent without the `user` scope, which would hide the Free-plan warning).
- Git Bash on Windows (paths such as `C:/...` do not start with `/`, so the Bash script would prefix the current folder).
- STRATEGY.md: paths and setup steps match the package layout; the only gap is that the scripts do not do the "remove older Git lines" part of step 1, which the README does not claim.
