# PARALLEL TV 원격 콘텐츠

앱 업데이트(App Store 재심사) 없이 신규 에피소드·스틸·음성을 추가하는 폴더입니다.
`main`에 병합되면 Cloudflare Pages 프로젝트 `parallel-tv-content`가 https://parallel-tv-content.pages.dev 에 자동 배포합니다.
배포된 내용은 누구나 볼 수 있습니다.

## 에피소드 추가
1. `stills/`에 `.jpg` 스틸, `audio/`에 `.ogg`(권장) 또는 `.wav`/`.mp3` 음성을 넣습니다.
2. `episodes_pack.json`의 `channels.<ch01~ch05>` 배열에 에피소드를 추가합니다(아래 예시).
3. `manifest.json`의 `version`을 새 값(예: `2027.01.05-1`)으로 바꿉니다. 바꾸지 않으면 앱이 새 팩을 받지 않습니다.

앱은 실행할 때 `scripts/autoload/remote_content.gd`의 `DEFAULT_MANIFEST_URL`을 확인합니다.

## 규칙
- 기존 에피소드와 같은 `id`를 쓰면 그 에피소드를 교체합니다.
- 이미 배포한 파일을 바꿀 때는 **새 파일 이름**을 쓰세요. 앱은 받아 둔 파일을 다시 받지 않습니다.
- `res://...`는 앱에 포함된 애셋, `stills/...`와 `audio/...`는 `manifest.json` 기준 상대 경로입니다. 절대 HTTPS 주소도 됩니다.
- `404.html`은 지우지 마세요. 없으면 Cloudflare Pages가 없는 파일에도 정상(200) 응답을 줄 수 있습니다.

## 에피소드 예시
```json
{
  "id": "ch01_ep08_umbrella",
  "cam_id": "cam_a",
  "start_time": "23:45",
  "title": "새벽 현관 앞 낯선 우산",
  "desc": "편성표에 표시되는 설명입니다.",
  "duration": 20.0,
  "still": "stills/ch01_ep08_umbrella.jpg",
  "audio": "audio/ch01_ep08_umbrella.ogg",
  "stills": [{"path": "stills/ch01_ep08_umbrella.jpg", "at": 0.0, "zoom": 1.08}],
  "subtitles": [{"at": 0.5, "speaker": "유이", "text": "대사입니다."}],
  "chat": [{"at": 2.0, "user": "시청자", "text": "채팅입니다."}]
}
```
