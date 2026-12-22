#!/bin/bash
# PreToolUse (Bash): stop mistakes that cannot be undone.
#   - git add / git commit -a of secret files (.env, signing keys, keystores,
#     provisioning profiles, service-account JSON, key.properties, ...)
#   - git commit / git push of secret values, when gitleaks is installed: the
#     changes a commit would include and the commits a push would send are scanned
#   - rm -rf of /, ~ or $HOME
# Who may push to which branch is left to branch protection on GitHub.
# Blocks with exit 2 and a reason on stderr (Claude reads it and adapts).
# Without jq it cannot read the command, so it blocks every shell command except
# installing jq. Odd input or a gitleaks error: allows the command.
#
# Setting (environment variable, optional):
#   CLAUDE_KIT_SECRET_RE   extra regex of file paths that must never be committed
set -u

if ! command -v jq >/dev/null 2>&1; then
  raw="$(cat)"
  if printf '%s' "$raw" | grep -qE 'install[^"]*(^|[^A-Za-z0-9_-])jq([^A-Za-z0-9_-]|$)' \
     && ! printf '%s' "$raw" | grep -qE '[;&|`]|\$\('; then
    exit 0
  fi
  echo "Blocked by block-secrets-and-wipes.sh: jq is not installed, so this guard cannot read commands and blocks them all. Install jq first (macOS: brew install jq · Ubuntu: sudo apt-get install -y jq · Windows: winget install jqlang.jq), then retry." >&2
  exit 2
fi

input="$(cat)"
cmd="$(printf '%s' "$input" | jq -r '.tool_input.command // empty' 2>/dev/null)"
[ -n "$cmd" ] || exit 0
cwd="$(printf '%s' "$input" | jq -r '.cwd // empty' 2>/dev/null)"
[ -n "$cwd" ] || cwd="${CLAUDE_PROJECT_DIR:-$PWD}"

SECRET_RE='(^|/)\.env(\.[^/]*)?$|\.p8$|\.p12$|\.pfx$|\.jks$|\.keystore$|\.mobileprovision$|\.pem$|(^|/)(key|keystore|signing)\.properties$|(^|/)service-account[^/]*\.json$|(^|/)AuthKey_[^/]*$|(^|/)id_(rsa|ed25519)$'
SAFE_RE='\.env\.(example|sample|template)$'
[ -n "${CLAUDE_KIT_SECRET_RE:-}" ] && SECRET_RE="$SECRET_RE|$CLAUDE_KIT_SECRET_RE"

reasons=""
block() { reasons="${reasons}- $1
"; }

is_secret() { printf '%s' "$1" | grep -qE "$SECRET_RE" && ! printf '%s' "$1" | grep -qE "$SAFE_RE"; }

# gitleaks: "stdin" and "git" subcommands since 8.19, "protect" and "detect" before.
has_gitleaks() { command -v gitleaks >/dev/null 2>&1; }
leak_report() { # rc, output -> prints a short redacted summary, succeeds only on findings
  [ "$1" -ne 0 ] || return 1
  local plain; plain="$(printf '%s' "$2" | sed $'s/\x1b\\[[0-9;]*m//g')"
  printf '%s' "$plain" | grep -qE 'leaks found: [1-9]|^Finding:' || return 1
  printf '%s\n' "$plain" | grep -E '^(RuleID|File|Line|Commit):' | tr -s ' ' | paste -sd' ' - | cut -c1-300
}
scan_commit() { # dir, whole-tree(1 or empty)
  has_gitleaks || return 0
  local diff out rc
  if [ -n "$2" ]; then diff="$(git -C "$1" diff HEAD 2>/dev/null)"; else diff="$(git -C "$1" diff --cached 2>/dev/null)"; fi
  [ -n "$diff" ] || return 0
  if gitleaks stdin --help >/dev/null 2>&1; then
    out="$(printf '%s\n' "$diff" | gitleaks stdin -v --no-banner --no-color --redact 2>&1)"; rc=$?
  else
    out="$(gitleaks protect --staged -v --source "$1" --no-banner --redact 2>&1)"; rc=$?
  fi
  out="$(leak_report "$rc" "$out")" && block "gitleaks found secrets in what this commit would include: $out. Remove the value, load it from config the project keeps out of git, and rotate it if it was ever pushed."
}
check_push() { # dir
  has_gitleaks || return 0
  local range out rc
  if git -C "$1" rev-parse --abbrev-ref '@{u}' >/dev/null 2>&1; then range='@{u}..HEAD'; else range='HEAD --not --remotes'; fi
  if gitleaks stdin --help >/dev/null 2>&1; then
    out="$(gitleaks git -v --no-banner --no-color --redact --log-opts="$range" "$1" 2>&1)"; rc=$?
  else
    out="$(gitleaks detect -v --source "$1" --no-banner --redact --log-opts="$range" 2>&1)"; rc=$?
  fi
  out="$(leak_report "$rc" "$out")" && block "gitleaks found secrets in commits this push would send: $out. Rewrite those commits without the value before pushing, and rotate the secret."
}

# Split into segments on ; && || | and newlines outside quotes. Each segment is
# one line, its words separated by \037 with the quotes removed.
segments="$(printf '%s' "$cmd" | awk '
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
  }')"

check_add() { # dir, args...
  local dir="$1"; shift
  local a all="" paths="" f hits=""
  for a in "$@"; do
    case "$a" in
      -A|--all|.|:/|-u|--update) all=1 ;;
      -*) ;;
      *) paths="$paths
$a" ;;
    esac
  done
  if [ -n "$all" ]; then
    while IFS= read -r f; do
      [ -n "$f" ] && is_secret "$f" && hits="$hits $f"
    done <<EOF
$(git -C "$dir" ls-files --others --modified --exclude-standard 2>/dev/null)
EOF
  fi
  while IFS= read -r f; do
    [ -n "$f" ] && is_secret "$f" && hits="$hits $f"
  done <<EOF
$paths
EOF
  [ -n "$hits" ] && block "git add would stage secret files:$hits. Add them to .gitignore and keep them out of the repo; commit an .env.example instead."
}

check_commit() { # dir, args...
  local dir="$1"; shift
  local a all="" skip="" paths="" f hits=""
  for a in "$@"; do
    if [ -n "$skip" ]; then skip=""; continue; fi
    case "$a" in
      --all) all=1 ;;
      -m|-F|-C|-c|-t|--message|--file|--author|--date|--template|--reuse-message|--reedit-message|--fixup|--squash|--cleanup|--trailer) skip=1 ;;
      --*) ;;
      -*) case "$a" in *a*) all=1 ;; esac
          case "$a" in *[mFCct]) skip=1 ;; esac ;;
      *) paths="$paths
$a" ;;
    esac
  done
  if [ -n "$all" ]; then
    while IFS= read -r f; do
      [ -n "$f" ] && is_secret "$f" && hits="$hits $f"
    done <<EOF
$(git -C "$dir" ls-files --modified 2>/dev/null)
EOF
  fi
  while IFS= read -r f; do
    [ -n "$f" ] && is_secret "$f" && hits="$hits $f"
  done <<EOF
$paths
EOF
  [ -n "$hits" ] && block "git commit would include secret files:$hits. Take them out of git (git rm --cached) and keep them in .gitignore."
  scan_commit "$dir" "$all${paths:+1}"
}

check_rm() { # args...
  local a rec="" frc="" t targets=""
  for a in "$@"; do
    case "$a" in
      --recursive) rec=1 ;;
      --force) frc=1 ;;
      --*) ;;
      -*) case "$a" in *[rR]*) rec=1 ;; esac; case "$a" in *f*) frc=1 ;; esac ;;
      *) targets="$targets $a" ;;
    esac
  done
  [ -n "$rec" ] && [ -n "$frc" ] || return
  for t in $targets; do
    case "$t" in
      /|/\*|'~'|'~/'|'~/*'|'$HOME'|'$HOME/'|'$HOME/*'|'${HOME}'|'${HOME}/'|"$HOME"|"$HOME/"|"$HOME/*")
        block "rm -rf of '$t' would wipe the disk or the home folder." ;;
    esac
  done
}

dir="$cwd"
while IFS= read -r seg; do
  [ -n "$seg" ] || continue
  set -f
  IFS=$'\037' read -r -a w <<< "$seg"
  set +f
  [ "${#w[@]}" -gt 0 ] || continue
  i=0
  while [ "$i" -lt "${#w[@]}" ] && printf '%s' "${w[$i]}" | grep -qE '^[A-Za-z_][A-Za-z0-9_]*=|^(sudo|command|exec|time|nohup)$'; do i=$((i + 1)); done
  [ "$i" -lt "${#w[@]}" ] || continue
  prog="${w[$i]}"; i=$((i + 1))
  case "$prog" in
    cd)
      t="${w[$i]:-$HOME}"
      case "$t" in /*) dir="$t" ;; '~'*) dir="$HOME${t#\~}" ;; *) dir="$dir/$t" ;; esac ;;
    git)
      gdir="$dir"
      while [ "$i" -lt "${#w[@]}" ]; do
        case "${w[$i]}" in
          -C) t="${w[$((i + 1))]:-}"; case "$t" in /*) gdir="$t" ;; *) gdir="$gdir/$t" ;; esac; i=$((i + 2)) ;;
          -c|--git-dir|--work-tree) i=$((i + 2)) ;;
          -*) i=$((i + 1)) ;;
          *) break ;;
        esac
      done
      sub="${w[$i]:-}"; i=$((i + 1))
      case "$sub" in
        commit) check_commit "$gdir" "${w[@]:$i}" ;;
        add) check_add "$gdir" "${w[@]:$i}" ;;
        push) check_push "$gdir" ;;
      esac ;;
    rm|/bin/rm) check_rm "${w[@]:$i}" ;;
  esac
done <<EOF
$segments
EOF

if [ -n "$reasons" ]; then
  printf 'Blocked by block-secrets-and-wipes.sh:\n%sIf a person really wants this, they run it themselves.\n' "$reasons" >&2
  exit 2
fi
exit 0
