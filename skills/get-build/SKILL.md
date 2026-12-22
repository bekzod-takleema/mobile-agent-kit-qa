---
name: get-build
description: Get the build under test onto the iOS simulator and Android emulator with the least manual work, and prove what is installed (version, build number, bundle id / package). iOS - TestFlight builds cannot run on a simulator, so the agent builds a simulator app of the same version from the repo (no signing), or a developer shares a simulator .app zip. Android - APK, AAB, Play internal testing or Firebase App Distribution on the emulator (also the Windows path). Use when a QA engineer says "install build 3.261217.1", "install this APK", "get the build", "test the TestFlight build", or before a test run or a bug hunt.
---

# Get the build

Find the cheapest path that gives the **same app the users will get** (same version, same server, release configuration when possible), install it clean, and prove what is installed. Free paths only. The person does only what needs their hands or their accounts; say exactly which tap.

## 0. What are we testing?
From the person's words or the ticket: platform(s), version and build number (e.g. `3.261217.1`, `4.12 (1870)`), server, and where the build is. Write it down; every report header uses it. Missing: take the newest build the team shared for QA and say so.

Run `bash ~/.claude/skills/setup-machine/scripts/check.sh` first if `agent-device`, `adb` or `xcrun` is missing, and follow `setup-machine` for the missing rows.

## 1. iOS: pick the path

TestFlight and App Store builds are signed for real iPhones; they never run on a simulator. So the agent tests a **simulator build of the same version**:

| # | Path | Needs | Manual work |
|---|---|---|---|
| A | **The release owner shares a simulator build** (a zip with the `.app`) with each TestFlight release, like an APK | the release owner runs one script per release (below) | download the zip if it is behind a login |
| B | **The agent builds it** from the repo at the version under test | Mac, Xcode, read access to the repo | none after setup |

Real iPhone with TestFlight, driven by the agent: not supported (the driver needs its own signing on the phone). Rows that need real hardware (Bluetooth devices such as a ring, push, camera, Face ID, purchases) stay with a person: mark them NOT RUN with "real device".

### A. The simulator build from the release owner
The release owner runs `skills/get-build/scripts/make-simulator-build.sh <Scheme>` from this kit in the app repo, at the commit that went to TestFlight, and shares `<App>-<version>-sim.zip` with QA. It has every config file the app needs, so QA needs no repo access and no secrets.

QA side: "install this" with the zip (Slack / Drive download, or a path).
```bash
mkdir -p .agent/qa/builds/<version>
cp <zip> .agent/qa/builds/<version>/ && unzip -q -o .agent/qa/builds/<version>/*.zip -d .agent/qa/builds/<version>/
```
Then install (section 3). The simulator build's build number may differ from TestFlight's (Xcode Cloud numbers its own builds); the version and the commit are what match. Write both in the build file.

### B. The agent builds it from the repo
Only when the person has read access to the app repo and no zip was shared.
1. **The repo.** Use the person's clone if they have one; otherwise clone it once: `gh repo clone <owner>/<repo> ~/qa-repos/<repo>`.
2. **Which version.** `git -C <repo> fetch --tags origin`, then `git -C <repo> ls-remote --tags --heads origin | grep -F '<version>'`. Teams tag builds `v<version>[-<n>]` or keep `release/<version>` branches. Nothing matches: ask for the zip (path A).
3. **Build without touching the person's checkout:**
   ```bash
   git -C <repo> worktree add --detach "$TMPDIR/cc-qa-build-<version>" <tag or origin/release/<version>>
   cd "$TMPDIR/cc-qa-build-<version>"
   OUT_DIR="$PWD/../" bash ~/.claude/skills/get-build/scripts/make-simulator-build.sh <Scheme>
   ```
   The scheme: `xcodebuild -list`. If the project needs a dependency step first (`pod install`, `tuist generate`, `xcodegen`; its README or `ci_scripts/` say), run it before. The script's flags are the ones proven on a real app: no `-sdk iphonesimulator` (breaks Swift macros), `ARCHS=arm64` (vendor frameworks often ship only that simulator slice), macro and plugin validation skipped (Xcode would ask a human).
4. **It fails on a missing file** (a `.plist`, `.xcconfig`, `.env` that is not in git): stop and ask for the zip (path A). Never copy a developer's secrets.
5. **Clean up:** `git -C <repo> worktree remove --force "$TMPDIR/cc-qa-build-<version>"`.

## 2. Android: pick the path

| # | Path | Needs | Manual work |
|---|---|---|---|
| A | **APK** (debug/QA/release) from a developer, Firebase App Distribution email, or a GitHub release | the file | download if it is behind a login |
| B | **AAB** | `bundletool` (`brew install bundletool`) | none |
| C | **Play internal testing** on the `qa-pixel` emulator (Google Play image) | the tester's Google account is on the internal-testing list | sign into Google on the emulator once; accept the opt-in link once |
| D | **Firebase App Distribution** | tester invite | open the invite once on the emulator, then the agent taps "Download" in App Tester |
| E | Agent builds from the repo at the same version | repo access, `./gradlew :<app>:assemble<Variant>` in a detached worktree as for iOS | none |

```bash
adb install -r -d <file.apk>                                                     # A
bundletool build-apks --bundle=<app.aab> --output="$TMPDIR/cc-qa.apks" --mode=universal --overwrite
unzip -p "$TMPDIR/cc-qa.apks" universal.apk > "$TMPDIR/cc-qa-universal.apk" && adb install -r "$TMPDIR/cc-qa-universal.apk"   # B
adb shell am start -a android.intent.action.VIEW -d 'market://details?id=<package>'                                         # C: then the agent taps Install/Update
```
"Install this APK" with a file in Downloads or on the Desktop: copy it to `.agent/qa/builds/<version>-<build>/` first and install from there. C and D are driven with `agent-device` on the emulator like any app. A real Android phone: enable USB debugging, `adb devices`, same commands with `-s <serial>`. On Windows every Android path works the same (Windows has no iOS).

## 3. Install clean and prove it
Clean install unless the test is an upgrade (then install the old build first, make data, install the new one over it).

| | iOS simulator | Android |
|---|---|---|
| Install | `xcrun simctl uninstall <udid> <bundle-id>; xcrun simctl install <udid> <App.app>` | `adb uninstall <package>; adb install <apk>` |
| Bundle id / package | `plutil -extract CFBundleIdentifier raw <App.app>/Info.plist` | `aapt2 dump badging <apk> \| head -1` (in `build-tools`) |
| Version (build) | `plutil -extract CFBundleShortVersionString raw ...`, `CFBundleVersion` | `adb shell dumpsys package <package> \| grep -E 'versionName\|versionCode'` |
| Launches | `agent-device open <bundle-id> --udid <udid> --session qa-ios` | `agent-device open <package> --serial <serial> --session qa-android` |

Write `.agent/qa/builds/<version>-<build>.md`: platform, version (build), bundle id / package, configuration (Release / debug), server, source (built from tag `<tag>` / zip from `<who>` / APK from `<where>`), file checksum (`shasum -a 256`), date. Every report links this file.

Later, if the team's CI attaches a simulator app and an APK to every build, the agent can download them itself; nothing above needs it.

## 4. Done
Say what is installed where, in one table (platform, device, version (build), source), and what is not available and why.
