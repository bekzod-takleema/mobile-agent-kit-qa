# Explore <KEY>: <n> findings (<Blocker n> · <Critical n> · <Major n> · <Minor n> · <Trivial n>)

**Build:** <version (build)>, <configuration>, <server> (`.agent/qa/builds/<version>-<build>.md`) · **Date:** <YYYY-MM-DD>
**Devices:** <iPhone 17 Pro iOS 27.0 sim `qa-iphone`> · <Pixel 9 API 36 emu `qa-pixel`>
**Scope:** <whole app / screen / feature / release notes> · **Plan:** <`.agent/qa/<KEY>/plan.md` or "none: from release notes">

## Findings
| ID | Platform | Severity | Category | Title | Repro | Evidence | Report |
|---|---|---|---|---|---|---|---|
| F-01 | <Android> | <Major> | <functional> | <Screen: what goes wrong when trigger> | <2/2> | `shots/F-01-android.png`, `logs/F-01-android.txt` | `bugs/<slug>.md` |
Categories: functional · visual · UX · content · performance · accessibility · permissions · crash.

## Plan rows (if a plan exists)
| ID | iOS | Android | Evidence |
|---|---|---|---|

## Coverage
| Area / screen | iOS | Android | Variants walked | Notes |
|---|---|---|---|---|
| <Onboarding> | walked | walked | dark, largest text, RTL | |
| <Settings> | map only | not reached | - | <why> |

## Seen once, not reproduced
- <what, where, when>

## Duplicates of earlier bugs
- <finding> = `<.agent/qa/.../bugs/file.md>`, still present in <version (build)>

## Workarounds the agent needed (masking guard)
- <what the agent had to do differently from a normal user, and whether it is a finding>

## Not covered and remaining risk
- <area / variant / real-device row>: <why not> → <risk in one line>
