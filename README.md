# YT 다운로더 (iOS)

yt-dlp를 아이폰 앱 안에서 직접 실행해 유튜브 영상(MP4)을 아이폰에 저장하는 개인용 앱입니다. 영상 한 개나 재생목록 전체를 받을 수 있습니다. App Store 배포용이 아니라 Xcode로 본인 아이폰에 설치해서 씁니다.

<p align="center">
  <img src="docs/screenshot.png" alt="앱 첫 화면" width="260">
  <img src="docs/screenshot-progress.png" alt="다운로드 진행 화면" width="260">
</p>

<sub>아이폰 실기기에서 찍은 화면입니다. 진행 화면은 Blender Foundation의 CC-BY 영상 「Big Buck Bunny」를 받는 모습입니다.</sub>

## 설치

1. Mac에 Xcode가 필요합니다.
2. `./scripts/setup.sh` 실행. Python iOS 런타임, yt-dlp, MP3 인코더(LAME) 소스를 받고 `YTDownloader.xcodeproj`를 만듭니다. XcodeGen은 `brew install xcodegen`이 안 되면 [릴리스](https://github.com/yonaskolb/XcodeGen/releases)에서 받아 PATH에 둡니다.
3. `project.yml`의 `PRODUCT_BUNDLE_IDENTIFIER`와 `DEVELOPMENT_TEAM`을 본인 값으로 바꾸고 `xcodegen generate`를 다시 실행합니다(또는 Xcode의 Signing & Capabilities에서 바꿉니다).
4. 아이폰을 연결해 Xcode에서 실행합니다. 무료 Apple ID로 설치한 앱은 7일 뒤 열리지 않으므로 그때 다시 설치합니다.

## IPA 만들기

Xcode에서 바로 실행하지 않고 `.ipa` 파일로 설치하고 싶을 때의 방법입니다. 위 설치 2~3단계(`setup.sh`, 번들 ID·팀 변경)를 먼저 마칩니다.

간단히 `scripts/make-ipa.sh`를 실행하면 Release로 빌드해 `build/YTDownloader.ipa`를 만듭니다. 빌드한 `.app`을 `Payload/`에 넣어 묶기만 하므로 `export.plist`가 필요 없습니다. AltServer·Sideloadly 같은 사이드로딩 도구로 설치할 때 쓰세요(그 도구들이 본인 Apple ID로 다시 서명합니다). `재설치.command`는 Xcode가 아이폰에 연결하지 못하면 이 스크립트로 IPA를 만들어 `ideviceinstaller`(`brew install ideviceinstaller`)로 설치합니다.

Xcode의 archive·export로 직접 만들려면:

```sh
xcodegen generate
xcodebuild -project YTDownloader.xcodeproj -scheme YTDownloader \
  -destination 'generic/platform=iOS' -archivePath build/ar/YT.xcarchive \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=YES -allowProvisioningUpdates archive
xcodebuild -exportArchive -archivePath build/ar/YT.xcarchive \
  -exportPath build/ar/out -exportOptionsPlist build/export.plist -allowProvisioningUpdates
cp build/ar/out/YTDownloader.ipa build/
```

`build/export.plist`는 직접 만드는 개발용 서명 설정 파일입니다(`build/`가 git 제외라 저장소에는 없습니다). `teamID`에는 본인 팀 ID를 씁니다.

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>debugging</string>
  <key>teamID</key><string>팀ID</string>
  <key>signingStyle</key><string>automatic</string>
</dict></plist>
```

- `Install Python stdlib` 단계 때문에 `ARCHS`는 하나(`arm64`)만 지정해야 합니다.
- 결과물은 `build/YTDownloader.ipa`(약 26MB)이고 `build/`는 git에서 제외됩니다.
- 개발용 서명이라 프로비저닝 프로파일에 등록된 기기에만 설치됩니다. 다른 사람에게 배포하려면 유료 개발자 계정의 Ad Hoc 서명이나 TestFlight가 필요합니다.

## AltServer로 설치하기

Xcode 없이 `.ipa`만으로 아이폰에 넣는 방법입니다. 무료 Apple ID로도 됩니다.

1. Mac에 [AltServer](https://altstore.io)를 설치해 실행하고, 아이폰을 USB로 연결해 "이 컴퓨터를 신뢰"합니다. 아이폰 화면은 켜 두고, Mac과 같은 Wi‑Fi에 있어야 합니다.
2. 메뉴바의 AltServer 아이콘 > **Sideload .ipa…** > 본인 아이폰을 고릅니다.
3. 파일 선택 창에서 `⌘⇧G`를 누르고 `build/YTDownloader.ipa`의 경로를 입력해 엽니다.
4. Apple ID와 비밀번호를 입력하고 **Install**을 누릅니다. 2단계 인증 코드가 뜨면 입력합니다. 이 정보는 Apple 인증에만 쓰이고 AltServer에 저장되지 않습니다.
5. 처음 설치한 경우 아이폰의 설정 > 일반 > VPN 및 기기 관리에서 본인 Apple ID 개발자 앱을 신뢰합니다.

- AltServer가 Apple ID로 앱을 다시 서명하므로 무료 계정은 7일마다 갱신해야 합니다. 아이폰에 AltStore를 설치해 두면 같은 Wi‑Fi에서 자동으로 갱신됩니다.
- AltServer에는 명령줄이 없어서 설치 과정을 스크립트로 완전히 자동화하기는 어렵습니다. 메뉴 조작은 macOS의 손쉬운 사용 권한이 있으면 AppleScript로 할 수 있지만, Apple ID 입력은 직접 해야 합니다.

## 7일마다 다시 설치하기 (AltStore 없이)

무료 Apple ID로 설치한 앱은 7일 뒤 열리지 않습니다. 아이폰을 USB로 Mac에 연결하고 잠금을 푼 다음 실행하면, 새로 빌드해서 다시 설치합니다(앱 데이터는 유지됩니다).

Finder에서 프로젝트 폴더의 **`재설치.command`를 더블 클릭**해도 같은 일을 합니다(끝나면 아무 키나 눌러 창을 닫습니다). 터미널에서는:

```sh
scripts/reinstall.sh            # 연결된 첫 번째 아이폰
scripts/reinstall.sh <기기 ID>  # 기기가 여러 대일 때 (xcrun devicectl list devices)
```

- Xcode가 아이폰에 연결하지 못하면(USB로 꽂혀 있는데 `devicectl`에서 `unavailable`인 경우가 있었습니다) 빌드 전에 알아채고, `scripts/make-ipa.sh`로 IPA를 만들어 `ideviceinstaller`로 설치합니다. 이 방법은 Xcode의 개발 연결 없이 USB로 바로 설치하며, 다시 서명할 필요가 없습니다. 미리 `brew install ideviceinstaller`로 설치해 두세요. 이렇게 설치했을 때는 아이폰에서 앱을 직접 엽니다.
- 자동 실행은 없습니다. 실행할 때마다 재설치하고 만료일을 오늘부터 7일 뒤로 늘리므로, 만료 전에 직접 실행하면 됩니다. 끝나면 앱을 쓸 수 있는 마지막 날을 보여 줍니다.
- 기존 IPA를 다시 설치해도 만료일이 늘지 않아서 매번 빌드합니다. 약 1분 걸립니다.
- 위 설치 2~3단계(`setup.sh`, 번들 ID·팀 변경)가 끝나 있어야 합니다.
- `App/app/yt_dlp` 폴더(git에 없음)가 없으면 먼저 yt-dlp를 받습니다. 빌드한 앱에 yt_dlp가 빠져 있으면 설치하지 않고 멈춥니다. 이 폴더가 빠진 채로 설치하면 앱에서 다운로드가 `No module named 'yt_dlp'`로 실패합니다.

## 사용법

- 주소창에 영상 또는 재생목록 주소를 넣고(붙여넣기 버튼 사용 가능) **다운로드**를 누릅니다. **초기화**는 주소창과 아래 로그를 함께 지웁니다(다운로드 중에는 로그만 지우고 다운로드는 계속됩니다).
- 재생목록(`.../playlist?list=...`)은 목록의 영상을 차례로 모두 받습니다. 받을 수 없는 영상(비공개·삭제 등)은 건너뛰고, 끝나면 "N개 중 K개 저장, M개 실패"로 표시합니다.
- 재생목록 안에서 복사한 `watch?v=...&list=...` 주소는 그 영상 하나만 받습니다.
- **중지**는 지금 받는 영상과 남은 영상을 모두 멈춥니다. 이미 저장된 영상은 남습니다.
- 받은 파일은 기본으로 파일 앱 > 나의 iPhone > YT 다운로더에 저장됩니다. **저장 폴더 선택**으로 다른 폴더(예: nPlayer의 폴더)를 한 번 골라 두면, 이후 다운로드가 끝날 때마다 파일이 그곳으로 옮겨집니다. **해제**하면 기본 위치로 돌아갑니다. 앱의 "파일에 저장 / 공유" 버튼으로 다른 앱에 보낼 수도 있습니다.
- 다운로드가 끝나면 **MP3 추출** 버튼이 켜집니다. 누르면 이번에 저장한 영상(재생목록이면 전부)에서 음성만 MP3로 바꿔 같은 위치에 저장하고, **변환에 성공한 mp4는 지웁니다**. 변환이 실패한 영상은 mp4를 남깁니다. 새로 다운로드하거나 초기화하면 버튼이 다시 꺼집니다.
- 화면 아래 로그는 새 줄이 생길 때마다 맨 아래로 스크롤됩니다. 다운로드 진행 줄(`[download]  12.3% of ...`)은 쌓이지 않고 마지막 한 줄만 바뀝니다.

## 한계

- ffmpeg 대신 iOS 기본 기능(AVFoundation)으로 영상과 음성을 합칩니다. 다시 인코딩하지 않아 빠르지만, H.264(avc1) 영상과 AAC(m4a) 음성이 있는 경우에만 됩니다. 이 조합은 보통 1080p까지입니다(2K·4K는 VP9/AV1이라 받지 않습니다).
- MP3는 별도로 받지 않고, 받은 mp4에서 변환합니다(VBR V2, 약 190kbps). mp4를 지우므로 영상도 필요하면 변환하지 마세요.
- 합친 영상은 길이를 원본 조각의 실제 샘플 시간으로 계산합니다. YouTube의 조각난 mp4는 AVFoundation이 길이를 실제의 2배로 읽어서, 예전 버전은 합친 파일의 음성이 절반 지점에서 끝났습니다. 그 버전으로 받은 파일은 다시 받아야 합니다.
- 앱이 백그라운드로 가면 iOS가 다운로드를 멈출 수 있습니다. 긴 영상은 앱을 켠 채로 받으세요.
- yt-dlp를 최신으로 올리려면 `scripts/update-ytdlp.sh`를 실행하고 앱을 다시 설치합니다(`재설치.command`). 다운로드가 끝난 뒤에 기존 yt-dlp를 바꾸므로, 받다가 실패해도 기존 것이 남습니다.

## 라이선스

이 프로젝트의 코드는 [MIT 라이선스](LICENSE)입니다. 앱에 포함해서 쓰는 외부 구성요소는 각자의 라이선스를 따릅니다: yt-dlp는 Unlicense, Python과 BeeWare Python-Apple-support는 각 프로젝트의 라이선스입니다. MP3 인코더 LAME 3.100은 LGPL이며, `setup.sh`가 소스를 받아 앱에 직접 컴파일해 넣습니다(앱을 배포한다면 LGPL 조건을 따라야 합니다). `App/app/cacert.pem`은 Mozilla CA 목록(certifi)입니다.
