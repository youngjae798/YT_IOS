# YT 다운로더 (iOS)

yt-dlp를 앱 프로세스 안의 임베디드 Python에서 실행하는 개인용 iOS 앱입니다. 영상 한 개 또는 재생목록을 받아 아이폰에 저장합니다. 이전의 Windows·Mac 웹서버 버전은 제거했습니다.

## 구조

| 경로 | 역할 |
|---|---|
| `project.yml` | XcodeGen 정의(번들 ID, 팀, 아이콘, Python 표준 라이브러리 설치 단계). `xcodegen generate`로 `YTDownloader.xcodeproj` 생성(git 제외) |
| `scripts/setup.sh` | Python iOS 런타임·LAME 소스(`Support/`)를 받고 `update-ytdlp.sh`로 yt-dlp 소스(`App/app/yt_dlp`)를 받은 뒤 프로젝트 생성 |
| `scripts/update-ytdlp.sh` | yt-dlp 최신 소스를 받아 `App/app/yt_dlp`를 교체. 다 받은 뒤에 바꾸므로 실패해도 기존 폴더가 남고, 네트워크가 안 되면 `Support/_dl/yt-dlp`를 씀. yt-dlp 업데이트할 때도 이것만 실행 |
| `scripts/reinstall.sh` | 새로 빌드해 USB로 연결된 아이폰에 설치(7일 만료 연장). `App/app/yt_dlp`가 없으면 먼저 받고, 빌드된 앱에 yt_dlp가 들어갔는지 확인. 빌드 전에 이전 `.app`을 지워 새로 서명하고, 서명 검증 후 설치하며 실패하면 한 번 재시도. 빌드 전에 `devicectl`로 기기 연결을 확인해 `unavailable`이면 `make-ipa.sh`+`ideviceinstaller`로 설치. 끝나면 프로파일 만료일 표시 |
| `scripts/make-ipa.sh` | Release로 빌드해 `.app`을 `Payload/`에 넣고 zip으로 묶어 `build/YTDownloader.ipa`를 만듦(exportArchive 없음). AltServer·Sideloadly가 다시 서명하므로 이걸로 충분. `reinstall.sh`가 Xcode로 기기에 연결하지 못할 때 이걸로 만든 IPA를 `ideviceinstaller`로 설치 |
| `재설치.command` | Finder에서 더블 클릭하면 `scripts/reinstall.sh`를 터미널에서 실행 |
| `App/Sources/ContentView.swift` | SwiftUI 화면: 붙여넣기·초기화·MP3 추출, 주소창, 다운로드·중지, 진행률, 자동 스크롤 로그, 저장 폴더 선택 |
| `App/Sources/Downloader.swift` | 상태 관리. 로그 파일 읽기(yt-dlp 진행 줄은 마지막 한 줄만 교체, `isProgress`), 영상별 합치기·저장 큐, 저장 폴더 북마크, 중지, MP3 변환(`convertAudio`) |
| `App/Sources/PythonBridge.swift` | 임베디드 Python 초기화와 `runner.run()` 호출 |
| `App/Sources/Merger.swift` | 영상 전용 mp4 + 음성 전용 m4a를 AVFoundation으로 하나의 mp4로 합침 |
| `App/Sources/Mp3Encoder.swift` | MP3 버튼: mp4 음성을 AVAssetReader로 PCM으로 풀고 LAME(VBR V2)으로 인코딩 |
| `App/Sources/Bridging-Header.h` | 필요한 Python C API 8개만 직접 선언, LAME `lame.h` 포함 |
| `App/app/runner.py` | yt-dlp를 `YoutubeDL`로 직접 호출. 재생목록 순회, 진행 상황을 JSON 줄로 로그 파일에 기록 |
| `App/app/cacert.pem` | Mozilla CA 번들(certifi에서 복사). iOS의 Python에는 CA가 없어서 필요 |
| `docs/screenshot.png`, `docs/screenshot-progress.png` | README에 들어가는 앱 화면(아이폰 실기기 캡처, AirDrop으로 받아 `sips -Z 1400`). 진행 화면은 저작권 문제가 없는 CC-BY 영상(`aqz-KE-bpKQ`)을 받는 중에 찍었습니다. 로그에 내 컴퓨터 경로(`Destination: /Users/...`)나 저작권 있는 다른 영상의 제목이 보이지 않는지 확인하고 올리세요. 화면을 크게 바꾸면 다시 찍습니다(`devicectl`에는 화면 캡처가 없어 아이폰에서 직접 찍어 보냅니다. 기기 없이는 `xcrun simctl io <기기> screenshot`) |
| `LICENSE` | MIT 라이선스(저작권자는 GitHub 계정 이름 youngjae798) |
| `App/Assets.xcassets` | 앱 아이콘(YouTube 로고 모양 + 아래 화살표, 1024px 한 장) |

git에서 제외하는 것(`.gitignore`): `Support/`와 `App/app/yt_dlp/`(setup.sh가 채움), `*.xcodeproj`, `xcuserdata/`.

## 동작 방식

- iOS는 서브프로세스를 막으므로 `Py_InitializeEx`로 앱 안에서 Python을 띄우고 `PyRun_SimpleString`으로 `runner.run()`을 호출합니다. 백그라운드 스레드에서 GIL을 잡고 실행합니다.
- `runner.py`는 진행 상황을 한 줄에 JSON 하나씩 임시 폴더의 `yt-run.log`에 씁니다. Swift는 이 파일을 0.3초마다 읽어 반영합니다.
  - 로그 화면: `MultilineLogger`가 진행 줄(`[download]` 뒤에 숫자)을 `logger.debug`로 매번 보내므로, `Downloader.handle`이 마지막 줄도 진행 줄이면 새로 붙이지 않고 바꿉니다. `[download] Destination:` 같은 줄은 그대로 남습니다.
  - 이벤트: `log`, `playlist`(제목·개수), `progress`(전체 진행률·현재 번호), `item`(영상 하나 완료, 받은 파일 경로), `item_fail`, `done`(개수·실패·중지 여부), `error`(치명적 오류).
- 파이썬 표준 라이브러리는 빌드 단계(`Install Python stdlib`)가 `utils.sh`의 `install_python Support/Python.xcframework app`으로 번들에 넣고 서명합니다.
- yt-dlp 옵션: `format = bv*[ext=mp4][vcodec^=avc1]+ba[ext=m4a]/b[ext=mp4]/b`, `noplaylist`, `ignoreerrors`. `noplaylist`는 `watch?v=..&list=..` 주소를 영상 하나로 처리하고, `/playlist?list=..` 주소에는 영향이 없습니다.
- **합치기**: YouTube는 JS 런타임이 없으면 영상+음성이 합쳐진 형식을 거의 주지 않습니다(영상 전용과 음성 전용만 있음). ffmpeg가 없으므로 yt-dlp는 두 파일을 따로 받고(`ignoreerrors`로 "합칠 수 없음" 오류를 넘김), `item` 이벤트로 두 경로를 넘깁니다. `Merger.swift`가 `AVAssetExportPresetPassthrough`로 다시 인코딩 없이 합치고 조각을 지웁니다. **길이 주의**: YouTube의 조각난(fragmented) mp4는 AVFoundation이 끝에 시간이 잘못된 가짜 샘플(nan, 실제의 2배 지점)을 읽어 `asset.duration`이 실제의 2배가 됩니다. 그대로 합치면 파일 길이는 2배인데 음성이 절반 지점에서 끝났습니다. `Merger.realDuration`이 길이가 있는 정상 샘플의 끝 시간으로 실제 길이를 구합니다(Mac에서 1080p60 영상으로 재현·확인). 조각 이름은 `제목.f137.mp4`, `제목.f140.m4a`, 결과는 `제목.mp4`입니다. VP9/AV1(2K·4K)은 AVFoundation이 합칠 수 없어 avc1만 고릅니다.
- **재생목록**: `runner.py`가 `extract_info(process=False)`로 목록만 읽고 영상마다 받습니다. Swift는 `chain`(Task 체인)으로 영상별 합치기·저장을 순서대로 처리하므로, Python이 다음 영상을 받는 동안 이전 영상을 합칩니다. 실패한 영상은 세고 계속 진행하며, `done` 뒤 `finalize()`가 "재생목록 완료 (N개 중 K개 저장, M개 실패)"를 표시합니다. 영상 한 개 주소는 조회 결과를 `process_ie_result`로 그대로 받아 추출을 두 번 하지 않습니다.
- **중지**: Python 스레드는 강제 종료할 수 없으므로 `<yt-run.log>.cancel` 파일을 만들면 `runner.py`가 진행 훅에서 `DownloadCancelled`를 일으키고 영상 사이에서도 확인합니다. 이미 합쳐 저장한 영상은 남습니다.
- **저장 폴더**: 다른 앱(nPlayer 등)의 폴더 경로는 코드로 지정할 수 없습니다. 화면의 "저장 폴더 선택"(`fileImporter`, `.folder`)으로 고른 폴더를 북마크(`UserDefaults`의 `saveFolderBookmark`)로 저장하고, 영상 하나가 끝날 때마다 `Downloader.store()`가 그 폴더로 복사한 뒤 원본을 지웁니다. 폴더를 못 쓰면 앱 폴더(`Documents`)에 남깁니다. 앱 폴더는 `UIFileSharingEnabled`로 파일 앱에 보입니다.
- **MP3**: 다운로드가 끝나 저장된 mp4가 있으면 `MP3 추출` 버튼이 켜집니다. 누르면 `Downloader.convertAudio()`가 영상마다 `Mp3Encoder`로 같은 위치에 `제목.mp3`를 만들고 성공한 mp4는 지웁니다(실패하면 mp4를 남김). LAME 3.100(LGPL) 소스는 `scripts/setup.sh`가 `Support/lame`에 복사하고 `project.yml`이 앱 대상에 직접 컴파일합니다(`config.h`는 최소 설정을 직접 작성, x86 SSE 파일은 제외).

## 개발할 때 참고

### 빌드와 설치

- 프레임워크 모듈맵이 `import Python`으로 인식되지 않고 `PyConfig` 계열 헤더는 제외되어 있어서, 브리징 헤더 선언과 `Py_SetPythonHome`+`Py_InitializeEx`를 씁니다.
- Python 코드 문자열에 값을 넣을 때 JSON 리터럴을 쓰는데 `.withoutEscapingSlashes`가 필수입니다(없으면 경로의 `/`가 `\/`가 되어 깨짐).
- `Install Python stdlib`는 아키텍처가 하나일 때만 동작합니다. `generic` 대상 빌드는 `ARCHS`를 하나만 지정하세요. 서명을 끄지 말고 시뮬레이터는 `CODE_SIGN_IDENTITY=-`를 씁니다.
  - 시뮬레이터(Intel Mac은 `x86_64`, Apple 실리콘은 `arm64`): `xcodebuild -project YTDownloader.xcodeproj -scheme YTDownloader -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath <경로> ARCHS=x86_64 ONLY_ACTIVE_ARCH=YES CODE_SIGN_IDENTITY=- build`
  - 실기기: `-destination 'generic/platform=iOS' ARCHS=arm64 ONLY_ACTIVE_ARCH=YES -allowProvisioningUpdates build` 후 `xcrun devicectl device install app --device <ID> <...>/Debug-iphoneos/YTDownloader.app`, 실행은 `xcrun devicectl device process launch --device <ID> <번들ID>`. `xcodebuild -destination id=`는 기기를 못 찾는 경우가 있어 `generic`+`devicectl`을 씁니다.
- **7일 재설치**: 기존 IPA를 다시 설치해도 만료일이 늘지 않습니다(만료일이 IPA 안의 프로파일에 있음). `scripts/reinstall.sh`는 매번 `build/dd`에 새로 빌드한 `.app`을 `devicectl`로 설치합니다. 빌드 직후 첫 설치가 프레임워크 서명 오류("No code signature found")로 실패한 적이 있어 재시도를 넣었습니다.
  - **서명 어긋남**: 증분 빌드에서 Swift가 바뀌지 않으면 Xcode가 앱 서명을 건너뛰는데, `Install Python stdlib`는 매번 프레임워크를 다시 복사·서명해 앱 서명과 어긋납니다(`codesign --verify`: "a sealed resource is missing or invalid", 프레임워크마다 "file modified"). 그래서 `reinstall.sh`·`make-ipa.sh`는 빌드 전에 이전 `.app`을 지웁니다. 위 "No code signature found"도 이것이었을 가능성이 있습니다.
  - **기기 연결 안 됨**: USB로 꽂혀 있는데 `devicectl`에서 기기가 `unavailable`(tunnelState)이라 빌드 뒤 설치가 "The specified device was not found"로 실패한 적이 있습니다(원인 미확정, 나중에 저절로 `connected`가 됨. iOS 27.3 + Xcode 16.2도 정상 설치됨). 그래서 빌드 전에 상태를 확인하고, 연결되지 않으면 `make-ipa.sh`로 IPA를 만들어 `ideviceinstaller`로 설치합니다. 이건 Xcode의 개발 연결이 아닌 일반 USB 연결(lockdown)이라 그대로 설치되고, Xcode가 만든 프로파일에 기기가 들어 있어 다시 서명할 필요도 없습니다. 이 방법으로는 앱을 Mac에서 실행할 수 없습니다.
- **`No module named 'yt_dlp'`**: `App/app/yt_dlp`는 git에 없어서 폴더가 지워진 채 빌드하면 앱에 yt-dlp가 빠집니다(실제로 있었던 일, 지워진 원인은 미확정). 예전 `setup.sh`는 폴더를 지운 뒤 다운로드해서 받기가 실패하면 폴더가 없는 채로 끝날 수 있었습니다. 지금은 `update-ytdlp.sh`가 다 받은 뒤에 바꾸고, `reinstall.sh`가 빌드 전후로 yt_dlp가 있는지 확인합니다.
- 새 Swift 파일이나 에셋을 추가하면 `xcodegen generate`를 다시 실행해야 프로젝트에 들어갑니다. Homebrew의 xcodegen이 설치되지 않는 macOS에서는 GitHub 릴리스 바이너리를 `~/bin`에 두고 씁니다.

### 테스트

- 시뮬레이터: `SIMCTL_CHILD_YT_SELFTEST_URL=<주소> xcrun simctl launch <기기> <번들ID>`로 자동 다운로드를 시작할 수 있습니다(`ContentView`의 테스트용 훅). 앱 데이터 폴더의 `tmp/yt-run.log`, `tmp/py-stderr.log`로 결과를 봅니다. 파일이 생기지 않게 하려면 존재하지 않는 주소를 씁니다.
  - 영상: `https://www.youtube.com/watch?v=zzzzzzzzzz0`
  - 재생목록: `https://www.youtube.com/playlist?list=PLzzzzzzzzzzzzzzzzzzzz`
- **네트워크 관련 변경은 실기기에서 확인하세요.** 시뮬레이터는 Mac의 인증서를 빌려 써서, CA 번들이 없어도 동작하는 등 실기기와 다르게 보입니다.
- 실기기 로그 가져오기: `xcrun devicectl device copy from --device <ID> --domain-type appDataContainer --domain-identifier <번들ID> --source tmp/yt-run.log --destination <경로>`
- 로그의 "No supported JavaScript runtime" 경고는 yt-dlp 자체 경고입니다(deno 같은 런타임이 없음).

### 인증서

iOS의 Python에는 CA 인증서가 없습니다. `App/app/cacert.pem`을 앱에 넣고 `PythonBridge.start()`가 `SSL_CERT_FILE`로 지정합니다. 없으면 실기기에서 모든 HTTPS가 `CERTIFICATE_VERIFY_FAILED`로 실패합니다. 번들은 가끔 갱신합니다(`pip install -U certifi` 후 `certifi.where()` 파일을 복사).

### 서명

`project.yml`에 이 Mac의 개발자 인증서 Team ID와 번들 ID(`com.youngjae.ytdownloader`)가 들어 있습니다. 다른 Apple ID로 빌드하면 바꿔야 합니다. 무료 Apple ID로 설치한 앱은 7일 뒤 열리지 않습니다.
