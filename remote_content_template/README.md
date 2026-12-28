# PARALLEL TV 원격 콘텐츠 CDN 배포 가이드

앱 업데이트(App Store 재심사) 없이 신규 에피소드·스틸·음성을 추가하는 정적 폴더 템플릿입니다.

## 배포 절차 (Cloudflare Pages 기준)
1. 이 폴더(`remote_content_template`)의 내용을 별도 정적 저장소(또는 Cloudflare R2 버킷)에 올립니다.
2. 신규 에피소드 작성 시:
   - `stills/`에 `.jpg` 스틸 추가
   - `audio/`에 `.ogg` (권장, 용량 최소화) 또는 `.wav`/`.mp3` 음성 추가
   - `episodes_pack.json`의 `channels.<ch01~ch05>` 배열에 에피소드 추가
   - `manifest.json`의 `version` 값을 새 버전(예: `2027.01.05-1`)으로 올림
3. 배포된 `manifest.json`의 HTTPS 주소를 앱의 `scripts/autoload/remote_content.gd` 내 `DEFAULT_MANIFEST_URL`에 입력하면 앱 실행 시 자동으로 최신 에피소드를 내려받아 `user://content/`에 캐싱·병합합니다.

## 파일 경로 규칙
- `res://...`: 앱 번들에 포함된 기본 애셋
- `stills/...`, `audio/...`: `manifest.json` 기준 상대 경로 (자동으로 `user://content/assets/`에 저장)
- 절대 HTTPS 주소도 그대로 지원합니다.
