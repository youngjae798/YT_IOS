#!/bin/bash
# 무료 Apple ID로 설치한 앱은 7일 뒤 열리지 않으므로, 새로 빌드해 USB로 연결한 아이폰에 다시 설치한다.
# 기존 IPA를 다시 설치하는 것으로는 만료일이 늘지 않아서 매번 빌드한다(서명·프로파일이 새로 만들어짐).
#
# 사용법: scripts/reinstall.sh [기기 ID]   (생략하면 연결된 첫 번째 기기)
set -euo pipefail

cd "$(dirname "$0")/.."
ARG="${1:-}"
BUNDLE_ID="com.youngjae.ytdownloader"
DD="build/dd"

# 1) 기기 찾기
# 페어링 기록만 있고 지금 연결할 수 없는 기기(tunnelState가 unavailable)를 고르면
# 몇 분 빌드한 뒤 설치에서 "The specified device was not found"로 실패하므로 빌드 전에 확인한다.
# USB로 꽂혀 있고 USB 목록에도 보이는데 이 상태가 된 적이 있다(원인 미확정, 나중에 저절로 connected로 돌아옴).
# 그럴 때는 ideviceinstaller(brew install ideviceinstaller)로 IPA를 설치한다. Xcode의 개발 연결이 아니라
# 일반 USB 연결(lockdown)로 설치하므로 Xcode 버전과 상관없다. Xcode가 만든 프로파일에 기기가 들어 있어 다시 서명할 필요도 없다.
JSON="$(mktemp)"
xcrun devicectl list devices --json-output "$JSON" >/dev/null 2>&1 || true
RESULT="$(python3 -I - "$JSON" "${1:-}" <<'PY2'
import json, sys
try:
    devices = json.load(open(sys.argv[1]))["result"]["devices"]
except Exception:
    devices = []
want = sys.argv[2]
cands = [x for x in devices
         if x["hardwareProperties"].get("platform") == "iOS"
         and x["connectionProperties"].get("pairingState") == "paired"
         and (not want or want in (x["identifier"], x["hardwareProperties"].get("udid")))]
def ok(x):
    c = x["connectionProperties"]
    return c.get("tunnelState") != "unavailable" and bool(c.get("transportType"))
good = [x for x in cands if ok(x)]
if good:
    print("OK", good[0]["identifier"])
elif cands:
    x = cands[0]
    print("UNAVAILABLE", x["hardwareProperties"].get("udid", "-"),
          x["deviceProperties"].get("osVersionNumber", "?"), x["deviceProperties"].get("name", ""))
PY2
)"
rm -f "$JSON"
set -- $RESULT
MODE=devicectl
case "${1:-}" in
  OK) DEVICE="$2" ;;
  UNAVAILABLE) MODE=ideviceinstaller; UDID="$2"; DESC="${*:4}, iOS $3" ;;
  *) MODE=ideviceinstaller; UDID="${ARG:-}"; DESC="" ;;
esac

if [ "$MODE" = ideviceinstaller ]; then
  XCODE="$(xcodebuild -version 2>/dev/null | head -1)"
  if ! command -v ideviceinstaller >/dev/null || ! command -v idevice_id >/dev/null; then
    if [ -n "$DESC" ]; then
      echo "아이폰($DESC)에 Xcode로 연결할 수 없습니다. 페어링 기록은 있지만 지금 설치할 수 있는 상태가 아닙니다."
      echo "  - USB로 연결하고 잠금을 푼 뒤, '이 컴퓨터를 신뢰' 창이 뜨면 신뢰를 누르세요."
      echo "  - 케이블을 다시 꽂거나 잠시 뒤 다시 실행해 보세요."
      echo "  - brew install ideviceinstaller 로 설치해 두면 이럴 때 Xcode 없이 설치합니다."
    else
      echo "연결된 아이폰을 찾지 못했습니다. USB로 연결하고 잠금을 풀어 주세요."
    fi
    exit 1
  fi
  # devicectl이 기기를 아예 모르면 USB에 보이는 첫 번째 기기(또는 인자로 받은 UDID)를 쓴다.
  CONNECTED="$(idevice_id -l 2>/dev/null || true)"
  if [ -z "${UDID:-}" ] || [ "$UDID" = "-" ]; then UDID="$(printf '%s\n' "$CONNECTED" | head -1)"; fi
  if [ -z "$UDID" ] || ! printf '%s\n' "$CONNECTED" | grep -qx "$UDID"; then
    echo "연결된 아이폰을 찾지 못했습니다. USB로 연결하고 잠금을 풀어 주세요."; exit 1
  fi
  echo "Xcode(${XCODE:-?})로는 아이폰에 연결할 수 없어 ideviceinstaller로 설치합니다."
  echo "기기: $UDID ($(ideviceinfo -u "$UDID" -k DeviceName 2>/dev/null), iOS $(ideviceinfo -u "$UDID" -k ProductVersion 2>/dev/null))"
else
  echo "기기: $DEVICE"
fi

# 프로파일 만료일(앱이 열리지 않게 되는 날)
expiry() {
  security cms -D -i "$1/embedded.mobileprovision" 2>/dev/null \
    | python3 -I -c 'import plistlib,sys; print(plistlib.load(sys.stdin.buffer)["ExpirationDate"].strftime("%Y-%m-%d"))' 2>/dev/null \
    || date -v+7d '+%Y-%m-%d'
}

# ideviceinstaller 모드: make-ipa.sh가 프로젝트 준비·Release 빌드·yt_dlp와 서명 확인을 하고 IPA를 만든다.
if [ "$MODE" = ideviceinstaller ]; then
  scripts/make-ipa.sh
  # ideviceinstaller는 실패해도 0으로 끝나는 경우가 있어 출력의 "Install: Complete"로 성공을 판단한다.
  ipa_install() {
    local out; out="$(ideviceinstaller -u "$UDID" install build/YTDownloader.ipa 2>&1)" || true
    printf '%s\n' "$out" | tail -3
    [[ "$out" == *"Install: Complete"* ]]
  }
  ipa_install || { echo "설치 실패, 한 번 더 시도합니다..."; sleep 3; ipa_install; } \
    || { echo "설치하지 못했습니다. 아이폰 잠금을 풀고 다시 시도하세요."; exit 1; }
  echo "완료: $(expiry build/dd/Build/Products/Release-iphoneos/YTDownloader.app)까지 사용 가능. 아이폰에서 앱을 직접 여세요(이 방법으로는 Mac에서 실행할 수 없음)."
  exit 0
fi

# 2) 프로젝트 준비
# yt_dlp 폴더는 git에 없어서(setup.sh가 채움) 지워지면 앱이 "No module named 'yt_dlp'"로 실패한다.
[ -f App/app/yt_dlp/__init__.py ] || { echo "App/app/yt_dlp가 없어 yt-dlp를 받습니다."; scripts/update-ytdlp.sh; }
if [ ! -d YTDownloader.xcodeproj ]; then
  command -v xcodegen >/dev/null || export PATH="$HOME/bin:$PATH"
  xcodegen generate
fi

# 3) 빌드 (ARCHS는 하나만: Install Python stdlib 단계 때문)
# 이전 .app을 지우고 빌드한다. 증분 빌드에서 Swift가 바뀌지 않으면 Xcode가 앱 서명을 건너뛰는데,
# Install Python stdlib 단계는 매번 프레임워크를 다시 복사·서명해서 앱 서명과 어긋난다("a sealed resource is missing or invalid").
rm -rf "$DD/Build/Products/Debug-iphoneos/YTDownloader.app"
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
echo "완료: $(expiry "$APP")까지 사용 가능. 앱 실행: xcrun devicectl device process launch --device $DEVICE $BUNDLE_ID"
