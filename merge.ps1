param(
    [string]$JobFile,
    [string[]]$Files,
    [switch]$NoPause
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$Host.UI.RawUI.WindowTitle = 'MKV 영상+오디오 병합 (MP4 변환)'

function Pause-IfNeeded {
    param([int]$AutoCloseSeconds = 0)
    if ($NoPause) { return }
    if ($AutoCloseSeconds -gt 0) {
        Write-Host ""
        Write-Host "$AutoCloseSeconds초 후 창이 자동으로 닫힙니다... (아무 키나 누르면 즉시 종료)" -ForegroundColor DarkGray
        $end = (Get-Date).AddSeconds($AutoCloseSeconds)
        while ((Get-Date) -lt $end) {
            if ([Console]::KeyAvailable) {
                [void][Console]::ReadKey($true)
                break
            }
            Start-Sleep -Milliseconds 100
        }
    } else {
        Write-Host ""
        Write-Host "아무 키나 누르면 창을 닫습니다..." -ForegroundColor DarkGray
        [void][Console]::ReadKey($true)
    }
}

function Find-Tool {
    param([string]$Name)
    $cmd = Get-Command $Name -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }

    $candidates = @(
        (Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Links\$Name.exe"),
        "C:\ffmpeg\bin\$Name.exe",
        "C:\Program Files\ffmpeg\bin\$Name.exe"
    )

    $wingetPkgRoot = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'
    if (Test-Path -LiteralPath $wingetPkgRoot) {
        $found = Get-ChildItem -Path $wingetPkgRoot -Filter "$Name.exe" -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($found) { $candidates = @($found.FullName) + $candidates }
    }

    foreach ($c in $candidates) {
        if (Test-Path -LiteralPath $c) { return $c }
    }
    return $null
}

function Get-UniqueOutputPath {
    param(
        [string]$Directory,
        [string]$BaseName
    )
    $candidate = Join-Path $Directory "$BaseName.mp4"
    if (-not (Test-Path -LiteralPath $candidate)) {
        return $candidate
    }
    $candidate = Join-Path $Directory "${BaseName}_merged.mp4"
    if (-not (Test-Path -LiteralPath $candidate)) {
        return $candidate
    }
    $idx = 2
    while ($true) {
        $candidate = Join-Path $Directory "${BaseName}_merged_$idx.mp4"
        if (-not (Test-Path -LiteralPath $candidate)) {
            return $candidate
        }
        $idx++
    }
}

# Load file list
$targetFiles = @()
if ($JobFile -and (Test-Path -LiteralPath $JobFile)) {
    $targetFiles = [System.IO.File]::ReadAllLines($JobFile, [System.Text.UTF8Encoding]::new($false)) |
        Where-Object { $_.Trim() -ne '' }
    Remove-Item -LiteralPath $JobFile -Force -ErrorAction SilentlyContinue
} elseif ($Files) {
    $targetFiles = $Files
}

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "  MKV 영상 + 오디오 병합 -> MP4 변환" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

if ($targetFiles.Count -ne 2) {
    Write-Host "[오류] 정확히 2개의 MKV 파일을 선택해 주세요. (현재 $($targetFiles.Count)개 선택됨)" -ForegroundColor Red
    foreach ($f in $targetFiles) {
        Write-Host "  - $f" -ForegroundColor Yellow
    }
    Pause-IfNeeded
    exit 1
}

foreach ($f in $targetFiles) {
    if (-not (Test-Path -LiteralPath $f)) {
        Write-Host "[오류] 파일을 찾을 수 없습니다: $f" -ForegroundColor Red
        Pause-IfNeeded
        exit 1
    }
}

$ffmpeg = Find-Tool -Name 'ffmpeg'
$ffprobe = Find-Tool -Name 'ffprobe'

if (-not $ffmpeg) {
    Write-Host "[오류] ffmpeg을 찾을 수 없습니다." -ForegroundColor Red
    Write-Host "PowerShell에서 아래 명령으로 설치한 뒤 다시 실행해 주세요:" -ForegroundColor Yellow
    Write-Host "  winget install Gyan.FFmpeg" -ForegroundColor White
    Pause-IfNeeded
    exit 1
}

# Inspect streams with ffprobe to identify video and audio files
$videoFile = $null
$audioFile = $null

if ($ffprobe) {
    $info = @()
    foreach ($f in $targetFiles) {
        $streams = & $ffprobe -v error -show_entries stream=codec_type -of csv=p=0 -- $f 2>$null
        $hasVideo = ($streams -contains 'video')
        $hasAudio = ($streams -contains 'audio')
        $info += [PSCustomObject]@{
            Path     = $f
            HasVideo = $hasVideo
            HasAudio = $hasAudio
        }
    }

    $videoOnly = @($info | Where-Object { $_.HasVideo -and -not $_.HasAudio })
    $audioOnly = @($info | Where-Object { $_.HasAudio -and -not $_.HasVideo })

    if ($videoOnly.Count -eq 1 -and $audioOnly.Count -eq 1) {
        $videoFile = $videoOnly[0].Path
        $audioFile = $audioOnly[0].Path
    } else {
        # Fallback if one has video and the other has audio (even if one has both)
        $withVideo = @($info | Where-Object { $_.HasVideo })
        $withAudio = @($info | Where-Object { $_.HasAudio })
        if ($withVideo.Count -ge 1 -and $withAudio.Count -ge 1) {
            $videoFile = $withVideo[0].Path
            $audioCandidate = $withAudio | Where-Object { $_.Path -ne $videoFile } | Select-Object -First 1
            if ($audioCandidate) {
                $audioFile = $audioCandidate.Path
            }
        }
    }

    if (-not $videoFile -or -not $audioFile) {
        Write-Host "[오류] 선택한 2개 파일에서 영상 스트림과 오디오 스트림을 각각 찾을 수 없습니다." -ForegroundColor Red
        foreach ($item in $info) {
            Write-Host "  - $(Split-Path -Leaf $item.Path) : 영상=$($item.HasVideo), 오디오=$($item.HasAudio)" -ForegroundColor Yellow
        }
        Pause-IfNeeded
        exit 1
    }
} else {
    $videoFile = $targetFiles[0]
    $audioFile = $targetFiles[1]
}

$videoItem = Get-Item -LiteralPath $videoFile
$audioItem = Get-Item -LiteralPath $audioFile
$outputFile = Get-UniqueOutputPath -Directory $videoItem.DirectoryName -BaseName $videoItem.BaseName

Write-Host "영상 파일 : $($videoItem.Name)" -ForegroundColor White
Write-Host "오디오 파일: $($audioItem.Name)" -ForegroundColor White
Write-Host "출력 파일 : $(Split-Path -Leaf $outputFile)" -ForegroundColor Green
Write-Host ""

# 1) Try lossless stream copy (fastest)
Write-Host "[1/3] 무손실 고속 병합 시도 중 (-c copy)..." -ForegroundColor Cyan
& $ffmpeg -hide_banner -loglevel warning -stats -y `
    -i $videoFile -i $audioFile `
    -map 0:v:0 -map 1:a:0 `
    -c copy -movflags +faststart $outputFile

if ($LASTEXITCODE -ne 0) {
    if (Test-Path -LiteralPath $outputFile) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
    Write-Host ""
    Write-Host "[2/3] 오디오 코덱 MP4 호환 변환 시도 중 (-c:v copy -c:a aac)..." -ForegroundColor Yellow
    & $ffmpeg -hide_banner -loglevel warning -stats -y `
        -i $videoFile -i $audioFile `
        -map 0:v:0 -map 1:a:0 `
        -c:v copy -c:a aac -b:a 192k -movflags +faststart $outputFile
}

if ($LASTEXITCODE -ne 0) {
    if (Test-Path -LiteralPath $outputFile) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
    Write-Host ""
    Write-Host "[3/3] 영상+오디오 호환 인코딩 시도 중 (H.264 + AAC)..." -ForegroundColor Yellow
    & $ffmpeg -hide_banner -loglevel warning -stats -y `
        -i $videoFile -i $audioFile `
        -map 0:v:0 -map 1:a:0 `
        -c:v libx264 -crf 18 -preset medium -c:a aac -b:a 192k -movflags +faststart $outputFile
}

if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $outputFile)) {
    $outItem = Get-Item -LiteralPath $outputFile
    $sizeMB = [math]::Round($outItem.Length / 1MB, 2)
    Write-Host ""
    Write-Host "[완료] 병합 및 MP4 변환이 완료되었습니다!" -ForegroundColor Green
    Write-Host "  경로: $outputFile" -ForegroundColor White
    Write-Host "  크기: $sizeMB MB" -ForegroundColor White
    Pause-IfNeeded -AutoCloseSeconds 3
    exit 0
} else {
    Write-Host ""
    Write-Host "[실패] ffmpeg 병합 중 오류가 발생했습니다. (종료 코드: $LASTEXITCODE)" -ForegroundColor Red
    Pause-IfNeeded
    exit 1
}
