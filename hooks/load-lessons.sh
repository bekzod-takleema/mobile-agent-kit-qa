#!/bin/bash
# SessionStart: put this person's lessons in front of the model at the start of every
# session (and after the context is compacted), so a lesson cannot be skipped.
#   ~/.claude/LESSONS.md       how this person works, in every project
#   <app folder>/.agent/LESSONS.md   lessons for this app only (the folder Claude Code
#                                    was opened in, or the top of its git repo)
# Fails open: any problem, exit 0.
set -u
command -v jq >/dev/null 2>&1 || exit 0

input="$(cat)"
cwd="$(printf '%s' "$input" | jq -r '.cwd // empty' 2>/dev/null)"
[ -n "$cwd" ] || cwd="${CLAUDE_PROJECT_DIR:-$PWD}"
root="$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null)"
[ -n "$root" ] || root="$cwd"

lessons() { # file, title
  [ -s "$1" ] || return 0
  local body; body="$(grep -E '^[[:space:]]*[-*] ' "$1" | head -n 80)"
  [ -n "$body" ] || return 0
  printf '%s (%s):\n%s\n\n' "$2" "$1" "$body"
}

ctx="$(lessons "${LESSONS_HOME:-$HOME/.claude}/LESSONS.md" "Your lessons for this person, every project")"
[ -n "$root" ] && ctx="${ctx}$(lessons "$root/.agent/LESSONS.md" "Your lessons for this app")"
[ -n "$ctx" ] || exit 0

ctx="These are mistakes you made before and were corrected on. Follow every line; each one outranks your own habits (the person's message in this session still wins).

${ctx}"
jq -cn --arg c "$ctx" '{hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $c}}'
exit 0
