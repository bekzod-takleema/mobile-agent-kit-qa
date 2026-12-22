---
name: save-flows
description: Saved Maestro tests (.maestro/*.yaml) that replay on iOS and Android without AI and for free. Saved automatically after each test run - every reproduced bug (bug-open) and the app's main paths (smoke - launch, onboarding, home, each tab, the main feature flows) not saved yet; checks that belong to one ticket only (its edge cases, translations, one screen's details) are not saved unless the QA engineer asks. Runs the saved suite first on every new build; a failing flow is checked with agent-device - the app changed on purpose (update the flow) or a bug (bug report). Use after a test run or bug hunt, on a new build, or when QA says "save this as an autotest" / "run the saved tests".
---

# Save flows

A path walked once is worth little; the same path replayed on every build catches regressions for free. Maestro flows are plain YAML and run on simulator and emulator.

**Who does what:** agent-device + the agent test everything new (tickets, bug hunts) and decide step by step. Maestro only replays what is saved: it never sees a new button or screen. So the suite stays small and important: bugs and main paths. One-ticket checks stay in that ticket's report.

Maestro missing (`maestro --version`): install it as `setup-machine` says (the Maestro row), then continue.

## Where flows live
The QA engineer's own folder for this app: `.maestro/` next to `.agent/` (e.g. `~/QA/ameen/.maestro/`), unless the team keeps a shared suite somewhere else (the project's docs say where). Shared steps (sign-in) go into `.maestro/subflows/`.

## 1. Pick what to save
- **Automatically after a run:** each reproduced bug (below), and each main path of the app the run walked that has no flow yet (launch, onboarding, home, each tab, sign-in, the main flow of each big feature): tag `smoke`. Tell the person in one line what was saved.
- **Not automatically:** rows that belong to one ticket only (its edge cases, translations, one screen's details). Saved only when the person names them (tag `regression`).
- A reproduced bug: the steps plus an assertion on the **expected** result, so the flow fails today and passes once fixed. Tag `bug-open` and name it after the bug file. When the fix is verified, change the tag to `regression`.
- Skip paths that need a real device, a one-time code that cannot be read, or a real payment.

## 2. Write the flow
Start from `assets/flow-template.yaml`. One flow per path; shared steps are called with `runFlow`.

| Do | Why |
|---|---|
| `appId: ${APP_ID}` and pass `-e APP_ID=<bundle-id or package>` | one file for both platforms when ids differ |
| Select by `id:` (iOS accessibility identifier, Android resource id / test tag), then by text | text changes with language; Arabic runs need ids |
| An `assertVisible` / `assertNotVisible` after every step that changes state | a flow without assertions only proves taps work |
| `launchApp: { clearState: true }` at the start | the same clean start every run |
| Test data in `env:` (`${USER_EMAIL}`); passwords from env vars at run time, never in the file | passwords stay out of files |
| `takeScreenshot: <ID>-end` at the end | evidence in every run |
| Platform differences with `runFlow: { when: { platform: iOS }, file: ... }` | one flow, two platforms |
No ids on the element you need: use text for now and list "needs accessibility id: <screen> <element>" for the developers (it also helps VoiceOver / TalkBack).

The `agent-device` steps used while testing (`press 'text="General"'`, `fill`, `wait text`) map one to one to Maestro (`tapOn`, `inputText`, `assertVisible`).

## 3. Run it on both platforms
```bash
maestro --device <sim-udid> test -e APP_ID=<bundle-id> <flow>.yaml
maestro --device <emulator-serial> test -e APP_ID=<package> <flow>.yaml
```
A `smoke` / `regression` flow is saved only after it passes twice in a row on each platform it claims (flaky flows waste everyone's time). A `bug-open` flow must fail on the step that shows the bug. Fix selectors or waits (`extendedWaitUntil`, `waitForAnimationToEnd`) until it is stable; do not add `optional: true` to hide a failure.

## 4. Save and report
- Put the passing flows into `.maestro/`; keep `config.yaml` there (template in `assets/`).
- Run the whole suite once: `maestro --device <id> test --exclude-tags bug-open -e APP_ID=<id> .maestro/`.
- Return: flows added (name, tag, platforms, result), elements that need ids, and how to run the suite:
  - everything green: `maestro test --exclude-tags bug-open .maestro/`
  - open bugs only: `maestro test --include-tags bug-open .maestro/`

## "Run the saved tests"
On every new build, before the tickets, if `.maestro/` has flows: run the suite on both platforms (command above, per device; a few minutes) and report per flow: PASS / FAIL with the screenshot of the failing step.

A failing `smoke` or `regression` flow: walk the same path with agent-device and decide.
- **The app changed on purpose** (a ticket in this build moved or renamed the button, added a step): update the flow to the new path, run it green twice, and tell the person in one line ("updated onboarding.yaml: Get Started is now Start").
- **A bug** (the path a user takes is broken): `bug-report`, keep the flow as it is.
- Not sure which: ask the person, with the screenshot.

A `bug-open` flow that now passes: the bug may be fixed; say so and suggest "verify the fix for <ticket>".
