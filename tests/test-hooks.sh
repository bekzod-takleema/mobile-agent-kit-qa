#!/bin/bash
# What: feeds sample events to each hook and checks that it blocks or allows correctly (throwaway git repo in a temp folder; touches nothing else).
# When: after install (bash tests/test-hooks.sh ~/.claude/hooks) and after editing any hook; default hooks dir is hooks/ in the kit.
set -u
HOOKS="${1:-$(cd "$(dirname "$0")/../hooks" && pwd)}"
command -v jq >/dev/null 2>&1 || { echo "jq is required"; exit 1; }

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export TMPDIR="$tmp/tmpdir"
mkdir -p "$TMPDIR"
repo="$tmp/app"
mkdir -p "$repo"
git -C "$repo" init -q -b qa-notes
git -C "$repo" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m init

pass=0; fail=0
check() { # name, expected-exit, actual-exit, output
  if [ "$2" = "$3" ]; then pass=$((pass + 1)); printf 'PASS  %s (exit %s)\n' "$1" "$3"
  else fail=$((fail + 1)); printf 'FAIL  %s (expected exit %s, got %s)\n' "$1" "$2" "$3"; fi
  [ -n "$4" ] && printf '      %s\n' "$(printf '%s' "$4" | head -n 3 | tr '\n' ' ')"
}

bash_json() { jq -cn --arg c "$1" --arg d "$repo" '{hook_event_name:"PreToolUse", session_id:"t1", cwd:$d, tool_name:"Bash", tool_input:{command:$c}}'; }
guard() { # name, expected, command
  local out rc
  out="$(bash_json "$3" | "$HOOKS/block-secrets-and-wipes.sh" 2>&1)"; rc=$?
  check "secrets: $1" "$2" "$rc" "$out"
}

guard "push to main allowed"               0 "git push origin main"
guard "push HEAD:main allowed"             0 "git push origin HEAD:refs/heads/main"
guard "push to a branch allowed   "     0 "git push -u origin qa-notes"
guard "force push allowed (left to GitHub)" 0 "git push --force origin qa-notes"
guard "chained push to develop allowed"    0 "npm test && git push origin develop"
touch "$repo/.env" "$repo/README.md" "$repo/AuthKey_ABC123.p8"
guard "git add .env blocked"               2 "git add .env"
guard "git add . with .env blocked"        2 "git add ."
guard "git add -A with .p8 blocked"        2 "git add -A"
guard "git add key.properties blocked"     2 "git add android/key.properties"
guard "git add keystore blocked"           2 "git add app/release.keystore"
guard "git add README allowed"             0 "git add README.md"
guard "env example allowed"                0 "git add .env.example"
guard "google-services.json allowed"       0 "git add app/google-services.json"
guard "chained add of secret blocked"      2 "npm test && git add .env && git push"
guard "commit message naming .env allowed" 0 "git commit -m 'never add .env'"
rm -f "$repo/.env" "$repo/AuthKey_ABC123.p8"
printf 'A=1\n' > "$repo/.env.production"
git -C "$repo" add -f .env.production && git -C "$repo" -c user.name=t -c user.email=t@example.com commit -q -m tracked-env
printf 'A=2\n' > "$repo/.env.production"
guard "commit -am with changed .env blocked" 2 "git commit -am wip"
guard "commit --all with .env blocked"     2 "git commit --all -m wip"
guard "commit of named .env blocked"       2 "git commit .env.production -m wip"
guard "plain commit allowed"               0 "git commit -m wip"
git -C "$repo" rm -q --cached .env.production && git -C "$repo" -c user.name=t -c user.email=t@example.com commit -q -m untrack && rm -f "$repo/.env.production"
guard "rm -rf ~ blocked"                   2 "rm -rf ~"
guard "rm -rf / blocked"                   2 "rm -fr /"
guard "rm -rf \$HOME blocked"              2 'rm -rf $HOME'
guard "rm -rf build folder allowed"        0 "rm -rf build/ DerivedData"

out="$(printf 'not json' | "$HOOKS/block-secrets-and-wipes.sh" 2>&1)"; check "secrets: bad JSON fails open" 0 $? "$out"

mkdir -p "$repo/.agent"

# qa-read-only.sh: the qa agent's own hook (agents/qa.md frontmatter)
qa() { # name, expected, tool, value
  local out rc js
  if [ "$3" = "Bash" ]; then js="$(jq -cn --arg c "$4" --arg d "$repo" '{hook_event_name:"PreToolUse", session_id:"q1", cwd:$d, tool_name:"Bash", tool_input:{command:$c}}')"
  else js="$(jq -cn --arg t "$3" --arg p "$4" --arg d "$repo" '{hook_event_name:"PreToolUse", session_id:"q1", cwd:$d, tool_name:$t, tool_input:{file_path:$p}}')"; fi
  out="$(printf '%s' "$js" | "$HOOKS/qa-read-only.sh" 2>&1)"; rc=$?
  check "qa-read-only: $1" "$2" "$rc" "$out"
}
qa "write report allowed"                0 Write "$repo/.agent/qa/APP-1/report.md"
qa "edit source blocked"                 2 Edit  "$repo/App/Saved/SavedListView.swift"
qa "write with ../ escape blocked"       2 Write "$repo/.agent/qa/../../App/A.swift"
qa "iOS screenshot allowed"              0 Bash  "xcrun simctl io booted screenshot .agent/qa/APP-1/shots/S-01-ios.png"
qa "Android screenshot allowed"          0 Bash  "adb exec-out screencap -p > .agent/qa/APP-1/shots/S-01-android.png"
qa "build + tee log allowed"             0 Bash  "./gradlew :app:assembleRelease 2>&1 | tee .agent/qa/APP-1/logs/build.txt"
qa "read-only git allowed"               0 Bash  "git log --oneline -5 && git diff develop...HEAD --stat"
qa "headless emulator allowed"           0 Bash  "emulator -avd cc-qa -no-window -no-audio &"
qa "gh pr view allowed"                  0 Bash  "gh pr view 12 && gh pr diff 12"
qa "fix-check screenshot allowed"        0 Bash  "xcrun simctl io booted screenshot .agent/qa/APP-1/verify/new-ios-1.png"
qa "git push blocked"                     2 Bash  "git push origin APP-1-x"
qa "git commit blocked"                  2 Bash  "git commit -am wip"
qa "git checkout blocked"                2 Bash  "git -C app checkout -- src"
qa "git stash blocked"                   2 Bash  "git stash"
qa "sed -i blocked"                      2 Bash  "sed -i '' s/a/b/ App/Login.swift"
qa "perl -pi blocked"                    2 Bash  "perl -pi -e s/a/b/ app/Main.kt"
qa "redirect into source blocked"        2 Bash  "echo x > App/Login.swift"
qa "nested bash -c push blocked"         2 Bash  "bash -c 'git push origin APP-1-x'"
qa "find -exec sed -i blocked"           2 Bash  "find . -name '*.kt' -exec sed -i s/a/b/ {} \;"
qa "rm in source blocked"                2 Bash  "rm -rf app/src"
qa "ktlintFormat blocked"                2 Bash  "./gradlew ktlintFormat"
qa "swiftformat blocked"                 2 Bash  "swiftformat App/"
qa "gh pr comment blocked"               2 Bash  "gh pr comment 12 --body 'looks good'"
qa "gh api POST blocked"                 2 Bash  "gh api repos/o/r/issues -f title=bug"
qa "open Simulator blocked"              2 Bash  "open -a Simulator"
qa "windowed emulator blocked"           2 Bash  "emulator -avd Pixel_8_API_35"
qa "git fetch tags allowed (get-build)"   0 Bash  "git fetch --tags origin"
qa "driver open allowed"                0 Bash  "npx -y agent-device open com.example.app --udid ABC"
qa "maestro test allowed"               0 Bash  "maestro test flows/a.yaml"
qa "gh run download into qa allowed"    0 Bash  "gh run download 1 -D .agent/qa/b"
qa "driver with window blocked"         2 Bash  "agent-device open X --launch-args=--window"
qa "npx driver with window blocked"     2 Bash  "npx -y agent-device@latest open X --launch-args=--window"
qa "maestro studio blocked"             2 Bash  "maestro studio"
qa "npx git commit blocked"             2 Bash  "npx git commit -m x"
qa "driver output into source blocked"  2 Bash  "npx -y agent-device screenshot a > README.md"
qaf="/Users/qa-kit-test/QA/ameen"
qaw() { # name, expected, path (Write from a QA folder that is not a git repo; the path is never created)
  local out; out="$(jq -cn --arg p "$3" --arg d "$qaf" '{hook_event_name:"PreToolUse", session_id:"q2", cwd:$d, tool_name:"Write", tool_input:{file_path:$p}}' | "$HOOKS/qa-read-only.sh" 2>&1)"
  check "qa-read-only: $1" "$2" $? "$out"
}
qaw "QA folder: report allowed"          0 "$qaf/.agent/qa/IOS-480/report.md"
qaw "QA folder: file outside qa blocked" 2 "$qaf/notes.md"

# Without jq: a PATH that has the usual tools but no jq
nojq="$tmp/nojq-bin"; mkdir -p "$nojq"
for t in bash sh cat grep egrep sed awk git head tail tr cut wc shasum date stat mkdir printf env paste dirname basename ls rm sort uniq xargs perl; do
  p="$(command -v "$t" 2>/dev/null)" && [ -x "$p" ] && ln -sf "$p" "$nojq/$t"
done
nojq_run() { env PATH="$nojq" "$@"; }
out="$(bash_json "git status" | nojq_run "$HOOKS/block-secrets-and-wipes.sh" 2>&1)"; check "secrets: no jq -> blocks (fails closed)" 2 $? "$out"
out="$(bash_json "brew install jq" | nojq_run "$HOOKS/block-secrets-and-wipes.sh" 2>&1)"; check "secrets: no jq, installing jq allowed" 0 $? "$out"
out="$(bash_json "brew install jq && git add .env" | nojq_run "$HOOKS/block-secrets-and-wipes.sh" 2>&1)"; check "secrets: no jq, install chained with more blocked" 2 $? "$out"

# gitleaks: a stand-in that flags AWS-style keys, so the test does not depend on the installed version
leakbin="$tmp/leak-bin"; mkdir -p "$leakbin"
cat > "$leakbin/gitleaks" <<'STUB'
#!/bin/bash
case " $* " in *" --help "*) exit 0 ;; esac
found() { echo "Finding:     REDACTED"; echo "RuleID:      aws-access-token"; echo "File:        $1"; echo "WRN leaks found: 1" >&2; exit 1; }
case "$1" in
  stdin) grep -qE 'AKIA[0-9A-Z]{16}' && found "stdin"; echo "INF no leaks found" >&2; exit 0 ;;
  git) opts=""; src=""; for a in "$@"; do case "$a" in --log-opts=*) opts="${a#--log-opts=}" ;; -*|git) ;; *) src="$a" ;; esac; done
       git -C "$src" log -p $opts 2>/dev/null | grep -qE 'AKIA[0-9A-Z]{16}' && found "config.txt"; exit 0 ;;
esac
exit 0
STUB
chmod +x "$leakbin/gitleaks"
leak="$tmp/leaky"; mkdir -p "$leak"
git -C "$leak" init -q -b APP-160-keys
git -C "$leak" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m init
lguard() { # name, expected, command
  local out rc
  out="$(jq -cn --arg c "$3" --arg d "$leak" '{hook_event_name:"PreToolUse", session_id:"g1", cwd:$d, tool_name:"Bash", tool_input:{command:$c}}' | env PATH="$leakbin:$PATH" "$HOOKS/block-secrets-and-wipes.sh" 2>&1)"; rc=$?
  check "gitleaks: $1" "$2" "$rc" "$out"
}
printf 'region = "eu-west-1"\n' > "$leak/config.txt"; git -C "$leak" add config.txt
lguard "clean staged commit allowed"      0 "git commit -m config"
git -C "$leak" -c user.name=t -c user.email=t@example.com commit -q -m config
lguard "push of clean commits allowed"    0 "git push -u origin APP-160-keys"
printf 'key = "%s%s"\n' AKIA Z7Q3XKT4WPLM2RNB >> "$leak/config.txt"; git -C "$leak" add config.txt
lguard "staged key -> commit blocked"     2 "git commit -m 'add key'"
git -C "$leak" reset -q config.txt
lguard "unstaged key, commit -a blocked"  2 "git commit -am 'add key'"
lguard "unstaged key, plain commit allowed" 0 "git commit -m 'other'"
git -C "$leak" -c user.name=t -c user.email=t@example.com commit -q -am "add key"
lguard "push with a key in a commit blocked" 2 "git push origin APP-160-keys"
nogl="$tmp/nogl-bin"; cp -R "$nojq" "$nogl"; ln -sf "$(command -v jq)" "$nogl/jq"
out="$(jq -cn --arg d "$leak" '{hook_event_name:"PreToolUse", session_id:"g2", cwd:$d, tool_name:"Bash", tool_input:{command:"git push origin APP-160-keys"}}' | env PATH="$nogl" "$HOOKS/block-secrets-and-wipes.sh" 2>&1)"; check "gitleaks: not installed -> push allowed" 0 $? "$out"

# load-lessons.sh: personal and project lessons reach the model at session start
lhome="$tmp/lhome"; mkdir -p "$lhome"
ll() { jq -cn --arg d "$1" '{hook_event_name:"SessionStart", session_id:"l1", cwd:$d, source:"startup"}' | env LESSONS_HOME="$lhome" "$HOOKS/load-lessons.sh"; }
out="$(ll "$repo")"; [ -z "$out" ] && { pass=$((pass + 1)); echo "PASS  lessons: none yet -> silent"; } || { fail=$((fail + 1)); echo "FAIL  lessons: expected nothing: $out"; }
printf '# Lessons\n`- <Rule>` header\n- Answer in Russian. Check: reply language. — answered in English, 2026-12-22\n' > "$lhome/LESSONS.md"
printf '# Lessons\n- Test Arabic (RTL) first on every changed screen. Check: the first screenshots are the Arabic ones. — tested English only, 2026-12-22\n' > "$repo/.agent/LESSONS.md"
ctx="$(ll "$repo" | jq -r '.hookSpecificOutput.additionalContext')"
printf '%s' "$ctx" | grep -q 'Answer in Russian' && printf '%s' "$ctx" | grep -q 'Arabic (RTL)' && ! printf '%s' "$ctx" | grep -q '<Rule>' \
  && { pass=$((pass + 1)); echo "PASS  lessons: personal + project lines loaded, template header skipped"; } || { fail=$((fail + 1)); echo "FAIL  lessons: $ctx"; }
mkdir -p "$tmp/QA/ameen/.agent"
printf '# Lessons\n- Our QA status is Ready for QA. Check: the ticket list uses that status. — listed In Review, 2026-12-22\n' > "$tmp/QA/ameen/.agent/LESSONS.md"
ctx="$(ll "$tmp/QA/ameen" | jq -r '.hookSpecificOutput.additionalContext')"
printf '%s' "$ctx" | grep -q 'Ready for QA' && printf '%s' "$ctx" | grep -q 'Answer in Russian' \
  && { pass=$((pass + 1)); echo "PASS  lessons: QA folder without git -> its lessons load"; } || { fail=$((fail + 1)); echo "FAIL  lessons QA folder: $ctx"; }
ctx="$(ll "$tmp" | jq -r '.hookSpecificOutput.additionalContext')"
printf '%s' "$ctx" | grep -q 'Answer in Russian' && ! printf '%s' "$ctx" | grep -q 'Arabic (RTL)' \
  && { pass=$((pass + 1)); echo "PASS  lessons: outside a repo -> personal lessons only"; } || { fail=$((fail + 1)); echo "FAIL  lessons outside repo: $ctx"; }

# catch-corrections.sh: corrections in English, Russian and Arabic get the lesson reminder; plain requests do not
cc() { jq -cn --arg p "$2" '{hook_event_name:"UserPromptSubmit", session_id:"c1", prompt:$p}' | "$HOOKS/catch-corrections.sh" | jq -r '.hookSpecificOutput.additionalContext // empty' 2>/dev/null | grep -q 'lesson'; local got=$?
  if [ "$got" = "$1" ]; then pass=$((pass + 1)); echo "PASS  corrections: $3"; else fail=$((fail + 1)); echo "FAIL  corrections: $3"; fi; }
cc 0 "No, that's wrong, you tested the wrong build again" "English correction"
cc 0 "Не так, я же говорил использовать наш компонент" "Russian correction"
cc 0 "غلط، قلت لك لا تستخدم هذا" "Arabic correction"
cc 0 "From now on always test Arabic first" "standing instruction"
cc 0 "This is intended, not a bug" "QA: not a bug"
cc 0 "Это не баг, так задумано" "QA: not a bug (Russian)"
cc 1 "Test IOS-480 please" "plain request -> nothing"
cc 1 "Install build 3.261217.1 on both platforms" "QA request -> nothing"

printf '\n%s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
