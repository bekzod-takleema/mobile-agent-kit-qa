# mobile-agent-kit-qa

A QA assistant for a native iOS and Android app (Ameen), built on Claude Code. It reads your tickets in Linear, writes a test plan for you to approve, installs the build on an iPhone simulator and an Android emulator, taps through the app itself, takes screenshots and logs, writes bug reports and drafts the tracker updates. It learns from your corrections.

**You still** decide what to test and approve the plan, decide what is a bug and how severe, do the checks that need a real phone or your accounts, and say when something may be posted to the tracker. Nothing is posted without your words.

## Day one (about an hour, mostly downloads)
1. **Mac:** install Xcode from the App Store (the only manual install). Windows or Linux: Android only.
2. **Install the kit:** clone this repo, open Claude Code in its folder and say **"install this"**. It copies the kit into `~/.claude` (with backups) and checks it. Restart Claude Code.
3. **Connect Linear:** in a terminal `claude mcp add --transport http --scope user linear https://mcp.linear.app/mcp`, restart Claude Code, type `/mcp` → `linear` → Authenticate. If Linear is already connected in your claude.ai account, `/mcp` shows it and you can skip this. The agent walks you through it if it is missing.
4. **Make a folder per app** and always open Claude Code there, e.g. `mkdir -p ~/QA/ameen && cd ~/QA/ameen && claude`.
5. Say **"prepare my machine"**. It installs and checks the simulator runtime, Java, Android SDK, emulator and the driver that taps through the app (`agent-device`), creates the `qa-iphone`, `qa-iphone-small` and `qa-pixel` test devices and proves they work. You only type your password when asked.

## What to say
Your own words, any language. For example:

| You say | The agent |
|---|---|
| "What do I have to test?" | lists your Linear tickets in Ready for QA, asks which ones, writes a test plan per ticket for you to approve, tests on both platforms, drafts the comments and statuses |
| "Test <ticket>" | the same for one ticket |
| "Install build 3.261217.1" / "install this APK" | puts that build on the simulator and emulator and proves the version |
| "Look for bugs in the donations screen" | a bug hunt in that area: main flows, edge cases, dark mode, largest text, Arabic, offline, accessibility |
| "Write up this bug" + your notes or screenshots | one clean bug report, checked for duplicates |
| "Verify the fix for <bug ticket>" | shows the bug on the old build, then the same steps 3 times on the new one, and a verdict |
| "Post it" / "yes, post" | posts exactly the drafts you approved |
| "Record a video of it" | adds a video (by default the evidence is screenshots and logs) |
| (automatic) | after each run, found bugs and the app's main paths are saved as Maestro tests; on each new build they run first, free and in minutes. A failing test is checked: the app changed on purpose (the test is updated) or a bug |
| "This is intended, not a bug" | fixes its report and records a lesson |
| "Show my lessons" | what it has learned from you |

If you name a time ("30 minutes on onboarding"), it keeps to it. Otherwise it tests the plan to the end.

## How the build gets to the agent
- **iOS:** TestFlight builds run only on real iPhones, never on a simulator. So with each TestFlight release, the release owner also shares a **simulator build of the same version**: a zip, like an APK. You give it to the agent ("install this" + the zip) and it installs it. No repo access, no secrets. The release owner gets one file from this kit, `skills/get-build/scripts/make-simulator-build.sh`, and runs `bash make-simulator-build.sh "<Scheme>"` in the app repo at the TestFlight commit (about 5 minutes; proven on Ameen 3.261217.1). If you have read access to the app repo, the agent can also build it itself.
- **Android:** an APK from a developer or Firebase App Distribution, an AAB, or Play internal testing on the emulator (you sign into Google on it once).

Later, the team's CI can attach a simulator app and an APK to every build so the agent downloads them itself; not needed now.

## What still needs a person
- Signing in: your own or a test account; you type the password or open the email link once. Account features then work on the simulator like on a phone. Also Google or GitHub once.
- Real-device-only checks: Bluetooth devices (e.g. a ring), push notifications, camera, Face ID, purchases and real payments. The plan marks them "manual" and the report lists them as NOT RUN with what to check.
- Deciding severity disputes and what goes to the tracker.

## The agent learns from you
When it gets something wrong, **tell it what and why**: "this is intended, not a bug", "test Arabic first", "our QA status is Ready for QA". It writes one line into its lessons and reads them at the start of every session, so the same mistake is unlikely to happen again. Lessons are yours: `.agent/LESSONS.md` for this app, `~/.claude/LESSONS.md` for how you work everywhere. Correct it every time; after a month the difference is large.

## Where files live
Installed once, for every app on this computer (global):
```
~/.claude/
├── CLAUDE.md                how the agent works with you
├── LESSONS.md               your lessons for every app (appears with the first one)
├── settings.json            the hooks are switched on here
├── skills/                  test-tickets, get-build, explore, bug-report, save-flows, setup-machine, lesson
├── agents/qa.md             the tester that runs the plan
├── hooks/                   load lessons, block secrets, keep the tester read-only
└── templates/               QA report, lessons
```
Made while you work, in one folder per app (local):
```
~/QA/ameen/                  the folder you open Claude Code in
├── .agent/
│   ├── LESSONS.md           your lessons for this app
│   └── qa/
│       ├── builds/          what was installed (version, source, checksum)
│       ├── <ticket>/        plan.md, report.md, bugs/, shots/, logs/
│       └── EXP-<build>/     a bug hunt: explore.md, bugs/, shots/
└── .maestro/                saved tests: found bugs and main paths
```

## Inside this repo
```
CLAUDE.md             how the agent works with you
skills/               test-tickets, get-build, explore, bug-report, save-flows, setup-machine, lesson
agents/qa.md          the tester that runs a plan; it cannot change code, git, the tracker or your screen
hooks/                lessons at start, block secrets and wipes, keep the tester read-only
templates/            qa-report.md, LESSONS.md
tests/test-hooks.sh   checks every hook
INSTALL.md            what Claude does when you say "install this"
HOW-IT-WORKS.md       the moving parts
```
