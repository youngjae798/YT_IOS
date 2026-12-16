#!/bin/bash
# 더블 클릭하면 새로 빌드해서 USB로 연결된 아이폰에 다시 설치한다(7일 연장).
cd "$(dirname "$0")" || exit 1
echo "아이폰을 USB로 연결하고 잠금을 풀어 주세요."
echo
if scripts/reinstall.sh; then
  echo; echo "✅ 재설치 완료"
else
  echo; echo "❌ 실패했습니다. 위 오류 메시지를 확인하세요."
fi
echo; read -n 1 -s -r -p "아무 키나 누르면 창이 닫힙니다."
