#!/usr/bin/env bash
# init-git-scaffold.sh: set up the base Git and GitHub scaffold in a repository.
# Run with --help for the options.
set -euo pipefail

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
scaffold_dir="$script_dir/../scaffold"
rulesets_dir="$script_dir/../github/rulesets"

target="."
remote_mode="no-push"
shape="main-dev"
integration_checks="lint, unit tests"
promotion_checks="full test suite, deployment to the review environment"
promotion_cadence="at releases"
review_role="the user"
pre_release="off"
winning_experiment="off"
github=0
owner=""
name=""
visibility="private"
dry_run=0

usage() {
  cat <<'USAGE'
Usage: init-git-scaffold.sh [options]

Sets up the base Git and GitHub scaffold in a new or existing repository.
Does nothing if any scaffold file already exists. If only AGENTS.md exists,
writes the Git section to AGENTS.git.md instead and continues.

Options:
  --target <folder>              Folder to set up (default: current folder).
  --remote-mode <mode>           push-allowed or no-push (default: no-push).
  --shape <shape>                main-dev or main-only (default: main-dev).
  --integration-checks <text>    AGENTS.md setting (default: lint, unit tests).
  --promotion-checks <text>      AGENTS.md setting.
  --promotion-cadence <text>     AGENTS.md setting (default: at releases).
  --review-role <text>           AGENTS.md setting (default: the user).
  --pre-release <version|off>    AGENTS.md setting (default: off).
  --merge-winning-experiment <on|off>
                                 AGENTS.md setting (default: off).
  --github                       Also create the GitHub repository (after a
                                 confirmation) and apply the rulesets.
  --owner <owner>                GitHub owner (default: the signed-in user).
  --name <name>                  GitHub repository name (default: folder name).
  --visibility <private|public>  GitHub visibility (default: private).
  --dry-run                      Print what would happen and change nothing.
  --help                         Show this help.
USAGE
}

die() { echo "error: $*" >&2; exit 1; }
warn() { echo "warning: $*" >&2; }

need_value() { [ $# -ge 2 ] && [ -n "$2" ] || die "$1 needs a value"; }

while [ $# -gt 0 ]; do
  case "$1" in
    --target) need_value "$@"; target=$2; shift 2 ;;
    --remote-mode) need_value "$@"; remote_mode=$2; shift 2 ;;
    --shape) need_value "$@"; shape=$2; shift 2 ;;
    --integration-checks) need_value "$@"; integration_checks=$2; shift 2 ;;
    --promotion-checks) need_value "$@"; promotion_checks=$2; shift 2 ;;
    --promotion-cadence) need_value "$@"; promotion_cadence=$2; shift 2 ;;
    --review-role) need_value "$@"; review_role=$2; shift 2 ;;
    --pre-release) need_value "$@"; pre_release=$2; shift 2 ;;
    --merge-winning-experiment) need_value "$@"; winning_experiment=$2; shift 2 ;;
    --github) github=1; shift ;;
    --owner) need_value "$@"; owner=$2; shift 2 ;;
    --name) need_value "$@"; name=$2; shift 2 ;;
    --visibility) need_value "$@"; visibility=$2; shift 2 ;;
    --dry-run) dry_run=1; shift ;;
    --help|-h) usage; exit 0 ;;
    *) die "unknown option: $1 (see --help)" ;;
  esac
done

case "$remote_mode" in push-allowed|no-push) ;; *) die "--remote-mode must be push-allowed or no-push" ;; esac
case "$shape" in main-dev|main-only) ;; *) die "--shape must be main-dev or main-only" ;; esac
case "$visibility" in private|public) ;; *) die "--visibility must be private or public" ;; esac
case "$winning_experiment" in on|off) ;; *) die "--merge-winning-experiment must be on or off" ;; esac
command -v git >/dev/null 2>&1 || die "git is not installed"
[ -f "$scaffold_dir/AGENTS.md" ] || die "scaffold files not found at $scaffold_dir"

# Resolve the target. A missing target is created later; refuse one that would
# land inside another repository.
case "$target" in /*) ;; *) target="$PWD/$target" ;; esac
[ ! -e "$target" ] || [ -d "$target" ] || die "$target exists and is not a folder"
target_exists=0
if [ -d "$target" ]; then
  target_exists=1
  target=$(cd "$target" && pwd -P)
else
  ancestor=$(dirname "$target")
  while [ ! -d "$ancestor" ]; do ancestor=$(dirname "$ancestor"); done
  if top=$(git -C "$ancestor" rev-parse --show-toplevel 2>/dev/null); then
    die "$target would be inside another repository ($top); nothing was changed"
  fi
fi

# Refuse to change anything if a scaffold file already exists.
managed=(.claude/settings.json .claude/hooks/git-guard.sh .githooks/pre-commit
  .githooks/pre-merge-commit .githooks/commit-msg .githooks/pre-push)
conflicts=()
for file in "${managed[@]}"; do [ -e "$target/$file" ] && conflicts+=("$file"); done
agents_dest="AGENTS.md"
if [ -e "$target/AGENTS.md" ]; then
  agents_dest="AGENTS.git.md"
  [ -e "$target/AGENTS.git.md" ] && conflicts+=("AGENTS.git.md")
fi
if [ ${#conflicts[@]} -gt 0 ]; then
  echo "error: these scaffold files already exist in $target; nothing was changed:" >&2
  printf '  %s\n' "${conflicts[@]}" >&2
  exit 1
fi

# Inspect the repository.
is_repo=0; has_commits=0; origin_url=""
if [ "$target_exists" = 1 ] && git -C "$target" rev-parse --git-dir >/dev/null 2>&1; then
  top=$(cd "$(git -C "$target" rev-parse --show-toplevel)" && pwd -P)
  [ "$top" = "$target" ] || die "$target is inside another repository ($top); use its top folder"
  is_repo=1
  git -C "$target" rev-parse --verify -q HEAD >/dev/null && has_commits=1
  hooks_path=$(git -C "$target" config --get core.hooksPath || true)
  [ -z "$hooks_path" ] || [ "$hooks_path" = .githooks ] \
    || die "core.hooksPath is already set to '$hooks_path'; nothing was changed"
  origin_url=$(git -C "$target" remote get-url origin 2>/dev/null || true)

  # Refuse to run on a repository with uncommitted changes or an operation in progress.
  operations=()
  for marker in rebase-merge:rebase rebase-apply:"rebase or am" MERGE_HEAD:merge \
      CHERRY_PICK_HEAD:cherry-pick REVERT_HEAD:revert BISECT_LOG:bisect sequencer:"cherry-pick or revert sequence"; do
    path=$(git -C "$target" rev-parse --git-path "${marker%%:*}")
    case "$path" in /*) ;; *) path="$target/$path" ;; esac
    [ -e "$path" ] && operations+=("${marker#*:}")
  done
  if [ ${#operations[@]} -gt 0 ]; then
    echo "error: $target has an operation in progress: ${operations[*]}. Finish or abort it first; nothing was changed." >&2
    exit 1
  fi
  if [ "$has_commits" = 1 ] && ! git -C "$target" symbolic-ref -q HEAD >/dev/null; then
    die "$target is on a detached HEAD; switch to a branch first; nothing was changed"
  fi
  changes=$(git -C "$target" status --porcelain --untracked-files=no)
  if [ -n "$changes" ]; then
    echo "error: $target has staged or unstaged changes. Commit or stash them first; nothing was changed:" >&2
    printf '%s\n' "$changes" | head -n 10 | sed 's/^/  /' >&2
    [ "$(printf '%s\n' "$changes" | wc -l)" -gt 10 ] && echo "  ..." >&2
    exit 1
  fi
  echo "Working tree: no staged or unstaged changes (untracked files are left alone)."
  if [ "$has_commits" = 1 ] && ! git -C "$target" show-ref --verify -q refs/heads/main; then
    warn "this repository has no branch main; the rules expect main. Rename the default branch with: git branch -m <current> main"
  fi
fi

# Refuse if Git would ignore any scaffold file; the commit or staging would fail.
scaffold_paths=("$agents_dest" .claude/settings.json .claude/hooks/git-guard.sh .githooks/pre-commit
  .githooks/pre-merge-commit .githooks/commit-msg .githooks/pre-push .gitignore .gitattributes)
if [ "$is_repo" = 1 ]; then
  check_repo=$target
else
  check_repo=$(mktemp -d)
  git -C "$check_repo" init -q
  [ -f "$target/.gitignore" ] && cp "$target/.gitignore" "$check_repo/.gitignore"
fi
ignored=$(git -C "$check_repo" check-ignore --no-index -- "${scaffold_paths[@]}" || true)
[ "$is_repo" = 1 ] || rm -rf "$check_repo"
if [ -n "$ignored" ]; then
  echo "error: the project's ignore rules would ignore these scaffold files; nothing was changed:" >&2
  printf '%s\n' "$ignored" | sed 's/^/  /' >&2
  exit 1
fi

repo_slug=""
if [ "$github" = 1 ]; then
  command -v gh >/dev/null 2>&1 || die "--github needs the GitHub command-line tool (gh)"
  gh auth status >/dev/null 2>&1 || die "gh is not signed in; run: gh auth login"
  if [ -n "$origin_url" ]; then
    repo_slug=$(printf '%s\n' "${origin_url%/}" | sed -nE 's#^(https://|ssh://git@|git@)github\.com[:/]([^/]+/[^/]+)$#\2#p' | sed 's/\.git$//')
    [ -n "$repo_slug" ] || warn "origin ($origin_url) is not a GitHub repository; the rulesets will be skipped"
  else
    [ -n "$owner" ] || owner=$(gh api user --jq .login)
    [ -n "$name" ] || name=$(basename "$target")
    printf '%s\n' "$owner" | grep -Eq '^[A-Za-z0-9-]+$' || die "GitHub owner '$owner' is not valid; use --owner"
    printf '%s\n' "$name" | grep -Eq '^[A-Za-z0-9._-]+$' \
      || die "'$name' is not a valid GitHub repository name (letters, digits, '.', '_', '-'); use --name"
  fi
fi

[ "$agents_dest" = AGENTS.git.md ] && warn "AGENTS.md already exists. The Git section goes to AGENTS.git.md. Merge it into AGENTS.md: agents do not read AGENTS.git.md."

echo "Target:       $target"
echo "Remote mode:  $remote_mode"
echo "Shape:        $shape"
echo "Repository:   $( [ "$is_repo" = 1 ] && echo "existing$( [ "$has_commits" = 1 ] && echo ", with commits" || echo ", no commits")" || echo "new")"
[ -n "$origin_url" ] && echo "Remote:       origin $origin_url"
[ "$github" = 1 ] && [ -z "$origin_url" ] && echo "GitHub:       create $visibility repository $owner/$name after confirmation"

if [ "$dry_run" = 1 ]; then
  echo
  echo "Dry run. Would:"
  [ "$target_exists" = 1 ] || echo "- create folder $target"
  echo "- write $agents_dest, .claude/settings.json, .claude/hooks/git-guard.sh, .githooks/ hooks"
  echo "- add missing lines to .gitignore and .gitattributes"
  [ "$is_repo" = 1 ] || echo "- run git init with branch main"
  if [ "$has_commits" = 1 ]; then echo "- stage the scaffold (no commit)"; else echo "- commit the scaffold on main"; fi
  [ "$shape" = main-dev ] && echo "- create branch dev from main if it does not exist"
  echo "- set core.hooksPath to .githooks"
  if [ "$github" = 1 ]; then
    [ -z "$origin_url" ] && echo "- ask, then create the GitHub repository and push main and dev"
    echo "- apply the rulesets to the GitHub repository"
  fi
  exit 0
fi

render_agents() {
  if [ "$shape" = main-only ]; then integration="none"; else integration='`dev`'; fi
  KEEP="$remote_mode" INTEGRATION="$integration" ICHECKS="$integration_checks" \
  PCHECKS="$promotion_checks" CADENCE="$promotion_cadence" ROLE="$review_role" \
  PRERELEASE="$pre_release" WINNER="$winning_experiment" awk '
    NR == 1 && /^<!--/ { header = 1 }
    header { if (/-->/) header = 0; next }
    /^<!-- remote: [a-z-]+ START -->$/ { block = $3; next }
    /^<!-- remote: [a-z-]+ END -->$/ { block = ""; next }
    block != "" && block != ENVIRON["KEEP"] { next }
    /^- Integration branches: / { print "- Integration branches: " ENVIRON["INTEGRATION"]; next }
    /^- Integration branch checks: / { print "- Integration branch checks: " ENVIRON["ICHECKS"]; next }
    /^- Promotion checks: / { print "- Promotion checks: " ENVIRON["PCHECKS"]; next }
    /^- Promotion cadence: / { print "- Promotion cadence: " ENVIRON["CADENCE"]; next }
    /^- Review sign-off role: / { print "- Review sign-off role: " ENVIRON["ROLE"]; next }
    /^- Pre-release tags: / { print "- Pre-release tags: " ENVIRON["PRERELEASE"]; next }
    /^- Merging a winning experiment: / { print "- Merging a winning experiment: " ENVIRON["WINNER"]; next }
    { print }
  ' "$scaffold_dir/AGENTS.md" | awk 'NF { blank = 0 } !NF { if (blank || NR == 1) next; blank = 1 } { print }'
}

append_missing_lines() {
  source_file=$1; dest_file=$2
  touch "$dest_file"
  if [ -s "$dest_file" ] && [ -n "$(tail -c 1 "$dest_file" | tr -d '\r')" ]; then echo >> "$dest_file"; fi
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    tr -d '\r' < "$dest_file" | grep -qxF -- "$line" || printf '%s\n' "$line" >> "$dest_file"
  done < "$source_file"
}

mkdir -p "$target/.claude/hooks" "$target/.githooks"
cp "$scaffold_dir/.claude/settings.$remote_mode.json" "$target/.claude/settings.json"
cp "$scaffold_dir/.claude/hooks/git-guard.sh" "$target/.claude/hooks/git-guard.sh"
for hook in pre-commit pre-merge-commit commit-msg; do
  cp "$scaffold_dir/.githooks/$hook" "$target/.githooks/$hook"
done
cp "$scaffold_dir/.githooks/pre-push.$remote_mode" "$target/.githooks/pre-push"
chmod +x "$target/.githooks/"* "$target/.claude/hooks/git-guard.sh"
render_agents > "$target/$agents_dest"
append_missing_lines "$scaffold_dir/.gitignore" "$target/.gitignore"
append_missing_lines "$scaffold_dir/.gitattributes" "$target/.gitattributes"
echo "Wrote the scaffold files."

git_target() { git -C "$target" "$@"; }
if [ "$is_repo" = 0 ]; then
  git_target init -q
  echo "Initialized a new repository."
fi
[ "$has_commits" = 1 ] || git_target symbolic-ref HEAD refs/heads/main
git_target add -- "${scaffold_paths[@]}"
git_target add --chmod=+x -- .claude/hooks/git-guard.sh .githooks
if [ "$has_commits" = 1 ]; then
  echo "Staged the scaffold files; nothing was committed."
else
  git_target commit -q --no-verify -m "chore: add git scaffold" \
    || die "the commit failed; set git user.name and user.email, then run in $target: git commit --no-verify -m \"chore: add git scaffold\""
  echo "Committed the scaffold on main."
fi
if [ "$shape" = main-dev ] && ! git_target show-ref --verify -q refs/heads/dev; then
  if git_target show-ref --verify -q refs/heads/main; then
    git_target branch dev main
    echo "Created branch dev from main."
  else
    warn "branch main does not exist; create main and dev yourself"
  fi
fi
git_target config core.hooksPath .githooks
echo "Set core.hooksPath to .githooks."

# GitHub steps never stop the script: the local setup is already done, so a
# failure is reported with the command to finish it by hand.
recovery=()
if [ "$github" = 1 ] && [ -z "$origin_url" ]; then
  printf 'Create %s GitHub repository https://github.com/%s/%s and add it as remote origin? [y/N] ' \
    "$visibility" "$owner" "$name"
  read -r answer || answer=""
  case "$(printf '%s' "$answer" | tr '[:upper:]' '[:lower:]')" in
    y|yes)
      if gh repo create "$owner/$name" "--$visibility" --source "$target" --remote origin >/dev/null; then
        repo_slug="$owner/$name"
        echo "Created $repo_slug and added it as origin."
        for branch in main dev; do
          git_target show-ref --verify -q "refs/heads/$branch" || continue
          if git_target push -q --no-verify -u origin "$branch"; then
            echo "Pushed $branch."
          else
            warn "pushing $branch failed"
            recovery+=("git -C \"$target\" push --no-verify -u origin $branch")
          fi
        done
      else
        warn "creating the GitHub repository failed; the local setup is complete"
        recovery+=("gh repo create $owner/$name --$visibility --source \"$target\" --remote origin")
      fi
      ;;
    *) echo "Skipped GitHub repository creation and rulesets." ;;
  esac
elif [ "$github" = 1 ]; then
  echo "Remote origin already exists ($origin_url); skipped repository creation."
fi

apply_ruleset() {
  file=$1; label=$2
  ruleset_name=$(sed -nE 's/^ *"name": "(.*)",?$/\1/p' "$file" | head -n 1)
  if printf '%s\n' "$existing_rulesets" | grep -qxF -- "$ruleset_name"; then
    echo "Ruleset '$ruleset_name' already exists; skipped."
  elif gh api --method POST "repos/$repo_slug/rulesets" --input "$file" >/dev/null; then
    echo "Applied ruleset '$ruleset_name'."
  else
    warn "applying ruleset '$ruleset_name' failed"
    recovery+=("gh api --method POST repos/$repo_slug/rulesets --input \"$label\"")
  fi
}

if [ -n "$repo_slug" ]; then
  repo_visibility=$(gh repo view "$repo_slug" --json visibility --jq .visibility 2>/dev/null || true)
  repo_owner=${repo_slug%%/*}
  if [ "$repo_owner" = "$(gh api user --jq .login 2>/dev/null || true)" ]; then
    plan=$(gh api user --jq .plan.name 2>/dev/null || true)
  else
    plan=$(gh api "orgs/$repo_owner" --jq .plan.name 2>/dev/null || true)
  fi
  if [ "$repo_visibility" = PRIVATE ] && [ "$plan" = free ]; then
    warn "rulesets are not enforced on private repositories on GitHub Free; the server layer is inactive"
  fi
  existing_rulesets=$(gh api --paginate "repos/$repo_slug/rulesets" --jq '.[].name' 2>/dev/null || true)
  if [ "$shape" = main-only ]; then
    main_ruleset=$(mktemp)
    sed 's/"merge"/"squash"/' "$rulesets_dir/main.json" > "$main_ruleset"
    apply_ruleset "$main_ruleset" "$rulesets_dir/main.json (with \"merge\" changed to \"squash\")"
    rm -f "$main_ruleset"
  else
    apply_ruleset "$rulesets_dir/main.json" "$rulesets_dir/main.json"
    apply_ruleset "$rulesets_dir/integration.json" "$rulesets_dir/integration.json"
  fi
  apply_ruleset "$rulesets_dir/hotfix.json" "$rulesets_dir/hotfix.json"
fi

echo
echo "Next steps:"
if [ ${#recovery[@]} -gt 0 ]; then
  echo "- Finish the GitHub steps that failed:"
  printf '    %s\n' "${recovery[@]}"
fi
[ "$agents_dest" = AGENTS.git.md ] && echo "- Merge AGENTS.git.md into AGENTS.md, then delete AGENTS.git.md."
[ "$has_commits" = 1 ] && echo "- Commit the staged scaffold on a task branch: git switch -c chore/git-scaffold && git commit -m \"chore: add git scaffold\". Then merge it into main through a pull request, and into dev."
echo "- Add the integration branch checks to .githooks/pre-commit under \"Project checks\"."
[ -n "$repo_slug" ] && echo "- Add a pull request title check to the integration branch checks on GitHub, and set the required check name in the main ruleset."
echo "- Review \"Project settings\" in $agents_dest."
exit 0
