$ErrorActionPreference = 'Stop'

$regPath = 'HKCU:\Software\Classes\SystemFileAssociations\.mkv\shell\MergeMkvToMp4'

if (Test-Path -LiteralPath $regPath) {
    Remove-Item -Path $regPath -Recurse -Force
    Write-Host "[완료] 우클릭 컨텍스트 메뉴가 제거되었습니다." -ForegroundColor Green
} else {
    Write-Host "[안내] 등록된 컨텍스트 메뉴가 없습니다." -ForegroundColor Yellow
}
