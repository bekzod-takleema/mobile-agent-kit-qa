# INSTALL: instructions for Claude

**Claude, the person asked you to install this QA kit. Follow these steps in order.** They are safe to run again: unchanged files are skipped, and nothing is overwritten without a backup. Do not publish or send anything. Show the person a short summary at the end.

`KIT` below is the folder this file is in. `TS` is one timestamp for the whole run: `TS=$(date +%Y%m%d-%H%M%S)`.

Everything lands flat under `~/.claude/`:

| From the kit | To `~/.claude/` |
|---|---|
| `CLAUDE.md` | `CLAUDE.md` (merged, see step 3) |
| `hooks/*.sh` | `hooks/` |
| `skills/*` (test-tickets, get-build, explore, bug-report, save-flows, setup-machine, lesson) | `skills/` |
| `agents/qa.md` | `agents/` |
| `templates/*` (qa-report.md, LESSONS.md) | `templates/` |
| `settings.claude.json` | hooks merged into `settings.json` (step 4) |

Build the list once as `src<TAB>dest` pairs and use it in steps 2 and 3:
```bash
pairs() {
  ( cd "KIT" && find hooks skills agents templates -type f ! -name .DS_Store ) | while read -r p; do
    printf '%s\t%s\n' "$p" "$p"
  done
}
```

## 1. Check the machine
```bash
uname -s; bash --version | head -1; git --version; jq --version
for t in xcodebuild xcrun adb emulator node agent-device gh gitleaks; do printf '%-13s %s\n' "$t" "$(command -v $t || echo missing)"; done
```
- `jq` missing: stop and tell the person how to install it (`brew install jq` on macOS). Without it the hooks do nothing and the qa agent refuses to run.
- Missing mobile tools are fine here: the `setup-machine` skill installs them later ("prepare my machine"). `gitleaks` is recommended (`brew install gitleaks`): with it the secret guard also catches secret values, not only secret files.

## 2. Back up what you will replace
Only kit files that already exist and differ from the kit are copied (`settings.json` and `CLAUDE.md` get their own `.bak-$TS` in steps 3 and 4, only when changed):
```bash
B="$HOME/.claude/backups/mobile-agent-kit-qa-$TS"; mkdir -p "$B"
pairs | while IFS=$'\t' read -r p d; do
  [ -e "$HOME/.claude/$d" ] && ! cmp -s "KIT/$p" "$HOME/.claude/$d" && mkdir -p "$B/$(dirname "$d")" && cp "$HOME/.claude/$d" "$B/$d"
done
find "$B" -type f | head -40
```
If nothing was copied, remove the empty backup folder (`rmdir "$B"`): nothing will be replaced.

## 3. Copy the kit files
For each pair from `pairs` (source `KIT/<src>`, destination `~/.claude/<dest>`; keep the executable bit on `hooks/*.sh` and `skills/*/scripts/*.sh`):
- destination missing → copy it;
- destination identical (`cmp -s`) → skip;
- destination different → keep the old one as `<file>.bak-$TS` next to it, then copy. Mention it in the summary: the person may have customised it.
- A personal skill or agent with the same name but a clearly different purpose (for example their own `qa` agent): do not replace it. Skip, and list the clash in the summary.

`~/.claude/CLAUDE.md`:
- missing → copy `KIT/CLAUDE.md`;
- present → do **not** replace it. Compare the two. Append only the kit sections whose topics the person's file does not already cover, under a heading `## From the QA kit` (copy the file to `CLAUDE.md.bak-$TS` first; nothing to append, nothing to copy). Never delete or reword their lines. If their file contradicts the kit, keep theirs and list the conflict in the summary.

## 4. Merge the hooks into `~/.claude/settings.json`
Existing keys (model, permissions, env, other hooks) must survive. Kit hooks are added only if a hook with the same command is not already there. (`qa-read-only.sh` is not registered here: the `qa` agent loads it from its own frontmatter.)
```bash
S="$HOME/.claude/settings.json"; [ -f "$S" ] || echo '{}' > "$S"
jq -e . "$S" >/dev/null || { echo "settings.json is not valid JSON: stop and show it to the person"; exit 1; }
jq -s '.[0] as $cur | .[1].hooks as $kit
  | $cur | .hooks = (reduce ($kit | to_entries[]) as $e (($cur.hooks // {});
      .[$e.key] = ((.[$e.key] // []) as $have
        | $have + [ $e.value[] | select(([.hooks[].command] - [$have[].hooks[]?.command]) | length > 0) ])))' \
  "$S" "KIT/settings.claude.json" > "$S.new-$TS" \
&& jq -e . "$S.new-$TS" >/dev/null \
&& { cmp -s "$S" "$S.new-$TS" && rm "$S.new-$TS" || { cp "$S" "$S.bak-$TS"; mv "$S.new-$TS" "$S"; }; }
jq '.hooks | map_values(length)' "$S"
```
If the person already has their own `PreToolUse` Bash guard, both run. That is fine; mention it.

## 5. Make the hooks executable and verify
```bash
chmod +x ~/.claude/hooks/*.sh ~/.claude/skills/*/scripts/*.sh 2>/dev/null
bash "KIT/tests/test-hooks.sh" "$HOME/.claude/hooks"
```
Every line must say PASS. If something fails, show the failing lines, fix the cause (usually a missing `jq` or a non-executable file) and rerun. Do not finish with a failing hook.

## 6. Summary
Print about 10 lines:
- installed / updated / skipped files, every `.bak-$TS`, and name clashes left alone;
- hooks merged into settings and the PASS count from step 5;
- conflicts with their existing setup;
- next steps: "Restart Claude Code. Connect Linear if it is not on yet (README, day one step 3). Make a folder for the app (`mkdir -p ~/QA/ameen`), open Claude Code there and say 'prepare my machine', then 'what do I have to test?'";
- one line: "When the agent gets something wrong, tell it what and why. It records a lesson and loads it in every session after."
