#!/bin/bash
# 처음 한 번 실행: Python iOS 런타임, yt-dlp, XcodeGen을 받아 프로젝트를 만든다.
set -euo pipefail
cd "$(dirname "$0")/.."
PY_TAG=3.13-b19; PY_FILE=Python-3.13-iOS-support.b19.tar.gz

mkdir -p Support/_dl
[ -d Support/Python.xcframework ] || {
  curl -fL -o Support/_dl/py.tgz "https://github.com/beeware/Python-Apple-support/releases/download/$PY_TAG/$PY_FILE"
  tar -xzf Support/_dl/py.tgz -C Support
}
# yt-dlp는 순수 Python 소스(zip)로 앱 번들에 넣는다. 업데이트하려면 이 스크립트를 다시 실행.
rm -rf App/app/yt_dlp
curl -fL -o Support/_dl/yt-dlp.tar.gz https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.tar.gz
tar -xzf Support/_dl/yt-dlp.tar.gz -C Support/_dl
cp -R Support/_dl/yt-dlp/yt_dlp App/app/yt_dlp
which xcodegen >/dev/null || brew install xcodegen
xcodegen generate
echo "완료: YTDownloader.xcodeproj 를 Xcode로 열고 Signing Team을 지정한 뒤 실행하세요."
