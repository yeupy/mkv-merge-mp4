# MKV Merge to MP4 (Windows Context Menu)

Windows 탐색기에서 영상 전용 `.mkv` 파일과 오디오 전용 `.mkv` 파일 2개를 함께 선택해 우클릭 메뉴로 `ffmpeg` 병합 및 `.mp4` 변환을 실행하는 스크립트 모음입니다.

## 주요 기능

- **다중 선택 자동 취합:** Windows 탐색기 컨텍스트 메뉴가 파일을 개별 인자로 호출하는 문제를 Mutex 기반 수집기(`collect.ps1`)로 해결하여 2개 파일을 한 번에 처리합니다.
- **영상/오디오 자동 판별:** `ffprobe`로 스트림을 검사해 선택 순서와 무관하게 영상/오디오 파일을 자동으로 구분합니다.
- **단계별 자동 폴백 병합:**
  1. `-c copy` 무손실 고속 병합 (`-movflags +faststart`)
  2. 오디오 비호환 시 `-c:v copy -c:a aac` 변환
  3. 영상·오디오 모두 비호환 시 `libx264` + `aac` 인코딩
- **안전한 출력 파일명:** 영상 파일과 같은 폴더에 `<영상파일명>.mp4`로 저장하며, 동일 파일이 있으면 `_merged.mp4` 등으로 자동 회피합니다.

## 사전 요구 사항

- Windows 10 / 11 (PowerShell 5.1 이상)
- `ffmpeg` 및 `ffprobe` (`winget install Gyan.FFmpeg` 또는 `C:\ffmpeg\bin\`)

## 설치 및 제거

```powershell
# 우클릭 컨텍스트 메뉴 등록
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\install.ps1

# 우클릭 컨텍스트 메뉴 제거
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\uninstall.ps1
```

## 사용 방법

1. 파일 탐색기에서 영상 `.mkv` 파일과 오디오 `.mkv` 파일 **2개**를 선택합니다.
2. **`Shift + 우클릭`** (또는 우클릭 → **`더 많은 옵션 표시`**)을 누릅니다.
3. **`MKV 영상+오디오 병합 (MP4 변환)`**을 클릭합니다.
