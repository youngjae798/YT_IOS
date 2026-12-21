#!/bin/bash
# yt-dlp 최신 소스를 받아 App/app/yt_dlp에 넣는다(앱 번들에 순수 Python 소스로 들어감).
# 받기를 끝낸 뒤에 기존 폴더를 바꾸므로, 다운로드가 실패해도 기존 yt_dlp는 지워지지 않는다.
# 네트워크가 안 되면 예전에 받아 둔 Support/_dl/yt-dlp를 쓴다.
set -euo pipefail
cd "$(dirname "$0")/.."

mkdir -p Support/_dl
NEW="$(mktemp -d Support/_dl/ytdlp-new.XXXXXX)"
trap 'rm -rf "$NEW"' EXIT

if curl -fL -o "$NEW/yt-dlp.tar.gz" https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.tar.gz \
   && tar -xzf "$NEW/yt-dlp.tar.gz" -C "$NEW" && [ -f "$NEW/yt-dlp/yt_dlp/__init__.py" ]; then
  rm -rf Support/_dl/yt-dlp
  mv "$NEW/yt-dlp" Support/_dl/yt-dlp
  mv "$NEW/yt-dlp.tar.gz" Support/_dl/yt-dlp.tar.gz
elif [ -f Support/_dl/yt-dlp/yt_dlp/__init__.py ]; then
  echo "yt-dlp 다운로드 실패: 예전에 받아 둔 Support/_dl/yt-dlp를 씁니다."
else
  echo "yt-dlp를 받지 못했습니다. 인터넷 연결을 확인하세요." >&2
  exit 1
fi

rm -rf App/app/yt_dlp
cp -R Support/_dl/yt-dlp/yt_dlp App/app/yt_dlp
echo "yt-dlp $(sed -n "s/^__version__ = '\(.*\)'/\1/p" App/app/yt_dlp/version.py) 준비됨"
