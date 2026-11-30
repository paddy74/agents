#!/bin/sh
# git-guard: Claude Code PreToolUse hook for the Bash tool.
# Blocks Git and GitHub command-line actions that the AGENTS.md Git section forbids.
# Usage from settings: sh git-guard.sh <push-allowed|no-push>
# Exit 0 allows. Exit 2 blocks, with the reason on stderr. Exit 1 reports a hook error.

mode="${1:-push-allowed}"
case "$mode" in
  push-allowed|no-push) ;;
  *) echo "HOOK ERROR: git-guard: unknown mode '$mode'" >&2; exit 1 ;;
esac

input=$(cat) || { echo "HOOK ERROR: git-guard: cannot read hook input" >&2; exit 1; }
command -v git >/dev/null 2>&1 || { echo "HOOK ERROR: git-guard: git not found" >&2; exit 1; }

json_string() {
  printf '%s' "$input" | tr '\n' ' ' \
    | sed -nE 's/.*"'"$1"'"[[:space:]]*:[[:space:]]*"(([^"\\]|\\.)*)".*/\1/p' \
    | head -n 1 \
    | sed -e 's/\\n/ ; /g' -e 's/\\"/"/g' -e 's/\\\\/\\/g'
}

cmd=$(json_string command)
cwd=$(json_string cwd)
agent_id=$(json_string agent_id)
[ -n "$cwd" ] || cwd=$(pwd)
assumed=""

block() {
  echo "Blocked by git-guard: $1. See the Git section of AGENTS.md." >&2
  exit 2
}

is_main() { [ "$1" = main ]; }
is_integration() { case "$1" in dev|integration/*) return 0 ;; esac; return 1; }
is_protected() { is_main "$1" || is_integration "$1"; }
is_hotfix() { case "$1" in hotfix/*) return 0 ;; esac; return 1; }
unquote() { printf '%s' "$1" | tr -d "\"'"; }

check_push() {
  [ "$mode" = no-push ] && block "this project is in no-push mode; the user pushes"
  force=0; lease=0; delete=0; positional=""
  for token in "$@"; do
    token=$(unquote "$token")
    case "$token" in
      --no-verify) block "--no-verify is not allowed" ;;
      --force|-f) force=1 ;;
      --force-with-lease*) lease=1 ;;
      --force-if-includes) ;;
      --delete|-d) delete=1 ;;
      --mirror|--all|--tags|--follow-tags|--prune) block "$token pushes or deletes more than your own branch" ;;
      --*) ;;
      -*) case "$token" in *f*) force=1 ;; esac
          case "$token" in *d*) delete=1 ;; esac ;;
      *) positional="$positional $token" ;;
    esac
  done
  set -f; set -- $positional; set +f
  [ $# -gt 0 ] && shift
  [ $# -eq 0 ] && set -- "$branch"
  for ref in "$@"; do
    case "$ref" in +*) force=1; ref=${ref#+} ;; esac
    case "$ref" in
      *:*) target=${ref#*:}; [ -z "${ref%%:*}" ] && { delete=1; is_protected "${target#refs/heads/}" && block "never delete ${target#refs/heads/}"; } ;;
      *) target=$ref ;;
    esac
    tag=""
    case "$target" in
      refs/tags/*) tag=${target#refs/tags/} ;;
      refs/heads/*) ;;
      *) git -C "$dir" show-ref --verify -q "refs/tags/$target" \
           && ! git -C "$dir" show-ref --verify -q "refs/heads/$target" && tag=$target ;;
    esac
    if [ -n "$tag" ]; then
      case "$tag" in
        archive/experiment/*|v*-rc.*)
          [ -n "$agent_id" ] && block "only the orchestrator pushes tags"
          continue ;;
        *) block "only the user pushes release tags" ;;
      esac
    fi
    target=${target#refs/heads/}
    [ "$target" = HEAD ] && target=$branch
    if is_hotfix "$target"; then
      [ -n "$agent_id" ] && block "only the orchestrator pushes a hotfix branch"
      [ "$force" = 1 ] || [ "$lease" = 1 ] && block "never force-push $target"
      [ "$delete" = 1 ] && block "never delete $target"
      continue
    fi
    if is_integration "$target" && [ -z "$agent_id" ]; then
      [ "$force" = 1 ] && block "never force-push $target"
      [ "$delete" = 1 ] && block "never delete $target"
      [ "$lease" = 1 ] && block "never force-push $target"
      continue
    fi
    is_protected "$target" && block "agents never push $target"
  done
  [ "$force" = 1 ] && block "use --force-with-lease, only on your own task branch"
  [ "$delete" = 1 ] && [ -z "$*" ] && block "branch deletion needs an explicit branch name"
  return 0
}

check_git() {
  dir=$cwd
  while [ $# -gt 0 ]; do
    case "$1" in
      -C) case "$2" in /*|[A-Za-z]:*) dir=$2 ;; *) dir="$dir/$2" ;; esac; shift 2 ;;
      -c) case "$2" in *[Hh][Oo][Oo][Kk][Ss][Pp][Aa][Tt][Hh]*) block "core.hooksPath must not be changed" ;; esac; shift 2 ;;
      --git-dir*|--work-tree*) block "use -C instead of --git-dir or --work-tree" ;;
      -*) shift ;;
      *) break ;;
    esac
  done
  [ $# -gt 0 ] || return 0
  sub=$1; shift
  branch=$(git -C "$dir" symbolic-ref --short -q HEAD 2>/dev/null)
  [ -n "$assumed" ] && branch=$assumed
  case "$sub" in
    checkout|switch)
      new=""; take=0
      for token in "$@"; do
        token=$(unquote "$token")
        if [ "$take" = 1 ]; then new=$token; break; fi
        case "$token" in
          --) break ;;
          -b|-B|-c|-C|--orphan) take=1 ;;
          -*) ;;
          *) git -C "$dir" show-ref --verify -q "refs/heads/$token" && { new=$token; break; } ;;
        esac
      done
      [ -n "$new" ] && assumed=$new
      ;;
    commit)
      for token in "$@"; do
        case "$token" in
          --no-verify|-n) block "--no-verify is not allowed" ;;
          --*) ;;
          -*n*) block "--no-verify (-n) is not allowed" ;;
          --amend) is_protected "$branch" && block "never rewrite history on $branch" ;;
        esac
      done
      is_main "$branch" && block "never commit to main"
      [ -n "$agent_id" ] && is_integration "$branch" && block "sub-agents never commit to an integration branch"
      [ -n "$agent_id" ] && is_hotfix "$branch" && block "sub-agents never commit on a hotfix branch"
      ;;
    merge|cherry-pick|revert|am|pull)
      for token in "$@"; do [ "$token" = --no-verify ] && block "--no-verify is not allowed"; done
      is_main "$branch" && block "only the user changes main"
      [ -n "$agent_id" ] && is_integration "$branch" && block "sub-agents never merge into an integration branch"
      [ -n "$agent_id" ] && is_hotfix "$branch" && block "sub-agents never commit on a hotfix branch"
      ;;
    rebase|filter-branch|filter-repo|update-ref|replace)
      [ "$sub" = rebase ] || block "git $sub rewrites history"
      is_protected "$branch" && block "never rewrite history on $branch"
      ;;
    reset)
      if is_protected "$branch"; then
        targets=0; commit_target=0
        for token in "$@"; do
          case "$token" in
            --) break ;;
            --hard|--soft|--mixed|--keep|--merge) block "never move $branch with git reset" ;;
            -*) ;;
            *) targets=$((targets + 1))
               [ "$token" != HEAD ] && git -C "$dir" rev-parse --verify -q "$token^{commit}" >/dev/null && commit_target=1 ;;
          esac
        done
        [ "$targets" = 1 ] && [ "$commit_target" = 1 ] && block "never move $branch with git reset"
      fi
      ;;
    branch)
      action=""; names=""
      for token in "$@"; do
        case "$token" in
          -d|-D|--delete) action=delete ;;
          -m|-M|--move) action=move ;;
          -f|--force) [ -z "$action" ] && action=force ;;
          -*) ;;
          *) names="$names $(unquote "$token")" ;;
        esac
      done
      set -f; set -- $names; set +f
      case "$action" in
        delete) for name in "$@"; do is_protected "$name" && block "never delete $name"; done ;;
        move) if [ $# -le 1 ]; then is_protected "$branch" && block "never rename $branch"
              else is_protected "$1" && block "never rename $1"; fi ;;
        force) is_protected "$1" && block "never reset $1 with git branch --force" ;;
      esac
      ;;
    config)
      for token in "$@"; do
        case "$token" in *[Hh][Oo][Oo][Kk][Ss][Pp][Aa][Tt][Hh]*) block "core.hooksPath must not be changed" ;; esac
      done
      ;;
    push) check_push "$@" ;;
  esac
  return 0
}

check_gh() {
  [ "$1" = pr ] && [ "$2" = merge ] || { [ "$1" = release ] && block "only the user creates releases"; return 0; }
  [ "$mode" = no-push ] && block "this project is in no-push mode; merges happen locally"
  squash=0
  for token in "$@"; do
    case "$token" in
      --admin) block "--admin bypasses branch protection" ;;
      --merge|-m|--rebase|-r) block "agents merge task branches with --squash only" ;;
      --squash|-s) squash=1 ;;
    esac
  done
  [ "$squash" = 1 ] || block "agents merge task branches with --squash only"
  [ -n "$agent_id" ] && block "only the orchestrator merges task branches"
  number=""; repo=""; take_repo=0
  shift 2
  for token in "$@"; do
    if [ "$take_repo" = 1 ]; then repo=$token; take_repo=0; continue; fi
    case "$token" in
      --repo|-R) take_repo=1 ;;
      --repo=*) repo=${token#--repo=} ;;
      -*) ;;
      *) [ -z "$number" ] && number=$token ;;
    esac
  done
  base=$(cd "$cwd" 2>/dev/null && gh pr view $number ${repo:+--repo "$repo"} --json baseRefName --jq .baseRefName 2>/dev/null)
  [ -n "$base" ] || block "could not confirm the pull request's target branch"
  is_main "$base" && block "only the user merges into main"
}

printf '%s\n' "$cmd" | tr ';|&' '\n\n\n' | {
  while IFS= read -r segment; do
    set -f; set -- $segment; set +f
    while [ $# -gt 0 ]; do
      case "$1" in *=*|command|env|exec|time|sudo) shift ;; *) break ;; esac
    done
    [ $# -gt 0 ] || continue
    tool=$(unquote "$1"); shift
    case "$tool" in
      git|*/git|git.exe|*/git.exe|*\\git.exe) check_git "$@" ;;
      gh|*/gh|gh.exe|*/gh.exe|*\\gh.exe) check_gh "$@" ;;
    esac
  done
  exit 0
}
