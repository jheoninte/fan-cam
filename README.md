# PARALLEL TV — AI FANTASY CAM (Godot 4.7+)

가상세계 관찰 채널 앱(`CH.01 TOKYO HOUSE` ~ `CH.05 NIGHT CLUB`) MVP 프로젝트입니다. `cctv301`의 세로형(720×1280) 코드 기반 UI, CRT 셰이더, `.ogv` 재생 및 iOS 플러그인 구조를 계승해 1인 운영이 가능한 **유사 라이브(Pseudo-Live) 관찰 드라마 앱**으로 설계했습니다.

## 빠른 시작

1. 압축을 `/Users/jheoninte/Documents/ChatGPT/fan-cam`에 푼 뒤, `cctv301`에서 폰트·효과음·iOS 플러그인·영상 툴을 복사합니다:
   ```bash
   cp -R /Users/jheoninte/Documents/ChatGPT/cctv301/assets/fonts assets/fonts
   cp -R /Users/jheoninte/Documents/ChatGPT/cctv301/assets/audio/sfx assets/audio/sfx
   cp -R /Users/jheoninte/Documents/ChatGPT/cctv301/ios/plugins ios/plugins
   cp -R /Users/jheoninte/Documents/ChatGPT/cctv301/tools tools
   ```
2. Godot 4.7+에서 `project.godot`을 열고 `F5`로 실행합니다.
   - 영상 파일이 없어도 **프로시저럴 CCTV 플레이스홀더 + 실시간 시계 + 가상 시청자 채팅 + 5채널 전환 + 구독 디버그 결제**가 즉시 동작합니다.

## GitHub 연결

```bash
cd /Users/jheoninte/Documents/ChatGPT/fan-cam
git init -b main
git add .
git commit -m "Initial Godot 4.7 MVP scaffold for AI Fantasy Cam"
git remote add origin https://github.com/jheoninte/fan-cam.git
git push -u origin main
```

## 콘텐츠 추가 (앱 재배포 없이 운영)

- 로컬 테스트: `tools/cctv_filter.py`로 생성한 `.ogv`를 `assets/video/ch01/ep01.ogv` 경로에 배치.
- 원격 배포: Cloudflare R2 등에 `.ogv`와 `channels.json`을 올리고 `scripts/autoload/settings.gd`의 `remote_manifest_url`을 지정하면 `ChannelManager`가 자동 캐싱(`user://cache/`) 후 재생합니다.

## iOS 빌드

처음 한 번: Firebase 콘솔(프로젝트 `parallel-tv-7ad16`)에서 `GoogleService-Info.plist`를 받아 `ios/plugins/firebase/`에 둡니다. 공개 저장소라 git에는 넣지 않으며, 없으면 내보내기가 실패합니다.

```bash
mkdir -p build/ios && touch build/.gdignore
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
$GODOT --headless --path . --import          # 첫 실행 때 AdMob 네이티브 파일을 받습니다
$GODOT --headless --path . --export-release iOS build/ios/fancam.ipa
python3 tools/ios_add_firebase_spm.py build/ios
open build/ios/fancam.xcodeproj
```

내보내기는 Xcode 프로젝트까지만 만듭니다. 서명, 실기기 실행, 업로드는 Xcode에서 합니다. 업로드할 때마다 `export_presets.cfg`의 `application/version`을 올립니다.

**App Store 제출용 빌드는 `export_presets.cfg`의 `custom_features`에서 `test_ads`를 지우고 내보내야 합니다.** 이 값이 있으면 Google 테스트 광고만 나오고 수익이 생기지 않습니다. TestFlight에서는 실제 광고를 누르면 AdMob 정책 위반이 될 수 있어 켜 둡니다.

결제와 광고 규칙 테스트: `godot --headless --path . res://tests/test_store.tscn`

## 광고와 이용 기록

- 보상형 광고: 잠긴 채널의 구독 화면에서 광고를 끝까지 보면 그 채널이 30분 열립니다.
- 전면 광고: 다시보기가 끝난 뒤, 5분에 한 번까지만 나옵니다. 이용권 구매자에게는 나오지 않습니다.
- 추적 동의 창(ATT)은 첫 광고 직전에 뜹니다.

| 이벤트 | 알 수 있는 것 |
| --- | --- |
| `clip_watch` | 채널, 장면, 실시간/다시보기, 시청 초, 끝까지 봤는지 |
| `observation_choice` | 채널, 장면, 고른 관찰 선택지 |
| `tab_open`, `cast_open` | 자주 쓰는 화면, 관심 받는 출연진 |
| `paywall_open`, `purchase_start`, `purchase_result`, `restore_result` | 구독 화면에서 구매까지 어디서 이탈하는지 |
| `ad_pass_result`, `ad_shown`, `ad_load_failed`, `ad_show_failed` | 광고 시청 여부와 광고 오류 |

사용자 속성 `plan`(`paid`/`free`)으로 구매자와 무료 이용자를 나눠 볼 수 있습니다. 이름이나 화면의 글 같은 개인정보는 보내지 않습니다. 앱 충돌은 Crashlytics로 들어옵니다.
