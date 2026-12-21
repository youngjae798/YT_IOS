#!/bin/bash
# 무료 Apple ID로 설치한 앱은 7일 뒤 열리지 않으므로, 새로 빌드해 USB로 연결한 아이폰에 다시 설치한다.
# 기존 IPA를 다시 설치하는 것으로는 만료일이 늘지 않아서 매번 빌드한다(서명·프로파일이 새로 만들어짐).
#
# 사용법: scripts/reinstall.sh [기기 ID]   (생략하면 연결된 첫 번째 기기)
set -euo pipefail

cd "$(dirname "$0")/.."
BUNDLE_ID="com.youngjae.ytdownloader"
DD="build/dd"

# 1) 기기 찾기
DEVICE="${1:-}"
if [ -z "$DEVICE" ]; then
  JSON="$(mktemp)"
  xcrun devicectl list devices --json-output "$JSON" >/dev/null 2>&1
  DEVICE="$(python3 -I - "$JSON" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))["result"]["devices"]
for x in d:
    if x["connectionProperties"].get("pairingState") == "paired" and x["hardwareProperties"].get("platform") == "iOS":
        print(x["identifier"]); break
PY
)"
  rm -f "$JSON"
fi
[ -n "$DEVICE" ] || { echo "연결된 아이폰을 찾지 못했습니다. USB로 연결하고 잠금을 풀어 주세요."; exit 1; }
echo "기기: $DEVICE"

# 2) 프로젝트 준비
# yt_dlp 폴더는 git에 없어서(setup.sh가 채움) 지워지면 앱이 "No module named 'yt_dlp'"로 실패한다.
[ -f App/app/yt_dlp/__init__.py ] || { echo "App/app/yt_dlp가 없어 yt-dlp를 받습니다."; scripts/update-ytdlp.sh; }
if [ ! -d YTDownloader.xcodeproj ]; then
  command -v xcodegen >/dev/null || export PATH="$HOME/bin:$PATH"
  xcodegen generate
fi

# 3) 빌드 (ARCHS는 하나만: Install Python stdlib 단계 때문)
xcodebuild -project YTDownloader.xcodeproj -scheme YTDownloader \
  -destination 'generic/platform=iOS' -derivedDataPath "$DD" \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=YES -allowProvisioningUpdates build -quiet

APP="$DD/Build/Products/Debug-iphoneos/YTDownloader.app"
[ -d "$APP" ] || { echo "빌드 결과를 찾지 못했습니다: $APP"; exit 1; }
[ -f "$APP/app/yt_dlp/__init__.py" ] || { echo "빌드된 앱에 yt_dlp가 없습니다: $APP/app"; exit 1; }

# 4) 서명 검증 후 설치 (앱 데이터는 유지됨)
# 빌드 직후 첫 설치가 프레임워크 서명 오류로 실패한 적이 있어, 검증하고 한 번 더 시도한다.
codesign --verify --deep --strict "$APP"
xcrun devicectl device install app --device "$DEVICE" "$APP" \
  || { echo "설치 실패, 한 번 더 시도합니다..."; sleep 3; xcrun devicectl device install app --device "$DEVICE" "$APP"; }
echo "완료: 7일 연장됨 ($(date -v+7d '+%Y-%m-%d')까지). 앱 실행: xcrun devicectl device process launch --device $DEVICE $BUNDLE_ID"
