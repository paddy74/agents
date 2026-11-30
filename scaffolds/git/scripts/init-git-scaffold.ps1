<#
.SYNOPSIS
Sets up the base Git and GitHub scaffold in a new or existing repository.

.DESCRIPTION
Does nothing if any scaffold file already exists. If only AGENTS.md exists, writes
the Git section to AGENTS.git.md instead and continues. Same behavior as
init-git-scaffold.sh. Works in Windows PowerShell 5.1 and PowerShell 7.

.EXAMPLE
./init-git-scaffold.ps1 -Target E:\Projects\new-app -RemoteMode push-allowed -GitHub
#>
[CmdletBinding()]
param(
  [string]$Target = ".",
  [ValidateSet("push-allowed", "no-push")][string]$RemoteMode = "no-push",
  [ValidateSet("main-dev", "main-only")][string]$Shape = "main-dev",
  [string]$IntegrationChecks = "lint, unit tests",
  [string]$PromotionChecks = "full test suite, deployment to the review environment",
  [string]$PromotionCadence = "at releases",
  [string]$ReviewRole = "the user",
  [string]$PreRelease = "off",
  [ValidateSet("on", "off")][string]$MergeWinningExperiment = "off",
  [switch]$GitHub,
  [string]$Owner = "",
  [string]$Name = "",
  [ValidateSet("private", "public")][string]$Visibility = "private",
  [switch]$DryRun
)

$ErrorActionPreference = "Stop"
$ScaffoldDir = Join-Path $PSScriptRoot "../scaffold"
$RulesetsDir = Join-Path $PSScriptRoot "../github/rulesets"
$Utf8 = New-Object System.Text.UTF8Encoding($false)
$RemoteMode = $RemoteMode.ToLowerInvariant()
$Shape = $Shape.ToLowerInvariant()
$Visibility = $Visibility.ToLowerInvariant()
$MergeWinningExperiment = $MergeWinningExperiment.ToLowerInvariant()

function Stop-Script([string]$Message) { [Console]::Error.WriteLine("error: $Message"); exit 1 }
function Write-Warn([string]$Message) { [Console]::Error.WriteLine("warning: $Message") }

# Runs a native command without letting its error output become a PowerShell error.
function Invoke-Native([string]$Exe, [string[]]$Arguments) {
  $previous = $ErrorActionPreference
  $ErrorActionPreference = "Continue"
  try {
    $all = @(& $Exe @Arguments 2>&1)
    $code = $LASTEXITCODE
  } finally {
    $ErrorActionPreference = $previous
  }
  $stdout = @($all | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] } | ForEach-Object { "$_" })
  $stderr = @($all | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] } | ForEach-Object { "$_" })
  [pscustomobject]@{ Code = $code; Out = $stdout; Err = $stderr; Text = ($stdout -join "`n").Trim() }
}
function Invoke-Git([string[]]$Arguments) { Invoke-Native "git" (@("-C", $script:TargetPath) + $Arguments) }
function Test-Git([string[]]$Arguments) { (Invoke-Git $Arguments).Code -eq 0 }
function Assert-Git([string[]]$Arguments, [string]$Failure) {
  $result = Invoke-Git $Arguments
  if ($result.Code -ne 0) { Stop-Script "$Failure`n$($result.Err -join "`n")" }
  $result
}

foreach ($pair in @(@("IntegrationChecks", $IntegrationChecks), @("PromotionChecks", $PromotionChecks),
    @("PromotionCadence", $PromotionCadence), @("ReviewRole", $ReviewRole), @("PreRelease", $PreRelease))) {
  if ([string]::IsNullOrWhiteSpace($pair[1])) { Stop-Script "-$($pair[0]) needs a value" }
}
if (-not (Get-Command git -ErrorAction SilentlyContinue)) { Stop-Script "git is not installed" }
if (-not (Test-Path (Join-Path $ScaffoldDir "AGENTS.md"))) { Stop-Script "scaffold files not found at $ScaffoldDir" }

# Resolve the target. A missing target is created later; refuse one that would
# land inside another repository.
$TargetPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Target).TrimEnd('\', '/')
if ((Test-Path $TargetPath) -and -not (Test-Path $TargetPath -PathType Container)) {
  Stop-Script "$TargetPath exists and is not a folder"
}
$TargetExists = Test-Path $TargetPath -PathType Container
if (-not $TargetExists) {
  $ancestor = Split-Path $TargetPath -Parent
  while ($ancestor -and -not (Test-Path $ancestor -PathType Container)) { $ancestor = Split-Path $ancestor -Parent }
  if ($ancestor) {
    $top = Invoke-Native "git" @("-C", $ancestor, "rev-parse", "--show-toplevel")
    if ($top.Code -eq 0) { Stop-Script "$TargetPath would be inside another repository ($($top.Text)); nothing was changed" }
  }
}

# Refuse to change anything if a scaffold file already exists.
$Managed = @(".claude/settings.json", ".claude/hooks/git-guard.sh", ".githooks/pre-commit",
  ".githooks/pre-merge-commit", ".githooks/commit-msg", ".githooks/pre-push")
$Conflicts = @($Managed | Where-Object { Test-Path (Join-Path $TargetPath $_) })
$AgentsDest = "AGENTS.md"
if (Test-Path (Join-Path $TargetPath "AGENTS.md")) {
  $AgentsDest = "AGENTS.git.md"
  if (Test-Path (Join-Path $TargetPath "AGENTS.git.md")) { $Conflicts += "AGENTS.git.md" }
}
if ($Conflicts.Count -gt 0) {
  [Console]::Error.WriteLine("error: these scaffold files already exist in ${TargetPath}; nothing was changed:")
  $Conflicts | ForEach-Object { [Console]::Error.WriteLine("  $_") }
  exit 1
}

# Inspect the repository.
$IsRepo = $false; $HasCommits = $false; $OriginUrl = ""
if ($TargetExists -and (Test-Git @("rev-parse", "--git-dir"))) {
  $prefix = Invoke-Git @("rev-parse", "--show-prefix")
  if ($prefix.Text) {
    $top = (Invoke-Git @("rev-parse", "--show-toplevel")).Text
    Stop-Script "$TargetPath is inside another repository ($top); use its top folder"
  }
  $IsRepo = $true
  $HasCommits = Test-Git @("rev-parse", "--verify", "-q", "HEAD")
  $hooksPath = (Invoke-Git @("config", "--get", "core.hooksPath")).Text
  if ($hooksPath -and $hooksPath -ne ".githooks") {
    Stop-Script "core.hooksPath is already set to '$hooksPath'; nothing was changed"
  }
  $origin = Invoke-Git @("remote", "get-url", "origin")
  if ($origin.Code -eq 0) { $OriginUrl = $origin.Text }

  # Refuse to run on a repository with uncommitted changes or an operation in progress.
  $Markers = [ordered]@{
    "rebase-merge" = "rebase"; "rebase-apply" = "rebase or am"; "MERGE_HEAD" = "merge"
    "CHERRY_PICK_HEAD" = "cherry-pick"; "REVERT_HEAD" = "revert"; "BISECT_LOG" = "bisect"
    "sequencer" = "cherry-pick or revert sequence"
  }
  $Operations = @()
  foreach ($marker in $Markers.Keys) {
    $path = (Invoke-Git @("rev-parse", "--git-path", $marker)).Text
    if (-not [System.IO.Path]::IsPathRooted($path)) { $path = Join-Path $TargetPath $path }
    if (Test-Path $path) { $Operations += $Markers[$marker] }
  }
  if ($Operations.Count -gt 0) {
    Stop-Script "$TargetPath has an operation in progress: $($Operations -join ', '). Finish or abort it first; nothing was changed."
  }
  if ($HasCommits -and -not (Test-Git @("symbolic-ref", "-q", "HEAD"))) {
    Stop-Script "$TargetPath is on a detached HEAD; switch to a branch first; nothing was changed"
  }
  $Changes = (Invoke-Git @("status", "--porcelain", "--untracked-files=no")).Out | Where-Object { $_ }
  if (@($Changes).Count -gt 0) {
    [Console]::Error.WriteLine("error: $TargetPath has staged or unstaged changes. Commit or stash them first; nothing was changed:")
    @($Changes) | Select-Object -First 10 | ForEach-Object { [Console]::Error.WriteLine("  $_") }
    if (@($Changes).Count -gt 10) { [Console]::Error.WriteLine("  ...") }
    exit 1
  }
  Write-Output "Working tree: no staged or unstaged changes (untracked files are left alone)."
  if ($HasCommits -and -not (Test-Git @("show-ref", "--verify", "-q", "refs/heads/main"))) {
    Write-Warn "this repository has no branch main; the rules expect main. Rename the default branch with: git branch -m <current> main"
  }
}

# Refuse if Git would ignore any scaffold file; the commit or staging would fail.
$ScaffoldPaths = @($AgentsDest, ".claude/settings.json", ".claude/hooks/git-guard.sh", ".githooks/pre-commit",
  ".githooks/pre-merge-commit", ".githooks/commit-msg", ".githooks/pre-push", ".gitignore", ".gitattributes")
if ($IsRepo) {
  $checkRepo = $TargetPath
} else {
  $checkRepo = Join-Path ([System.IO.Path]::GetTempPath()) ([System.Guid]::NewGuid().ToString())
  New-Item -ItemType Directory -Path $checkRepo | Out-Null
  Invoke-Native "git" @("-C", $checkRepo, "init", "-q") | Out-Null
  $gitignore = Join-Path $TargetPath ".gitignore"
  if (Test-Path $gitignore) { Copy-Item $gitignore (Join-Path $checkRepo ".gitignore") }
}
$Ignored = (Invoke-Native "git" (@("-C", $checkRepo, "check-ignore", "--no-index") + $ScaffoldPaths)).Out | Where-Object { $_ }
if (-not $IsRepo) { Remove-Item -Recurse -Force $checkRepo }
if (@($Ignored).Count -gt 0) {
  [Console]::Error.WriteLine("error: the project's ignore rules would ignore these scaffold files; nothing was changed:")
  @($Ignored) | ForEach-Object { [Console]::Error.WriteLine("  $_") }
  exit 1
}

$RepoSlug = ""
if ($GitHub) {
  if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { Stop-Script "-GitHub needs the GitHub command-line tool (gh)" }
  if ((Invoke-Native "gh" @("auth", "status")).Code -ne 0) { Stop-Script "gh is not signed in; run: gh auth login" }
  if ($OriginUrl) {
    if ($OriginUrl -match '^(https://|ssh://git@|git@)github\.com[:/]([^/]+)/([^/]+?)(\.git)?/?$') {
      $RepoSlug = "$($Matches[2])/$($Matches[3])"
    } else {
      Write-Warn "origin ($OriginUrl) is not a GitHub repository; the rulesets will be skipped"
    }
  } else {
    if (-not $Owner) { $Owner = (Invoke-Native "gh" @("api", "user", "--jq", ".login")).Text }
    if (-not $Name) { $Name = Split-Path $TargetPath -Leaf }
    if ($Owner -notmatch '^[A-Za-z0-9-]+$') { Stop-Script "GitHub owner '$Owner' is not valid; use -Owner" }
    if ($Name -notmatch '^[A-Za-z0-9._-]+$') {
      Stop-Script "'$Name' is not a valid GitHub repository name (letters, digits, '.', '_', '-'); use -Name"
    }
  }
}

if ($AgentsDest -eq "AGENTS.git.md") {
  Write-Warn "AGENTS.md already exists. The Git section goes to AGENTS.git.md. Merge it into AGENTS.md: agents do not read AGENTS.git.md."
}

$RepoState = if (-not $IsRepo) { "new" } elseif ($HasCommits) { "existing, with commits" } else { "existing, no commits" }
Write-Output "Target:       $TargetPath"
Write-Output "Remote mode:  $RemoteMode"
Write-Output "Shape:        $Shape"
Write-Output "Repository:   $RepoState"
if ($OriginUrl) { Write-Output "Remote:       origin $OriginUrl" }
if ($GitHub -and -not $OriginUrl) { Write-Output "GitHub:       create $Visibility repository $Owner/$Name after confirmation" }

if ($DryRun) {
  Write-Output ""
  Write-Output "Dry run. Would:"
  if (-not $TargetExists) { Write-Output "- create folder $TargetPath" }
  Write-Output "- write $AgentsDest, .claude/settings.json, .claude/hooks/git-guard.sh, .githooks/ hooks"
  Write-Output "- add missing lines to .gitignore and .gitattributes"
  if (-not $IsRepo) { Write-Output "- run git init with branch main" }
  if ($HasCommits) { Write-Output "- stage the scaffold (no commit)" } else { Write-Output "- commit the scaffold on main" }
  if ($Shape -eq "main-dev") { Write-Output "- create branch dev from main if it does not exist" }
  Write-Output "- set core.hooksPath to .githooks"
  if ($GitHub) {
    if (-not $OriginUrl) { Write-Output "- ask, then create the GitHub repository and push main and dev" }
    Write-Output "- apply the rulesets to the GitHub repository"
  }
  exit 0
}

function Get-RenderedAgents {
  $integration = if ($Shape -eq "main-only") { "none" } else { '`dev`' }
  $settings = [ordered]@{
    "Integration branches"         = $integration
    "Integration branch checks"    = $IntegrationChecks
    "Promotion checks"             = $PromotionChecks
    "Promotion cadence"            = $PromotionCadence
    "Review sign-off role"         = $ReviewRole
    "Pre-release tags"             = $PreRelease
    "Merging a winning experiment" = $MergeWinningExperiment
  }
  $lines = [System.IO.File]::ReadAllText((Join-Path $ScaffoldDir "AGENTS.md")) -split "\r?\n"
  $result = New-Object System.Collections.Generic.List[string]
  $header = $false; $block = ""
  for ($i = 0; $i -lt $lines.Count; $i++) {
    $line = $lines[$i]
    if ($i -eq 0 -and $line -match '^<!--') { $header = $true }
    if ($header) { if ($line -match '-->') { $header = $false }; continue }
    if ($line -match '^<!-- remote: ([a-z-]+) START -->$') { $block = $Matches[1]; continue }
    if ($line -match '^<!-- remote: [a-z-]+ END -->$') { $block = ""; continue }
    if ($block -and $block -ne $RemoteMode) { continue }
    foreach ($key in $settings.Keys) {
      if ($line.StartsWith("- ${key}: ")) { $line = "- ${key}: " + $settings[$key]; break }
    }
    $result.Add($line)
  }
  $text = ($result -join "`n") -replace "\n{3,}", "`n`n"
  $text.Trim("`n") + "`n"
}

function Add-MissingLines([string]$Source, [string]$Dest) {
  $existing = if (Test-Path $Dest) { [System.IO.File]::ReadAllText($Dest) } else { "" }
  $present = $existing -split "\r?\n"
  $add = @(([System.IO.File]::ReadAllText($Source) -split "\r?\n") | Where-Object { $_ -and ($present -notcontains $_) })
  if ($add.Count -eq 0) { return }
  $prefix = if ($existing -and -not $existing.EndsWith("`n")) { "`n" } else { "" }
  [System.IO.File]::AppendAllText($Dest, $prefix + ($add -join "`n") + "`n", $Utf8)
}

New-Item -ItemType Directory -Force -Path (Join-Path $TargetPath ".claude/hooks"), (Join-Path $TargetPath ".githooks") | Out-Null
Copy-Item (Join-Path $ScaffoldDir ".claude/settings.$RemoteMode.json") (Join-Path $TargetPath ".claude/settings.json")
Copy-Item (Join-Path $ScaffoldDir ".claude/hooks/git-guard.sh") (Join-Path $TargetPath ".claude/hooks/git-guard.sh")
foreach ($hook in "pre-commit", "pre-merge-commit", "commit-msg") {
  Copy-Item (Join-Path $ScaffoldDir ".githooks/$hook") (Join-Path $TargetPath ".githooks/$hook")
}
Copy-Item (Join-Path $ScaffoldDir ".githooks/pre-push.$RemoteMode") (Join-Path $TargetPath ".githooks/pre-push")
$OnWindows = ($PSVersionTable.PSVersion.Major -lt 6) -or $IsWindows
if (-not $OnWindows) {
  Invoke-Native "chmod" @("+x", (Join-Path $TargetPath ".githooks/pre-commit"), (Join-Path $TargetPath ".githooks/pre-merge-commit"),
    (Join-Path $TargetPath ".githooks/commit-msg"), (Join-Path $TargetPath ".githooks/pre-push"),
    (Join-Path $TargetPath ".claude/hooks/git-guard.sh")) | Out-Null
}
[System.IO.File]::WriteAllText((Join-Path $TargetPath $AgentsDest), (Get-RenderedAgents), $Utf8)
Add-MissingLines (Join-Path $ScaffoldDir ".gitignore") (Join-Path $TargetPath ".gitignore")
Add-MissingLines (Join-Path $ScaffoldDir ".gitattributes") (Join-Path $TargetPath ".gitattributes")
Write-Output "Wrote the scaffold files."

if (-not $IsRepo) { Assert-Git @("init", "-q") "git init failed" | Out-Null; Write-Output "Initialized a new repository." }
if (-not $HasCommits) { Assert-Git @("symbolic-ref", "HEAD", "refs/heads/main") "setting the branch to main failed" | Out-Null }
Assert-Git (@("add") + $ScaffoldPaths) "staging the scaffold failed" | Out-Null
Assert-Git @("add", "--chmod=+x", ".claude/hooks/git-guard.sh", ".githooks") "marking the hooks executable failed" | Out-Null
if ($HasCommits) {
  Write-Output "Staged the scaffold files; nothing was committed."
} else {
  Assert-Git @("commit", "-q", "--no-verify", "-m", "chore: add git scaffold") `
    "the commit failed; set git user.name and user.email, then run in ${TargetPath}: git commit --no-verify -m `"chore: add git scaffold`"" | Out-Null
  Write-Output "Committed the scaffold on main."
}
if ($Shape -eq "main-dev" -and -not (Test-Git @("show-ref", "--verify", "-q", "refs/heads/dev"))) {
  if (Test-Git @("show-ref", "--verify", "-q", "refs/heads/main")) {
    Assert-Git @("branch", "dev", "main") "creating branch dev failed" | Out-Null
    Write-Output "Created branch dev from main."
  } else {
    Write-Warn "branch main does not exist; create main and dev yourself"
  }
}
Assert-Git @("config", "core.hooksPath", ".githooks") "setting core.hooksPath failed" | Out-Null
Write-Output "Set core.hooksPath to .githooks."

# GitHub steps never stop the script: the local setup is already done, so a
# failure is reported with the command to finish it by hand.
$Recovery = New-Object System.Collections.Generic.List[string]
if ($GitHub -and -not $OriginUrl) {
  try {
    $answer = Read-Host "Create $Visibility GitHub repository https://github.com/$Owner/$Name and add it as remote origin? [y/N]"
  } catch {
    $answer = ""
  }
  if ($answer -match '^(y|yes)$') {
    $create = Invoke-Native "gh" @("repo", "create", "$Owner/$Name", "--$Visibility", "--source", $TargetPath, "--remote", "origin")
    if ($create.Code -eq 0) {
      $RepoSlug = "$Owner/$Name"
      Write-Output "Created $RepoSlug and added it as origin."
      foreach ($branch in "main", "dev") {
        if (-not (Test-Git @("show-ref", "--verify", "-q", "refs/heads/$branch"))) { continue }
        if (Test-Git @("push", "-q", "--no-verify", "-u", "origin", $branch)) {
          Write-Output "Pushed $branch."
        } else {
          Write-Warn "pushing $branch failed"
          $Recovery.Add("git -C `"$TargetPath`" push --no-verify -u origin $branch")
        }
      }
    } else {
      Write-Warn "creating the GitHub repository failed; the local setup is complete. $($create.Err -join ' ')"
      $Recovery.Add("gh repo create $Owner/$Name --$Visibility --source `"$TargetPath`" --remote origin")
    }
  } else {
    Write-Output "Skipped GitHub repository creation and rulesets."
  }
} elseif ($GitHub) {
  Write-Output "Remote origin already exists ($OriginUrl); skipped repository creation."
}

function Add-Ruleset([string]$File, [string]$Label, [string[]]$Existing) {
  $rulesetName = ([System.IO.File]::ReadAllText($File) | ConvertFrom-Json).name
  if ($Existing -contains $rulesetName) { Write-Output "Ruleset '$rulesetName' already exists; skipped."; return }
  $post = Invoke-Native "gh" @("api", "--method", "POST", "repos/$RepoSlug/rulesets", "--input", $File)
  if ($post.Code -eq 0) {
    Write-Output "Applied ruleset '$rulesetName'."
  } else {
    Write-Warn "applying ruleset '$rulesetName' failed. $($post.Err -join ' ')"
    $script:Recovery.Add("gh api --method POST repos/$RepoSlug/rulesets --input `"$Label`"")
  }
}

if ($RepoSlug) {
  $repoVisibility = (Invoke-Native "gh" @("repo", "view", $RepoSlug, "--json", "visibility", "--jq", ".visibility")).Text
  $repoOwner = $RepoSlug.Split("/")[0]
  $login = (Invoke-Native "gh" @("api", "user", "--jq", ".login")).Text
  $plan = if ($repoOwner -eq $login) { (Invoke-Native "gh" @("api", "user", "--jq", ".plan.name")).Text }
          else { (Invoke-Native "gh" @("api", "orgs/$repoOwner", "--jq", ".plan.name")).Text }
  if ($repoVisibility -eq "PRIVATE" -and $plan -eq "free") {
    Write-Warn "rulesets are not enforced on private repositories on GitHub Free; the server layer is inactive"
  }
  $existing = @((Invoke-Native "gh" @("api", "--paginate", "repos/$RepoSlug/rulesets", "--jq", ".[].name")).Out)
  if ($Shape -eq "main-only") {
    $mainRuleset = [System.IO.Path]::GetTempFileName()
    [System.IO.File]::WriteAllText($mainRuleset,
      ([System.IO.File]::ReadAllText((Join-Path $RulesetsDir "main.json")) -replace '"merge"', '"squash"'), $Utf8)
    Add-Ruleset $mainRuleset "$(Join-Path $RulesetsDir 'main.json') (with `"merge`" changed to `"squash`")" $existing
    Remove-Item $mainRuleset
  } else {
    Add-Ruleset (Join-Path $RulesetsDir "main.json") (Join-Path $RulesetsDir "main.json") $existing
    Add-Ruleset (Join-Path $RulesetsDir "integration.json") (Join-Path $RulesetsDir "integration.json") $existing
  }
  Add-Ruleset (Join-Path $RulesetsDir "hotfix.json") (Join-Path $RulesetsDir "hotfix.json") $existing
}

Write-Output ""
Write-Output "Next steps:"
if ($Recovery.Count -gt 0) {
  Write-Output "- Finish the GitHub steps that failed:"
  $Recovery | ForEach-Object { Write-Output "    $_" }
}
if ($AgentsDest -eq "AGENTS.git.md") { Write-Output "- Merge AGENTS.git.md into AGENTS.md, then delete AGENTS.git.md." }
if ($HasCommits) {
  Write-Output "- Commit the staged scaffold on a task branch: git switch -c chore/git-scaffold; git commit -m `"chore: add git scaffold`". Then merge it into main through a pull request, and into dev."
}
Write-Output "- Add the integration branch checks to .githooks/pre-commit under `"Project checks`"."
if ($RepoSlug) { Write-Output "- Add a pull request title check to the integration branch checks on GitHub, and set the required check name in the main ruleset." }
Write-Output "- Review `"Project settings`" in $AgentsDest."
exit 0
