---
name: setup-machine
description: Prepare a QA engineer's computer for mobile testing - detect Mac / Windows / Linux, check and install what is missing (Xcode tools, an iOS simulator runtime and test simulators, Java 17, Android SDK, emulator, a Google Play system image and a test emulator, Node 22, the agent-device driver, jq; Maestro for saved tests), connect the tracker, then prove it works with a headless smoke check and print a status table. Safe to run again; skips what is already there. Use when someone says "prepare my machine", "set up my Mac for QA", "install the tools", on day one, or when another skill finds a tool missing.
---

# Set up the machine

Goal: after this, the agent can boot a simulator and an emulator headless, install a build, tap through it, take screenshots and read the tracker. The person only clicks OS prompts (password, licence, "allow"). Never ask them to do what a command can do.

## Rules
- **Check first, install only what is missing.** Start and end with `bash <this skill>/scripts/check.sh`. It only reads.
- **Headless.** Never `open`, never `open -a Simulator`, never an emulator without `-no-window`.
- **Ask once** before the first install: list what will be installed and roughly how long (Xcode runtime and system images take the longest). Then run everything without more questions.
- Commands that need a password (`sudo`, the Homebrew installer) are interactive: ask the person to run them in this session with `! <command>`, then continue.
- Do not uninstall, upgrade or reconfigure tools that already work. Do not touch the person's own simulators or AVDs.
- Free tools only.

## 1. Detect
Run `check.sh`. It prints the platform (`mac`, `linux`, `wsl`, `windows`), the CPU (`arm64` / `x86_64`) and one row per tool. Pick the path:

| Platform | iOS | Android |
|---|---|---|
| Mac | yes | yes |
| Linux | no: iOS needs a Mac | yes (needs KVM: `ls /dev/kvm`) |
| Windows | no: iOS needs a Mac | yes, see "Windows" below |

## 2. Install what is missing (Mac)

| Tool | Check | Install |
|---|---|---|
| Homebrew | `brew -v` | ask the person: `! /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"` |
| jq | `jq --version` | `brew install jq` (macOS 15 and later already have it) |
| GitHub (optional) | `gh auth status` | only if this person builds iOS from the app's repo themselves (`get-build` path B): `brew install gh`, then ask them to run `! gh auth login`. Builds that come as a zip or an APK need no GitHub. |
| Xcode | `xcode-select -p` shows `Xcode.app` | **the one manual step**: the person installs Xcode from the App Store. Then: `! sudo xcodebuild -license accept`, `xcodebuild -runFirstLaunch` |
| iOS runtime | `xcrun simctl list runtimes` has an iOS line | `xcodebuild -downloadPlatform iOS` |
| Test simulators | `xcrun simctl list devices \| grep qa-` | `xcrun simctl create qa-iphone "<newest iPhone Pro in simctl list devicetypes>" <runtime id>` and `qa-iphone-small` from the smallest iPhone type (e.g. iPhone 17e / SE) |
| Java 17+ | `java -version` | `brew install --cask zulu@17` |
| Android SDK | `$ANDROID_HOME` set and exists | `brew install --cask android-commandlinetools`; `export ANDROID_HOME="$HOME/Library/Android/sdk"`; `sdkmanager --sdk_root="$ANDROID_HOME" "cmdline-tools;latest"`. Add `ANDROID_HOME` and `$ANDROID_HOME/{platform-tools,emulator,cmdline-tools/latest/bin}` to `PATH` in `~/.zshrc` |
| SDK parts | `sdkmanager --list_installed` | `yes \| sdkmanager --licenses`; `sdkmanager "platform-tools" "emulator" "platforms;android-36" "system-images;android-36;google_apis_playstore;<abi>"` (`<abi>` = `arm64-v8a` on Apple silicon, `x86_64` elsewhere) |
| Test emulator | `emulator -list-avds \| grep qa-` | `avdmanager create avd -n qa-pixel -k "system-images;android-36;google_apis_playstore;<abi>" -d pixel_9` (answer "no" to a custom profile) |
| Node 22.12+ | `node -v` | `brew install node@22` (or the person's nvm: `nvm install 22`) |
| agent-device (driver) | `agent-device --version` | `npm install -g agent-device` |
| Maestro | `maestro --version` | `curl -fsSL "https://get.maestro.mobile.dev" \| bash` (saved tests, `save-flows`) |
| AXe (optional) | `axe --version` | `brew install cameroncooke/axe/axe` |
| ImageMagick (optional) | `magick -version` | `brew install imagemagick` |

Why the Google Play image: Play internal-testing builds install through the Play Store, which only exists on `google_apis_playstore` images. Signing into Google on that emulator is a one-time human step (done in `get-build` when needed).

The `qa-` simulators and AVD stay on the machine: they are the person's standing test devices. Anything made only for a check is named `cc-qa-<purpose>` and deleted after.

## 3. Linux
Same Android rows with `apt`/`dnf`: `sudo apt install -y jq openjdk-17-jdk unzip`, cmdline-tools zip from developer.android.com into `$HOME/Android/Sdk/cmdline-tools/latest`, `x86_64` image, KVM group (`sudo usermod -aG kvm $USER`). Node, agent-device and Maestro as on Mac.

## 4. Windows
Android only; iOS testing needs a Mac.
- Tools (PowerShell, as the person): `winget install jqlang.jq Microsoft.OpenJDK.17 OpenJS.NodeJS.LTS`, then Android Studio or the cmdline-tools zip, the `x86_64` Google Play image, AVD `qa-pixel`, `emulator -avd qa-pixel -no-window`.
- **Driver on Windows: mobile-mcp**, not agent-device. mobile-mcp documents Android emulators on Windows; agent-device does not list Windows as supported. Add it once: `claude mcp add --scope user mobile-mcp -- npx -y @mobilenext/mobile-mcp@latest`, restart the agent. Its tools do the same steps: list the elements on screen, tap, type, swipe, screenshot, install and launch the app. Every skill's `agent-device` step maps to the matching mobile-mcp tool.
- **Video on Windows (only when asked):** mobile-mcp stops a recording by killing the recorder, and on Windows that kill comes before the file is saved (mobile-mcp issue #538; fix proposed in PR #617, not released yet). Use Android's own recorder with a time limit, so it stops by itself and nothing is killed: `adb shell screenrecord --time-limit <seconds, max 180> /sdcard/<name>.mp4`, then `adb pull /sdcard/<name>.mp4 .agent/qa/<KEY>/videos/` and `adb shell rm /sdcard/<name>.mp4`. Longer than 3 minutes: several clips in a row.
- Maestro runs natively on Windows: Java 17 and the zip from the Maestro docs; flow names without `: > ? |`.
- Smoke check: launch Settings on the emulator through mobile-mcp, tap one item, take a screenshot.
- Not run on a Windows machine yet: say so in the summary.

## 5. Smoke check
Prove the tools work together. Name everything `cc-qa-smoke`, delete it at the end.

```bash
# iOS (Mac)
U=$(xcrun simctl create cc-qa-smoke "<iPhone type>" <runtime id>); xcrun simctl boot "$U"; xcrun simctl bootstatus "$U" -b
agent-device open com.apple.Preferences --udid "$U" --session cc-qa-smoke     # prints an accessibility tree with @refs
agent-device press 'text="General"' --settle --session cc-qa-smoke             # tap works
agent-device screenshot "$TMPDIR/cc-qa-smoke-ios.png" --pixel-density 3 --session cc-qa-smoke
agent-device close --session cc-qa-smoke
xcrun simctl shutdown "$U"; xcrun simctl delete "$U"

# Android
emulator -avd qa-pixel -no-window -no-audio -no-boot-anim -no-snapshot-save -read-only &
adb wait-for-device; until [ "$(adb shell getprop sys.boot_completed | tr -d '\r')" = 1 ]; do sleep 2; done
agent-device open com.android.settings --serial emulator-5554 --session cc-qa-smoke-a
agent-device screenshot "$TMPDIR/cc-qa-smoke-android.png" --session cc-qa-smoke-a
agent-device close --session cc-qa-smoke-a
adb -s emulator-5554 emu kill
```
The first iOS `open` builds the driver's runner once (about a minute). Look at both screenshots (downscale first: `sips -Z 1000`). If a step fails, fix the cause and rerun that step; do not report "ready" on a failed smoke check.

## 6. Tracker
QA engineers get their tickets from the tracker. Check whether the Linear tools are in this session (names start with `mcp__linear` or `mcp__claude_ai_Linear`); if so, ask them who is logged in and show it. If not, give the steps one at a time:
1. In a terminal (not inside the agent): `claude mcp add --transport http --scope user linear https://mcp.linear.app/mcp`
2. Restart the agent, type `/mcp`, choose `linear`, "Authenticate", log in in the browser with your work account.
If the person's Claude account already has the Linear connector on claude.ai, it is already on: `/mcp` shows it and step 1 is not needed. A team on another tracker: its MCP server, same idea.

## 7. Report
Run `check.sh` again and show a short table:

| Area | Status |
|---|---|
| iOS simulators | ready: qa-iphone (iPhone 17 Pro, iOS 27.0), qa-iphone-small |
| Android emulator | ready: qa-pixel (API 36, Google Play) |
| Driver | agent-device 0.22.x, smoke check passed on iOS and Android |
| Saved tests | Maestro 2.x |
| GitHub | not needed (builds come as a zip or an APK), or "logged in as <login>" if they build iOS from the repo |
| Tracker | Linear connected as <name>, or "not connected": the steps in section 6 |
| Not done | <what and why, e.g. "Xcode not installed yet: install from the App Store, then say 'continue'"> |

Then the next step in one line: "Say 'what do I have to test?'"
