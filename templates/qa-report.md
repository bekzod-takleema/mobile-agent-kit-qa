# QA <TICKET>, round <n>: PASS | FAIL

**Plan:** `.agent/qa/<TICKET>/plan.md` (approved <YYYY-MM-DD>) · **Ticket:** <link> · **Date:** <YYYY-MM-DD>
**Counts:** iOS <pass>/<total> · Android <pass>/<total> · FAIL <n> · NOT RUN <n>

## Builds and devices
| Platform | Build (version, build number, configuration) | Source | Devices (model, OS, how started) |
|---|---|---|---|
| iOS | <3.261217.1, Release> | <simulator app built from tag v3.261217.1 / sim .app zip from developer> | <iPhone 17 Pro iOS 27 sim `qa-iphone`; small sim `qa-iphone-small`> |
| Android | <4.12 (41200), release> | <APK from developer / Play internal testing> | <Pixel 9 API 36 emu `qa-pixel`, headless> |
Build file: `.agent/qa/builds/<version>-<build>.md`. Server: <env>. Accounts: <role: account name, never passwords>.

## Failures
Every FAIL has numbered steps from a fresh install or a named starting state, expected vs actual, and evidence.
| ID | Platform | Expected | Actual | Steps | Evidence |
|---|---|---|---|---|---|
| <T4> | <Android> | <…> | <…> | 1. … 2. … 3. … (repro 3/3) | `shots/T4-android.png`, `logs/T4-android.txt`, `bugs/<slug>.md` |

## All rows
| ID | Check | iOS | Android | Evidence |
|---|---|---|---|---|
| T1 | <AC 1: …> | PASS | PASS | `shots/T1-ios.png`, `shots/T1-android.png` |
| T2 | <edge case: …> | PASS | FAIL | … |
| T3 | <state: empty> | PASS | PASS | … |
| T4 | <variant: Arabic (RTL)> | PASS | PASS | … |
| T5 | <nearby: …> | PASS | PASS | … |
| T6 | <needs a real device: push> | NOT RUN (manual) | NOT RUN (manual) | - |
Results: PASS · FAIL · NOTE (works, but differs from the design or has a minor issue, listed below) · NOT RUN (reason below) · n/a (the ticket says this platform is not in scope).

## Design comparison
| Frame | Platform | Element | Frame | Running app | Severity |
|---|---|---|---|---|---|
| `<frame>` | <iOS> | <title spacing> | <16 pt> | <24 pt> | <minor> |

## Accessibility audit
| Screen | Platform | Finding | Element | Evidence |
|---|---|---|---|---|

## Questions settled in the plan
- <Q1>: <answer, who gave it>

## Not run
- <ID, platform>: <why: needs a real device for push/camera/purchases, missing account, time limit reached> → <what would run it, or what to check by hand>

## Rounds
- Round 1 (<date>, build <version (build)>): <n> FAIL: <IDs>.
- Round 2 (<date>, build <version (build)>): re-ran FAIL and NOT RUN rows + nearby features; earlier PASS rows carried.

## Cleanup
Simulators/emulators deleted: <names> · device settings restored (text size, appearance, language, network): yes · test data left on <server>: <list or "none">
