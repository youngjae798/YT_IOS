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
# MP3 인코더 LAME 3.100 (LGPL): 필요한 소스만 Support/lame에 복사해 앱에 직접 컴파일해 넣는다.
[ -d Support/lame/src ] || {
  curl -fL -o Support/_dl/lame.tgz https://downloads.sourceforge.net/project/lame/lame/3.100/lame-3.100.tar.gz
  tar -xzf Support/_dl/lame.tgz -C Support/_dl
  L=Support/_dl/lame-3.100
  mkdir -p Support/lame/src/vector Support/lame/include
  cp $L/libmp3lame/*.c $L/libmp3lame/*.h Support/lame/src/
  cp $L/libmp3lame/vector/lame_intrin.h Support/lame/src/vector/
  cp $L/include/lame.h $L/COPYING Support/lame/include/
  mv Support/lame/include/COPYING Support/lame/COPYING
  cat > Support/lame/include/config.h <<'EOF2'
#define STDC_HEADERS 1
#define HAVE_STDINT_H 1
#define HAVE_INTTYPES_H 1
#define HAVE_LIMITS_H 1
#define HAVE_STRING_H 1
#define HAVE_ERRNO_H 1
#define HAVE_FCNTL_H 1
#define HAVE_STRCHR 1
#define HAVE_MEMCPY 1
#define PACKAGE "lame"
#define VERSION "3.100"
#define LAME_LIBRARY_BUILD 1
typedef float ieee754_float32_t;
typedef double ieee754_float64_t;
EOF2
}
which xcodegen >/dev/null || brew install xcodegen
xcodegen generate
echo "완료: YTDownloader.xcodeproj 를 Xcode로 열고 Signing Team을 지정한 뒤 실행하세요."
