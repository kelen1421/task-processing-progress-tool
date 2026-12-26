#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
version=$(<VERSION)
identity="${TASK_PROGRESS_SIGNING_IDENTITY:--}"
build=28
fixture="${TASK_PROGRESS_FIXTURE_BUILD:-0}"
if [[ "$fixture" == 1 ]]; then
  APP="$PWD/dist-fixture/ai工作台测试.app"
  bundle_id="org.taskprogress.fixture.v1102"
else
  APP="$PWD/dist/ai工作台.app"
  bundle_id="local.codex.progress"
fi
SDK_PATH="${TASK_PROGRESS_SDK:-$(xcrun --sdk macosx --show-sdk-path)}"
BUILD_TEMP="$(mktemp -d "${TMPDIR:-/tmp}/task-progress-build.XXXXXX")"
trap 'rm -rf "$BUILD_TEMP"' EXIT
mkdir -p "$APP/Contents/MacOS"
typeset -a arches
arches=(${=TASK_PROGRESS_ARCHS:-arm64 x86_64})
for arch in $arches; do
  [[ "$arch" == arm64 || "$arch" == x86_64 ]] || { print -u2 'Unsupported target'; exit 2; }
  xcrun swiftc -O -sdk "$SDK_PATH" -target "$arch-apple-macosx13.0" Sources/*.swift -o "$BUILD_TEMP/$arch" -framework Cocoa -framework SwiftUI -framework ApplicationServices -lsqlite3
done
if [[ ${#arches} == 2 ]]; then
  xcrun lipo -create "$BUILD_TEMP/arm64" "$BUILD_TEMP/x86_64" -output "$APP/Contents/MacOS/CodexProgress"
else
  cp "$BUILD_TEMP/$arches[1]" "$APP/Contents/MacOS/CodexProgress"
fi
python3 - "$APP/Contents/Info.plist" "$bundle_id" "$version" "$build" <<'PYPLIST'
import pathlib, plistlib,sys
pathlib.Path(sys.argv[1]).write_bytes(plistlib.dumps(dict(CFBundleExecutable='CodexProgress',CFBundleIdentifier=sys.argv[2],CFBundleName='ai工作台',CFBundleDisplayName='ai工作台',CFBundleVersion=sys.argv[4],CFBundleShortVersionString=sys.argv[3],LSUIElement=True,LSMinimumSystemVersion='13.0',NSHighResolutionCapable=True)))
PYPLIST
codesign --force --sign "$identity" "$APP"
codesign --verify --deep --strict "$APP"
print "Built: $APP"
