#!/bin/bash
# 앱을 Release로 새로 빌드해 build/YTDownloader.ipa로 묶는다.
# Xcode(devicectl)로 아이폰에 설치할 수 없을 때 ideviceinstaller(reinstall.sh가 자동으로 씀)나 AltServer·Sideloadly 같은
# 사이드로딩 도구로 설치하기 위한 것이다. 그 도구들이 본인 Apple ID로 다시 서명하므로 exportArchive 없이
# 빌드한 .app을 Payload/에 넣어 zip으로 묶는다.
#
# 사용법: scripts/make-ipa.sh
set -euo pipefail

cd "$(dirname "$0")/.."
DD="build/dd"
OUT="build/YTDownloader.ipa"

# 1) 프로젝트 준비 (reinstall.sh와 같음)
[ -f App/app/yt_dlp/__init__.py ] || { echo "App/app/yt_dlp가 없어 yt-dlp를 받습니다."; scripts/update-ytdlp.sh; }
if [ ! -d YTDownloader.xcodeproj ]; then
  command -v xcodegen >/dev/null || export PATH="$HOME/bin:$PATH"
  xcodegen generate
fi

# 2) 빌드 (ARCHS는 하나만: Install Python stdlib 단계 때문)
# 이전 .app을 지우고 빌드한다. 증분 빌드에서 Swift가 바뀌지 않으면 Xcode가 앱 서명을 건너뛰는데,
# Install Python stdlib 단계는 매번 프레임워크를 다시 복사·서명해서 앱 서명과 어긋난다("a sealed resource is missing or invalid").
rm -rf "$DD/Build/Products/Release-iphoneos/YTDownloader.app"
echo "빌드 중..."
xcodebuild -project YTDownloader.xcodeproj -scheme YTDownloader -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath "$DD" \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=YES -allowProvisioningUpdates build -quiet

APP="$DD/Build/Products/Release-iphoneos/YTDownloader.app"
[ -d "$APP" ] || { echo "빌드 결과를 찾지 못했습니다: $APP"; exit 1; }
[ -f "$APP/app/yt_dlp/__init__.py" ] || { echo "빌드된 앱에 yt_dlp가 없습니다: $APP/app"; exit 1; }
codesign --verify --deep --strict "$APP"

# 3) Payload/YTDownloader.app → zip (-y: 심볼릭 링크 유지)
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
mkdir "$STAGE/Payload"
ditto "$APP" "$STAGE/Payload/YTDownloader.app"
rm -f "$OUT"
(cd "$STAGE" && zip -qry - Payload) > "$OUT"

VER="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Info.plist" 2>/dev/null || echo '?')"
echo "완료: $OUT ($(du -h "$OUT" | cut -f1 | tr -d ' '), 버전 $VER)"
echo "AltServer > Sideload .ipa… 또는 Sideloadly로 설치하세요(README의 'AltServer로 설치하기')."
