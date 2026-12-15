# YT 다운로더 (iOS)

yt-dlp를 아이폰 앱 안에서 직접 실행해 유튜브 영상(MP4)을 아이폰에 저장하는 개인용 앱입니다. 영상 한 개나 재생목록 전체를 받을 수 있습니다. App Store 배포용이 아니라 Xcode로 본인 아이폰에 설치해서 씁니다.

<p align="center">
  <img src="docs/screenshot.png" alt="앱 첫 화면" width="260">
  <img src="docs/screenshot-progress.png" alt="다운로드 진행 화면" width="260">
</p>

<sub>진행 화면은 Blender Foundation의 CC-BY 영상 「Big Buck Bunny」를 받는 모습입니다.</sub>

## 설치

1. Mac에 Xcode가 필요합니다.
2. `./scripts/setup.sh` 실행. Python iOS 런타임과 yt-dlp를 받고 `YTDownloader.xcodeproj`를 만듭니다. XcodeGen은 `brew install xcodegen`이 안 되면 [릴리스](https://github.com/yonaskolb/XcodeGen/releases)에서 받아 PATH에 둡니다.
3. `project.yml`의 `PRODUCT_BUNDLE_IDENTIFIER`와 `DEVELOPMENT_TEAM`을 본인 값으로 바꾸고 `xcodegen generate`를 다시 실행합니다(또는 Xcode의 Signing & Capabilities에서 바꿉니다).
4. 아이폰을 연결해 Xcode에서 실행합니다. 무료 Apple ID로 설치한 앱은 7일 뒤 열리지 않으므로 그때 다시 설치합니다.

## 사용법

- 주소창에 영상 또는 재생목록 주소를 넣고(붙여넣기 버튼 사용 가능) **다운로드**를 누릅니다.
- 재생목록(`.../playlist?list=...`)은 목록의 영상을 차례로 모두 받습니다. 받을 수 없는 영상(비공개·삭제 등)은 건너뛰고, 끝나면 "N개 중 K개 저장, M개 실패"로 표시합니다.
- 재생목록 안에서 복사한 `watch?v=...&list=...` 주소는 그 영상 하나만 받습니다.
- **중지**는 지금 받는 영상과 남은 영상을 모두 멈춥니다. 이미 저장된 영상은 남습니다.
- 받은 파일은 기본으로 파일 앱 > 나의 iPhone > YT 다운로더에 저장됩니다. **저장 폴더 선택**으로 다른 폴더(예: nPlayer의 폴더)를 한 번 골라 두면, 이후 다운로드가 끝날 때마다 파일이 그곳으로 옮겨집니다. **해제**하면 기본 위치로 돌아갑니다. 앱의 "파일에 저장 / 공유" 버튼으로 다른 앱에 보낼 수도 있습니다.
- 화면 아래 로그는 새 줄이 생길 때마다 맨 아래로 스크롤됩니다.

## 한계

- ffmpeg 대신 iOS 기본 기능(AVFoundation)으로 영상과 음성을 합칩니다. 다시 인코딩하지 않아 빠르지만, H.264(avc1) 영상과 AAC(m4a) 음성이 있는 경우에만 됩니다. 이 조합은 보통 1080p까지입니다(2K·4K는 VP9/AV1이라 받지 않습니다).
- 음성만 받는 기능(MP3)은 없습니다.
- yt-dlp를 최신으로 올리려면 `./scripts/setup.sh`를 다시 실행하고 앱을 다시 설치합니다.

## 라이선스

이 프로젝트의 코드는 [MIT 라이선스](LICENSE)입니다. 앱에 포함해서 쓰는 외부 구성요소는 각자의 라이선스를 따릅니다: yt-dlp는 Unlicense, Python과 BeeWare Python-Apple-support는 각 프로젝트의 라이선스입니다. `App/app/cacert.pem`은 Mozilla CA 목록(certifi)입니다.
