$ErrorActionPreference = 'Stop'

$scriptDir = $PSScriptRoot
$launcherPath = Join-Path $scriptDir 'launch.vbs'

if (-not (Test-Path -LiteralPath $launcherPath)) {
    throw "launch.vbs 파일을 찾을 수 없습니다: $launcherPath"
}

$regPath = 'HKCU:\Software\Classes\SystemFileAssociations\.mkv\shell\MergeMkvToMp4'
$cmdPath = Join-Path $regPath 'command'

New-Item -Path $cmdPath -Force | Out-Null
Set-ItemProperty -Path $regPath -Name '(Default)' -Value 'MKV 영상+오디오 병합 (MP4 변환)'
Set-ItemProperty -Path $regPath -Name 'Icon' -Value 'imageres.dll,-5304'
Set-ItemProperty -Path $regPath -Name 'MultiSelectModel' -Value 'Player'
Set-ItemProperty -Path $cmdPath -Name '(Default)' -Value "wscript.exe `"$launcherPath`" `"%1`""

Write-Host "[완료] 우클릭 컨텍스트 메뉴가 등록되었습니다." -ForegroundColor Green
Write-Host "레지스트리 경로: $regPath" -ForegroundColor Cyan
Write-Host "사용 방법: MKV 파일 2개 선택 -> Shift + 우클릭(또는 우클릭 후 '더 많은 옵션 표시') -> 'MKV 영상+오디오 병합 (MP4 변환)'" -ForegroundColor White
