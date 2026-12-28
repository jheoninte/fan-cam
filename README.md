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

```bash
mkdir -p build/ios
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --export-release iOS build/ios/fancam.ipa
open build/ios/fancam.xcodeproj
```

내보내기는 Xcode 프로젝트까지만 만듭니다. 서명, 실기기 실행, 업로드는 Xcode에서 합니다.

결제 로직 테스트: `godot --headless --path . res://tests/test_store.tscn`
