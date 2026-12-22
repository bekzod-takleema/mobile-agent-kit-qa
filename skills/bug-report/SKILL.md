---
name: bug-report
description: For QA engineers - turn raw notes, screenshots, screen recordings and logs (or a finding from a bug hunt or a QA run) into a clean, reproducible bug report for an iOS or Android app, tied to the plan row or ticket it breaks - title, environment, numbered steps, expected (from the ticket) vs actual, reproduction rate per platform, severity and category, regression check against the store version, screenshots and filtered logs, and a duplicate check against earlier bugs. Use when someone pastes messy findings, says "write up this bug", or a QA run produced a FAIL that needs a ticket.
---

# Bug report

A good bug report lets the developer reproduce the problem in two minutes without asking anything, and lets QA verify the fix later with the same steps.

## 1. Gather
- **Duplicate check first.** `grep -il "<screen>" .agent/qa/*/bugs/*.md` and read the titles. Same screen and same symptom: do not write a new report; add "still present in <version (build)>" with the new evidence to the summary and name the old file. Unsure: write it and add "possible duplicate of <file>". If the tracker is connected, also search it for the same screen and symptom.
- Read the notes, look at every screenshot (downscale first: `sips -Z 1000 <file> --out /tmp/<name>.png`), skim the logs. For a screen recording the person gave you, note the timestamps where things go wrong.
- Project rules first: the project's bug template or tracker fields, if it has them; use their format.
- Find the expected result: the ticket and its test plan `.agent/qa/<TICKET>/plan.md`. The broken behaviour usually matches a row (`T2`, `B1`); that row is the expected result. No row and no ticket text covers it: say so ("expected result not stated; assumed <...> because <...>").
- Logs for the right time window, if a device is at hand:
  - iOS simulator: `xcrun simctl spawn booted log show --last 10m --predicate 'process == "<App>"' --style compact`; real iPhone: a Console export or sysdiagnose from the person.
  - Android: `adb logcat -d -v time --pid=$(adb shell pidof <package>)`, errors `adb logcat -d '*:E'`, crashes `adb logcat -d -b crash`.
- Keep only the lines that matter (the exception, its stack, about 10 lines before). Remove tokens, emails, phone numbers and other personal data from logs and screenshots.

## 2. Reproduce on both platforms
- Follow the steps on the platform where it was seen, from a fresh start, with a log marker (`agent-device logs mark "<slug>"`) and a screenshot of the wrong state (`.agent/qa/<TICKET>/shots/<slug>-<platform>.png`). Record video only if the person asked (`agent-device record start .agent/qa/<TICKET>/videos/<slug>-<platform>.mp4` … `record stop`). Record the rate: "3/3", "2/5" (intermittent bugs are real bugs; say how often).
- Then the same steps on the other platform: "Android 3/3, iOS 0/3" or "both".
- Try the obvious neighbours once: another language (RTL), largest text, dark mode, a second account. Note which ones also fail.
- Cannot reproduce: say so, with what you tried. Never invent steps.

## 3. Regression check
"Did this work before?" decides priority:
- Install the current store build or the previous QA build and run the same steps. Record the result.
- If it appeared between two builds, name the builds.

## 4. Write it
One bug per report. If the notes contain several, write several and list them.

```
Title: [iOS | Android | Both] <Screen>: <what goes wrong> when <trigger>
  e.g. [Android] Saved list: removed item stays visible after unsaving it on the detail screen

Ticket / plan row: <IOS-480 T2> | not covered by the ticket
Environment: app <version (build)>, <build type: simulator build of the release / APK / internal testing>, <OS + version>, <device or simulator / emulator>, server <env>, account <role, name>, language <…>, text size <default / large>
Preconditions: <signed in as …, 3 items saved, offline, …>
Steps:
1. …
2. …
Expected: <quoted from the ticket, the plan row or the design>
Actual: <what happens, exact text on screen>
Reproduction: iOS <n/n>, Android <n/n>
Also affected: <RTL / large text / second account / neighbouring screen>, or "checked, not affected: …"
Regression: yes (works in store <version>) | no (same in store <version>) | not checked
Severity: Blocker | Critical | Major | Minor | Trivial
Category: functional | visual | UX | content | performance | accessibility | permissions | crash
Evidence: <screenshots>, <log file>, <video with the timestamp, if one was recorded>
Duplicates: none found | possible duplicate of <file or ticket>
Logs:
<fenced excerpt>
```

## 5. Severity
- **Blocker**: crash on launch, cannot sign in, data loss, wrong charge, privacy leak. Release stops.
- **Critical**: a main flow broken with no workaround.
- **Major**: a flow broken with a workaround, or wrong data shown.
- **Minor**: cosmetic issue on a main screen, unclear copy, layout break on some devices or in RTL.
- **Trivial**: polish.
A regression in a flow that works in the store version usually goes one level up: users notice what they lose. An intermittent bug keeps its severity; the rate goes in Reproduction.
Accessibility findings (from `agent-device audit` or VoiceOver / TalkBack): missing labels on controls are Major, low contrast and small touch targets Minor; group them per screen in one report.

## 6. Hand over
- Title says the symptom, not a guessed cause. No blame, no "obviously".
- Save it to `.agent/qa/<TICKET>/bugs/<short-slug>.md` and show it as text ready to paste. Create the tracker ticket only when the person says so, exactly as shown.
- If the ticket had no expected result for this case, add the question to put to the product owner at the end.
- If the person wants it as an autotest, `save-flows` turns the steps into a `bug-open` Maestro flow that fails until the bug is fixed.
