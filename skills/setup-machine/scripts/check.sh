#!/bin/bash
# Prints one line per tool: name, status (ok / missing / old), detail.
# Read-only: installs nothing, changes nothing. Safe to run any time.
set +e
os="$(uname -s)"
case "$os" in
  Darwin) plat=mac ;;
  Linux) if grep -qi microsoft /proc/version 2>/dev/null; then plat=wsl; else plat=linux; fi ;;
  MINGW*|MSYS*|CYGWIN*) plat=windows ;;
  *) plat=unknown ;;
esac
arch="$(uname -m)"
row() { printf '%-16s %-8s %s\n' "$1" "$2" "$3"; }
have() { command -v "$1" >/dev/null 2>&1; }

echo "platform: $plat ($arch)"
row TOOL STATUS DETAIL

have jq && row jq ok "$(jq --version)" || row jq missing "required by the kit hooks"
have git && row git ok "$(git --version | awk '{print $3}')" || row git missing ""

if have node; then
  v="$(node -v | tr -d v)"; maj="${v%%.*}"; min="$(echo "$v" | cut -d. -f2)"
  if [ "$maj" -gt 22 ] || { [ "$maj" -eq 22 ] && [ "$min" -ge 12 ]; }; then row node ok "$v"; else row node old "$v (agent-device needs >= 22.12)"; fi
else row node missing "agent-device needs >= 22.12"; fi

if have agent-device; then row agent-device ok "$(agent-device --version 2>/dev/null)"; else row agent-device missing "npm install -g agent-device"; fi
if have gh; then
  if gh auth status >/dev/null 2>&1; then row gh ok "logged in as $(gh api user -q .login 2>/dev/null)"; else row gh not-auth "run: gh auth login"; fi
else row gh missing "optional: only to build iOS from the app repo"; fi
mae="$(command -v maestro || ls "$HOME/.maestro/bin/maestro" 2>/dev/null)"
[ -n "$mae" ] && row maestro ok "$("$mae" --version 2>/dev/null | tail -1)" || row maestro missing "curl -fsSL https://get.maestro.mobile.dev | bash"

if have java && java -version >/dev/null 2>&1; then
  jv="$(java -version 2>&1 | head -1 | sed -E 's/.*version "([0-9]+).*/\1/')"
  [ "${jv:-0}" -ge 17 ] 2>/dev/null && row java ok "$jv" || row java old "${jv:-unknown} (need 17+)"
else row java missing "need 17+ (macOS ships a java stub that only prompts to install one)"; fi

sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
[ -z "$sdk" ] && [ -d "$HOME/Library/Android/sdk" ] && sdk="$HOME/Library/Android/sdk"
[ -z "$sdk" ] && [ -d "$HOME/Android/Sdk" ] && sdk="$HOME/Android/Sdk"
if [ -n "$sdk" ] && [ -d "$sdk" ]; then
  row android-sdk ok "$sdk"
  [ -x "$sdk/platform-tools/adb" ] && row adb ok "$("$sdk/platform-tools/adb" version | head -1 | awk '{print $NF}')" || row adb missing "sdkmanager platform-tools"
  [ -x "$sdk/emulator/emulator" ] && row emulator ok "" || row emulator missing "sdkmanager emulator"
  sm="$(ls "$sdk"/cmdline-tools/latest/bin/sdkmanager 2>/dev/null)"
  [ -n "$sm" ] && row cmdline-tools ok "" || row cmdline-tools missing ""
  imgs="$(ls -d "$sdk"/system-images/*/*/* 2>/dev/null | sed "s|$sdk/system-images/||" | tr '\n' ' ')"
  [ -n "$imgs" ] && row system-image ok "$imgs" || row system-image missing ""
  [ -x "$sdk/emulator/emulator" ] && { avds="$("$sdk/emulator/emulator" -list-avds 2>/dev/null | grep -v '^INFO' | tr '\n' ' ')"; [ -n "$avds" ] && row avd ok "$avds" || row avd missing ""; }
else row android-sdk missing "set ANDROID_HOME"; fi

if [ "$plat" = mac ]; then
  if xcode-select -p 2>/dev/null | grep -q Xcode.app; then row xcode ok "$(xcodebuild -version 2>/dev/null | head -1)"; else row xcode missing "install Xcode from the App Store (manual, once)"; fi
  rt="$(xcrun simctl list runtimes 2>/dev/null | grep -E '^iOS' | tail -1)"
  [ -n "$rt" ] && row ios-runtime ok "$rt" || row ios-runtime missing "xcodebuild -downloadPlatform iOS"
  qs="$(xcrun simctl list devices 2>/dev/null | grep -E '^\s+qa-' | sed -E 's/^ +//; s/ \(.*//' | tr '\n' ',')"
  [ -n "$qs" ] && row qa-simulators ok "$qs" || row qa-simulators missing ""
  have axe && row axe ok "$(axe --version 2>/dev/null) (optional)" || row axe missing "optional"
  have brew && row brew ok "" || row brew missing "needed to install the rest"
  have magick && row imagemagick ok "(optional)" || row imagemagick missing "optional, for design diffs"
fi
row disk-free info "$(df -h "$HOME" | tail -1 | awk '{print $4}')"
