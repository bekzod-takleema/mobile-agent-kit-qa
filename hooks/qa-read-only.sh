#!/bin/bash
# PreToolUse hook for the qa agent only (registered in agents/qa.md frontmatter,
# not in settings.json). QA may build, install, run and read anything; it may not
# change the code, the git state, the tracker or the person's screen.
#   Write/Edit/MultiEdit/NotebookEdit: only files under .agent/qa/ (or a temp folder)
#   Bash: blocks git commands that change history, branches or the working tree;
#         gh writes (PRs, issues, releases, POST/PATCH/DELETE api calls);
#         in-place editors and formatters (sed -i, perl -i, swiftformat, ktlint -F,
#         swiftlint --fix, gradle *Format/spotlessApply, patch);
#         redirects, cp, mv, rm, touch, tee into anything outside .agent/qa/ or temp;
#         anything that opens a window (open, osascript, emulator without -no-window).
# Blocks with exit 2 and the reason on stderr. Fails closed without jq.
set +u
if ! command -v jq >/dev/null 2>&1; then
  echo "qa-read-only: jq is not installed, so the qa agent cannot run safely. Install jq and retry." >&2
  exit 2
fi

input="$(cat)"
tool="$(printf '%s' "$input" | jq -r '.tool_name // empty' 2>/dev/null)"
[ -n "$tool" ] || { echo "qa-read-only: could not read the hook input; blocking to stay safe." >&2; exit 2; }

reasons=""
block() { reasons="${reasons}- $1
"; }

cwd="$(printf '%s' "$input" | jq -r '.cwd // empty' 2>/dev/null)"
root="$(git -C "${cwd:-$PWD}" rev-parse --show-toplevel 2>/dev/null)"

allowed_path() {
  local p
  p="$(printf '%s' "$1" | tr -s '/')"
  case "$p" in */../*|../*|*/..|..) return 1 ;; esac
  case "$p" in
    */.agent/qa/*|.agent/qa/*) return 0 ;;
  esac
  if [ -n "$root" ]; then
    case "$p" in "$root"/*|"${root#/private}"/*) return 1 ;; esac
  fi
  case "$p" in
    /dev/null|/dev/stdout|/dev/stderr|/dev/fd/*) return 0 ;;
    /tmp/*|/private/tmp/*|/var/folders/*|/private/var/folders/*) return 0 ;;
  esac
  if [ -n "${TMPDIR:-}" ]; then
    case "$p" in "${TMPDIR%/}"/*) return 0 ;; esac
  fi
  return 1
}

tokenize() {
  printf '%s' "$1" | awk '
  BEGIN { RS = "\001"; US = sprintf("%c", 31) }
  {
    q = ""; w = ""; line = ""; n = length($0)
    for (i = 1; i <= n; i++) {
      c = substr($0, i, 1)
      if (q != "") {
        if (c == q) { q = ""; continue }
        if (c == "\\" && q == "\"" && i < n) { i++; w = w substr($0, i, 1); continue }
        if (c == "\n") c = " "
        w = w c; continue
      }
      if (c == "\"" || c == "\047") { q = c; continue }
      if (c == "\\" && i < n) { i++; w = w substr($0, i, 1); continue }
      if (c == " " || c == "\t") { if (w != "") { line = line w US; w = "" } continue }
      if (c == ";" || c == "|" || c == "&" || c == "\n") {
        if (w != "") { line = line w US; w = "" }
        if (line != "") print line
        line = ""; continue
      }
      w = w c
    }
    if (w != "") line = line w US
    if (line != "") print line
  }'
}

need_allowed() { # what, paths...
  local what="$1" p; shift
  for p in "$@"; do
    allowed_path "$p" || block "$what '$p' is outside .agent/qa/. QA writes only its report and evidence."
  done
}

positional() { local a; for a in "$@"; do case "$a" in -*) ;; *) printf '%s\n' "$a" ;; esac; done; }

check_git() {
  local i=0 sub a
  local -a g=("$@")
  while [ "$i" -lt "${#g[@]}" ]; do
    case "${g[$i]}" in
      -C|-c|--git-dir|--work-tree) i=$((i + 2)) ;;
      -*) i=$((i + 1)) ;;
      *) break ;;
    esac
  done
  sub="${g[$i]:-}"; i=$((i + 1))
  case "$sub" in
    commit|push|merge|rebase|reset|checkout|switch|restore|stash|cherry-pick|revert|am|apply|clean|rm|mv|tag|notes|update-ref|filter-branch|pull|init|clone)
      block "git $sub changes the repository. QA reads git (log, diff, show, grep, blame) and never changes it." ;;
    branch)
      for a in "${g[@]:$i}"; do
        case "$a" in --show-current|--list|-a|--all|-r|--remotes|-v|-vv|--contains|--merged|--no-merged) ;;
          *) block "git branch $a changes branches. QA only lists them."; break ;; esac
      done ;;
    worktree)
      for a in "${g[@]:$i}"; do
        case "$a" in -b|-B) block "git worktree with $a creates a branch. Use 'git worktree add --detach <temp path> <ref>' to build another version."; break ;; esac
      done ;;
  esac
}

check_gh() {
  local area="${1:-}" act="${2:-}" a prev=""
  case "$area $act" in
    "pr create"|"pr merge"|"pr comment"|"pr review"|"pr edit"|"pr close"|"pr reopen"|"pr ready"|"pr lock"|"pr checkout"|\
    "issue create"|"issue comment"|"issue edit"|"issue close"|"issue reopen"|"issue delete"|"issue transfer"|"issue lock"|\
    "release create"|"release edit"|"release delete"|"release upload")
      block "gh $area $act writes to GitHub. QA puts findings in its report; people post them." ; return ;;
  esac
  if [ "$area" = "api" ]; then
    for a in "$@"; do
      if [ "$prev" = "-X" ] || [ "$prev" = "--method" ]; then
        case "$a" in GET|get) ;; *) block "gh api -X $a writes to GitHub." ;; esac
      fi
      case "$a" in
        --method=*) case "${a#--method=}" in GET|get) ;; *) block "gh api $a writes to GitHub." ;; esac ;;
        -f|-F|--field|--raw-field|--input) block "gh api with $a sends a POST. QA only reads." ;;
      esac
      prev="$a"
    done
  fi
}

check_words() { # one command's words
  local -a w=("$@")
  local i=0 j prog a t
  for ((j = 0; j < ${#w[@]}; j++)); do
    if [[ "${w[$j]}" =~ ^[0-9]*\>\>?\|?(.*)$ ]]; then
      t="${BASH_REMATCH[1]}"
      [ -z "$t" ] && t="${w[$((j + 1))]:-}"
      case "$t" in ''|\&*) ;; *) need_allowed "Redirect to" "$t" ;; esac
    fi
  done
  while [ "$i" -lt "${#w[@]}" ] && [[ "${w[$i]}" =~ ^[A-Za-z_][A-Za-z0-9_]*=|^(sudo|command|exec|time|nohup|env|xcrun)$ ]]; do i=$((i + 1)); done
  [ "$i" -lt "${#w[@]}" ] || return 0
  prog="${w[$i]##*/}"; i=$((i + 1))
  local -a rest=("${w[@]:$i}")
  case "$prog" in
    git) check_git "${rest[@]}" ;;
    gh) check_gh "${rest[@]}" ;;
    sed|gsed) for a in "${rest[@]}"; do if [[ "$a" =~ ^-[nEersuz]*i|^--in-place ]]; then block "sed $a edits files in place."; break; fi; done ;;
    perl) for a in "${rest[@]}"; do if [[ "$a" =~ ^-[plnaw0]*i ]]; then block "perl $a edits files in place."; break; fi; done ;;
    patch) block "patch changes source files." ;;
    swiftformat) case " ${rest[*]} " in *" --lint "*) ;; *) block "swiftformat rewrites source files. Use 'swiftformat --lint' to report." ;; esac ;;
    swiftlint) case " ${rest[*]} " in *" --fix "*|*" autocorrect "*|*" --autocorrect "*) block "swiftlint --fix rewrites source files." ;; esac ;;
    ktlint) for a in "${rest[@]}"; do case "$a" in -F|--format) block "ktlint $a rewrites source files."; break ;; esac; done ;;
    gradlew|gradle) for a in "${rest[@]}"; do case "$a" in *ktlintFormat|*spotlessApply|*detektFormat|*Format) block "gradle $a rewrites source files."; break ;; esac; done ;;
    cp|ditto|rsync|install|ln)
      t="$(positional "${rest[@]}" | tail -n 1)"
      [ -n "$t" ] && need_allowed "$prog into" "$t" ;;
    mv)
      while IFS= read -r t; do [ -n "$t" ] && need_allowed "mv of" "$t"; done <<EOF
$(positional "${rest[@]}")
EOF
      ;;
    rm|rmdir|unlink|touch|truncate|shred|tee)
      while IFS= read -r t; do [ -n "$t" ] && need_allowed "$prog of" "$t"; done <<EOF
$(positional "${rest[@]}")
EOF
      ;;
    dd) for a in "${rest[@]}"; do case "$a" in of=*) need_allowed "dd of=" "${a#of=}" ;; esac; done ;;
    find)
      for ((j = 0; j < ${#rest[@]}; j++)); do
        case "${rest[$j]}" in
          -delete) block "find -delete removes files." ;;
          -exec|-execdir|-ok|-okdir)
            local -a sub=(); j=$((j + 1))
            while [ "$j" -lt "${#rest[@]}" ] && [ "${rest[$j]}" != ";" ] && [ "${rest[$j]}" != "+" ]; do sub+=("${rest[$j]}"); j=$((j + 1)); done
            [ "${#sub[@]}" -gt 0 ] && check_words "${sub[@]}" ;;
        esac
      done ;;
    xargs)
      j=0; while [ "$j" -lt "${#rest[@]}" ] && [[ "${rest[$j]}" == -* ]]; do j=$((j + 1)); done
      [ "$j" -lt "${#rest[@]}" ] && check_words "${rest[@]:$j}" ;;
    bash|sh|zsh)
      for ((j = 0; j < ${#rest[@]}; j++)); do
        [ "${rest[$j]}" = "-c" ] && check_string "${rest[$((j + 1))]:-}"
      done ;;
    eval) check_string "${rest[*]}" ;;
    npx|bunx|pnpx)
      j=0; while [ "$j" -lt "${#rest[@]}" ]; do
        case "${rest[$j]}" in -p|--package) j=$((j + 2)) ;; -*) j=$((j + 1)) ;; *) break ;; esac
      done
      [ "$j" -lt "${#rest[@]}" ] && { local -a sub=("${rest[@]:$j}"); sub[0]="${sub[0]%@*}"; [ -n "${sub[0]}" ] || sub[0]="${rest[$j]}"; check_words "${sub[@]}"; } ;;
    agent-device)
      for a in "${rest[@]}"; do case "$a" in --launch-args=--window|--window) block "agent-device $a opens a simulator window. Launches are headless by default; drop the flag."; break ;; esac; done ;;
    maestro)
      case " ${rest[*]} " in *" studio "*) block "maestro studio opens a browser window. Use 'maestro test' and 'maestro hierarchy' headless." ;; esac ;;
    open|osascript) block "$prog opens windows or controls apps on the person's screen. Stay headless: simctl and adb only." ;;
    emulator)
      case " ${rest[*]} " in *" -no-window "*|*" -list-avds "*) ;; *) block "emulator without -no-window opens a window. Add -no-window -no-audio." ;; esac ;;
  esac
}

check_string() {
  local seg
  while IFS= read -r seg; do
    [ -n "$seg" ] || continue
    local -a words=()
    set -f
    IFS=$'\037' read -r -a words <<< "$seg"
    set +f
    [ "${#words[@]}" -gt 0 ] && check_words "${words[@]}"
  done <<EOF
$(tokenize "$1")
EOF
}

case "$tool" in
  Write|Edit|MultiEdit|NotebookEdit)
    path="$(printf '%s' "$input" | jq -r '.tool_input.file_path // .tool_input.notebook_path // empty' 2>/dev/null)"
    if [ -z "$path" ] || ! allowed_path "$path"; then
      block "$tool of '${path:-unknown}': the qa agent writes only under .agent/qa/<TICKET>/. Report the problem; the developer fixes it."
    fi ;;
  Bash)
    cmd="$(printf '%s' "$input" | jq -r '.tool_input.command // empty' 2>/dev/null)"
    [ -n "$cmd" ] && check_string "$cmd" ;;
esac

if [ -n "$reasons" ]; then
  printf 'Blocked by qa-read-only.sh (QA is read-only on code, git, the tracker and the screen):\n%s' "$reasons" >&2
  exit 2
fi
exit 0
