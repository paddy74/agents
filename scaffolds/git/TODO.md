# To do

Open items for the scaffolds in this folder. Check items off as they are done.

## Git scaffold (`git/`)

### Before copying into the `agents` repository

- [ ] Test the PowerShell script (`git/scripts/init-git-scaffold.ps1`) on Windows, following "PowerShell tests" below. Run the tests with `pwsh` (PowerShell 7), then again with `powershell` (Windows PowerShell 5.1) if both are installed.
- [ ] Send the results to Claude: which versions ran (`$PSVersionTable.PSVersion`), passed or failed for tests 1 to 13, and the full output of any failed test.
- [ ] After any fixes, copy `scaffolds/git/` into the `agents` repository at `agents/scaffolds/git/`.

### Clean up the drafting folder

These are in `E:\Projects\ai-git-rules-drafting\`, outside `scaffolds/`.

- [ ] Delete the empty folders `enforcement\`, `research\`, and `working\subagent-reports\`.
- [ ] Delete `working\drafts\`. It holds the last draft before version 1.0; everything in it is superseded by `scaffolds/git/`.

### Decisions for later

- [ ] Decide whether agents get their own GitHub identity (a GitHub App is preferred; a separate machine account is the quicker option). Until then, GitHub cannot tell agents from you. See `git/github/requirements.md`, "Agent identity".
- [ ] Decide whether private personal repositories need the server layer. On GitHub Free, rulesets are enforced only on public repositories; GitHub Pro enforces them on private repositories too.
- [ ] If you ever run Claude Code natively on Windows instead of in Windows Subsystem for Linux 2, test the guard hook there. It has only been tested in Windows Subsystem for Linux 2.
- [ ] Review the agent rules and enforcement quarterly (next around February 2027) and after any major Claude Code or model release. See `git/STRATEGY.md`, "Maintenance".
- [ ] Language and framework rules are out of scope for this scaffold. Add them as separate scaffolds, for example `scaffolds/python/`.

## PowerShell tests

### Setup

```powershell
$ps = "pwsh"   # second pass: $ps = "powershell"
$s = "E:\Projects\ai-git-rules-drafting\scaffolds\git\scripts\init-git-scaffold.ps1"
$base = "E:\Projects\scratchpad-ps"
New-Item -ItemType Directory -Force $base | Out-Null
Set-Location $base
function Run { & $ps -NoProfile -ExecutionPolicy Bypass -File $s @args; "exit code: $LASTEXITCODE" }
```

### Local tests

- [ ] 1. Dry run with an absolute target path. Expect: a plan and exit code 0, then `False` (no folder created).
  ```powershell
  Run -Target "$base\t1" -DryRun
  Test-Path "$base\t1"
  ```
- [ ] 2. Real run on a new folder. Expect: "Committed the scaffold on main." and "Created branch dev from main."; one commit `chore: add git scaffold`; branches `dev` and `main`; `core.hooksPath` is `.githooks`; every `ls-files` line starts with `100755`; one `### Remote: no push` line, no `remote:` marker lines, and "Integration branches: `dev`".
  ```powershell
  Run -Target "$base\t1"
  git -C "$base\t1" log --oneline --all
  git -C "$base\t1" branch
  git -C "$base\t1" config core.hooksPath
  git -C "$base\t1" ls-files -s .githooks .claude/hooks
  Select-String -Path "$base\t1\AGENTS.md" -Pattern "^### Remote:", "remote:", "^- Integration branches:"
  ```
- [ ] 3. Run again on the same folder. Expect: "these scaffold files already exist ... nothing was changed", exit code 1.
  ```powershell
  Run -Target "$base\t1"
  ```
- [ ] 4. Relative target. Expect: `True`.
  ```powershell
  Run -Target rel
  Test-Path "$base\rel\AGENTS.md"
  ```
- [ ] 5. Git hooks under Git for Windows. Expect: "pre-commit: commits on main are not allowed."
  ```powershell
  git -C "$base\t1" switch main
  Add-Content "$base\t1\AGENTS.md" "x"
  git -C "$base\t1" commit -am "docs: test"
  ```
- [ ] 6. Dirty repository; the change from test 5 is still there. Expect: "has staged or unstaged changes ... nothing was changed", listing `AGENTS.md`.
  ```powershell
  Remove-Item "$base\t1\.githooks\pre-push"   # so the script gets past the scaffold-file check
  Run -Target "$base\t1"
  git -C "$base\t1" checkout -- .githooks/pre-push AGENTS.md
  ```
- [ ] 7. Existing repository with commits and its own `AGENTS.md`. Expect: the `AGENTS.git.md` warning, then "Staged the scaffold files; nothing was committed."; `AGENTS.git.md` and the scaffold files staged (`A`).
  ```powershell
  New-Item -ItemType Directory "$base\t7" | Out-Null
  git -C "$base\t7" init -q -b main
  Set-Content "$base\t7\AGENTS.md" "# mine"
  git -C "$base\t7" add AGENTS.md
  git -C "$base\t7" commit -qm "chore: init"
  Run -Target "$base\t7"
  git -C "$base\t7" status --short
  ```
- [ ] 8. Ignore rules that cover a scaffold file. Expect: "the project's ignore rules would ignore these scaffold files", exit code 1, and only `.gitignore` in the folder.
  ```powershell
  New-Item -ItemType Directory "$base\t8" | Out-Null
  Set-Content "$base\t8\.gitignore" ".claude/"
  Run -Target "$base\t8"
  Get-ChildItem -Force "$base\t8" | Select-Object -ExpandProperty Name
  ```
- [ ] 9. Missing target inside another repository. Expect: "would be inside another repository", exit code 1.
  ```powershell
  Run -Target "$base\t1\sub\deeper"
  ```
- [ ] 10. Backslashes in a setting value, main-only shape, push-allowed mode. Expect: "- Promotion checks: run C:\tests\new" exactly, "Integration branches: none", "### Remote: push allowed", and no `dev` branch.
  ```powershell
  Run -Target "$base\t10" -Shape main-only -RemoteMode push-allowed -PromotionChecks 'run C:\tests\new'
  Select-String -Path "$base\t10\AGENTS.md" -Pattern "^- Promotion checks:", "^- Integration branches:", "^### Remote:"
  git -C "$base\t10" branch
  ```

### GitHub tests

These need `gh` installed on Windows and signed in (`gh auth status`). If it is not, skip them and say so in the results. None of these tests creates a repository.

- [ ] 11. Decline the confirmation: when asked "Create private GitHub repository ...?", type `n`. Expect: "Skipped GitHub repository creation and rulesets." and no output from `git remote -v`.
  ```powershell
  Run -Target "$base\t11" -GitHub
  git -C "$base\t11" remote -v
  ```
- [ ] 12. Folder name with spaces. Expect: "is not a valid GitHub repository name", exit code 1, and `0`.
  ```powershell
  New-Item -ItemType Directory "$base\my app" | Out-Null
  Run -Target "$base\my app" -GitHub
  (Get-ChildItem -Force "$base\my app").Count
  ```
- [ ] 13. Non-interactive run. Expect: "Skipped GitHub repository creation and rulesets." with no prompt and no crash.
  ```powershell
  & $ps -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $s -Target "$base\t13" -GitHub
  ```

### Clean up

- [ ] Remove the scratch folder.
  ```powershell
  Set-Location E:\Projects
  Remove-Item -Recurse -Force $base
  ```
