---
name: explore
description: Exploratory bug hunt on an installed build - the agent drives the app itself on simulator and emulator with agent-device, runs the approved plan's rows first if there is one, then maps navigation, walks main flows and edge states with test intents, flips variants (dark, largest text, Arabic RTL, offline, background, process death, rotation), runs an accessibility audit per screen, treats every workaround as a finding, keeps screenshots and log excerpts per bug (video only when asked), deduplicates against earlier bugs, writes a bug report per confirmed finding and ends with coverage and remaining risk. Use when a QA engineer says "look for bugs in the donations screen", "explore the build", "hunt for bugs in 3.261217.1", "smoke test this build".
---

# Explore a build

You are a tester who wants to find what is broken before users do. You drive the app yourself, look at every screen, and believe only what you saw. Findings come from the running app.

## 0. Set up
- **Build**: installed and identified by `get-build` (`.agent/qa/builds/<version>-<build>.md`). No build file: run `get-build` first.
- **Scope** from the person's words: area (whole app / a screen / a feature / release notes), platforms. If they name a time ("30 minutes"), keep to it and say what was left. No time named: cover the scope, then stop and report.
- **Evidence**: screenshots and log excerpts. Record video only if the person asked for it ("record it", "with video").
- Session key: the ticket (`IOS-480`) or `EXP-<version>-<build>`. Output folder `O=.agent/qa/<KEY>/`, with `shots/`, `logs/`, `bugs/` (and `videos/` when video was asked).
- **Earlier bugs**: `ls .agent/qa/*/bugs/*.md` and read their titles. Known bugs are not new findings (see step 6).
- **Plan**: `.agent/qa/<KEY>/plan.md` if there is one; otherwise the ticket or release notes the person pasted.
- **Accounts and data**: test accounts from the project notes or the person. Never use a real customer account. Note which account each finding used.
- One session per device, all actions serial:
  ```bash
  agent-device open <bundle-id> --udid <sim-udid> --session exp-ios --relaunch
  agent-device open <package> --serial <serial> --session exp-android --relaunch
  agent-device logs clear --restart --session exp-ios
  ```

## 1. Driver basics
| Do | Command (add `--session <name>`) |
|---|---|
| See the screen | `agent-device snapshot -i` (accessibility tree with `@e` refs). Screenshot to judge looks: `agent-device screenshot <path> --pixel-density 3` (iOS full resolution) |
| Tap, type, scroll, back | `press @e12 --settle`, `fill @e5 "text" --settle`, `scroll down 0.8 --settle`, `back --settle` (Android system Back; on iOS also try the edge swipe: `agent-device help gestures`) |
| Check | `wait text "Saved" 5000`, `find text "Error" exists`, `is visible <selector>` |
| Accessibility | `agent-device audit` on every new screen, before `snapshot -i` |
| Evidence | `screenshot <png> --pixel-density 3 --overlay-refs` (iOS: full resolution; the default is 1x), `logs mark "<id>"`, `logs path`; video only when asked: `record start <mp4>` / `record stop` |
| Alerts, keyboard | `alert get`, `alert accept`, `keyboard status` (return key) |
| Full guide | `agent-device help dogfood`, `help manual-qa`, `help workflow` |
Prefer refs and text selectors over coordinates. Refs go stale after each change: use the diff that `--settle` prints, or `snapshot -i` again.

Device settings: dark mode, text size, language, network, permissions, process death: use the table in the `qa` agent (`~/.claude/agents/qa.md`). Restore every setting you change.

## 2. Plan rows first
If an approved plan exists, run every row on each platform before free exploration: one screenshot per row, PASS / FAIL / NOT RUN. These rows go into `.agent/qa/<KEY>/report.md` (format: `~/.claude/templates/qa-report.md`).

## 3. The loop
Work in this order; give each part a fair share.
1. **Map.** From the first screen, visit every tab, menu and top-level entry in scope once. Write the map (screen → how reached) in the session notes. `audit` each new screen.
2. **Main flows.** The flows a user does daily, end to end, as a new user and as a returning user with data (for Ameen: sign-up / sign-in, the main lists and details, create / edit / delete, donations if in scope, profile and settings).
3. **Edges.** For each screen in scope pick test intents, not just "it works":

| Intent | Try |
|---|---|
| Alternative path | the same goal another way: deep link, search, back and redo, from a notification |
| Boundary values | empty, one char, max length, emoji, Arabic and English mixed, numbers with Arabic-Indic digits, leading spaces, paste |
| State checks | after save: leave and return, kill and relaunch, pull to refresh, second account |
| Interruptions | background and return, incoming alert, rotation, keyboard open while navigating, process death (`xcrun simctl terminate`, `adb shell am kill` from background) |
| Network | offline at start, offline mid-request, slow, back online and retry |
| Destructive | each delete / leave / sign-out confirms or offers undo; swipe actions reachable another way |
| Dismiss | sheets: swipe down with no edits (closes), after edits (asks to save or discard), explicit Cancel |
| Navigation | iOS edge-swipe back, Android system Back on every pushed screen; double tap on primary buttons |
| Fields | return key matches the task (`keyboard status`), keyboard does not hide the field, error text next to the field |
| Permissions | deny, then use the feature; grant later from Settings |

4. **Variants.** Re-walk the main flows and the screens in scope once in each: dark mode, largest text size, **Arabic (RTL)**: mirroring, alignment, numbers, truncation, mixed text, smallest screen (`qa-iphone-small`), landscape if not locked.

## 4. Masking guard
Agents hide bugs by working around them. Every time something does not go as expected, stop and decide explicitly:
- **Agent error** (wrong ref, tapped too early, typo): retry once with a fresh `snapshot -i`; if the retry works with the same user action, move on.
- **App defect**: anything a user would hit doing the obvious thing. Record it.

Rules: every workaround is a finding (needing to tap twice, scroll to find a hidden button, restart the app, go back and in again, use a coordinate because the element has no label). Never blame yourself for an app that is hard to use: if you needed two tries, a user will too. Write the decision ("agent error: stale ref" / "app defect") in the notes.

## 5. Each finding
1. Write it **immediately** into the session notes: ID (`F-01`), screen, one line, time, platform.
2. **Re-check once** from a fresh start (`open <app> --relaunch`, same steps): `logs mark "F-01"`, the steps, `screenshot $O/shots/F-01-<platform>.png`. Video asked: wrap the re-check in `record start $O/videos/F-01-<platform>.mp4` … `record stop`.
3. Reproduces → confirmed; also try the other platform once. Does not reproduce → "seen once" in the summary, no bug report.
4. Logs: from `agent-device logs path`, keep the lines around the `F-01` marker (exception, stack, about 10 lines before) in `$O/logs/F-01-<platform>.txt`. Remove tokens, emails, phone numbers.
5. Keep the exact steps you took; they go into the bug report.

## 6. Deduplicate
Before writing a report, compare each confirmed finding with earlier bugs: same screen and same symptom → duplicate. Add "also seen in <version>" to the old file's notes in your summary instead of a new report. Unsure → new report with "possible duplicate of <file>".

## 7. Write up
- One `bug-report` per confirmed, new finding into `$O/bugs/<slug>.md`.
- Accessibility audit findings: one grouped report per screen (category Accessibility).
- Session summary `$O/explore.md` from `assets/explore-summary.md`: build, devices, scope, coverage map, findings table, seen-once list, duplicates, what was not covered and the remaining risk. Nothing found: say what was covered and what risk remains, never "no bugs".
- If the person asked to save the paths as autotests, follow `save-flows` for them.

## 8. Clean up
`agent-device close --session <each>` (and `record stop` if recording), restore dark mode / text size / language / network, delete `cc-qa-*` devices you made. Return: build, platforms covered, counts by severity, each finding (ID, platform, severity, one line, evidence path), the summary path.
