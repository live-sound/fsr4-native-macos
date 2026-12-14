#!/bin/bash
# Like live_modes.sh, but with the actual Mac App Sandbox and launch helper.
set -eu
app="$(cd "$1" && pwd -P)"
cd "$(dirname "$0")/../../.."
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
home="$(cd "$scratch" && pwd -P)"
game="$home/Fixture.app"
mkdir -p "$game/Contents/MacOS" "$game/Contents/Resources"
# An app under a development checkout may be unreadable to sandboxed games.
# Stage a private copy in the fixture bundle, leaving the installed app alone.
if [[ "$app" != /Applications/* ]]; then
    ditto "$app" "$game/Contents/Resources/FSR4Mac.app"
    app="$game/Contents/Resources/FSR4Mac.app"
fi
cat > "$game/Contents/Info.plist" <<'EOF'
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>org.fsr4mac.SandboxFixture</string>
<key>CFBundleExecutable</key><string>Fixture</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
EOF
echo '<plist version="1.0"><dict><key>com.apple.security.app-sandbox</key><true/></dict></plist>' > "$home/sandbox.plist"
xcrun clang++ -std=c++17 -O2 -fobjc-arc -mmacosx-version-min=26.0 -DSANDBOX_HOST \
    -I"$app/Contents/Resources/MFXSwitch/include" -Itools/bench -Isrc/fsr41x -Isrc/common \
    -framework Foundation -framework Metal -framework MetalFX \
    tests/installer/mfxswitch/live_modes.mm -o "$game/Contents/MacOS/Fixture"
codesign -fs - --entitlements "$home/sandbox.plist" "$game"
xcrun swiftc -swift-version 6 tools/installer/Sources/{NativeLaunch,MFXSwitch,HookActivity}.swift \
    tests/installer/mfxswitch/sandbox.swift -o "$home/check"
env -i HOME="$home" CFFIXED_USER_HOME="$home" "$home/check" "$app" "$home" "$game/Contents/MacOS/Fixture"
