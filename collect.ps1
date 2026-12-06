param(
    [Parameter(Mandatory = $true)]
    [string]$FilePath
)

$ErrorActionPreference = 'Stop'

$queueFile = Join-Path $env:TEMP 'mkv_merge_mp4_queue.txt'
$queueMutex = New-Object System.Threading.Mutex($false, 'Local\MkvMergeToMp4_QueueMutex')
$leaderMutex = New-Object System.Threading.Mutex($false, 'Local\MkvMergeToMp4_LeaderMutex')

$hasQueueLock = $false
$isLeader = $false

try {
    try {
        $hasQueueLock = $queueMutex.WaitOne(5000)
    } catch [System.Threading.AbandonedMutexException] {
        $hasQueueLock = $true
    }

    if (-not $hasQueueLock) {
        exit 1
    }

    # Clear stale queue file if older than 5 seconds
    if (Test-Path -LiteralPath $queueFile) {
        $age = (Get-Date) - (Get-Item -LiteralPath $queueFile).LastWriteTime
        if ($age.TotalSeconds -gt 5) {
            Remove-Item -LiteralPath $queueFile -Force -ErrorAction SilentlyContinue
        }
    }

    [System.IO.File]::AppendAllText($queueFile, "$FilePath`r`n", [System.Text.UTF8Encoding]::new($false))
    $queueMutex.ReleaseMutex()
    $hasQueueLock = $false

    # Elect a single leader across simultaneous Explorer invocations
    try {
        $isLeader = $leaderMutex.WaitOne(0)
    } catch [System.Threading.AbandonedMutexException] {
        $isLeader = $true
    }

    if (-not $isLeader) {
        exit 0
    }

    # Leader waits briefly for all selected files to arrive
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $maxWaitMs = 2000
    $settleMs = 450

    while ($sw.ElapsedMilliseconds -lt $maxWaitMs) {
        Start-Sleep -Milliseconds 80
        if (Test-Path -LiteralPath $queueFile) {
            $item = Get-Item -LiteralPath $queueFile -ErrorAction SilentlyContinue
            if ($null -ne $item) {
                $lines = @()
                try {
                    $lines = [System.IO.File]::ReadAllLines($queueFile, [System.Text.UTF8Encoding]::new($false)) | Where-Object { $_.Trim() -ne '' }
                } catch { }
                $sinceLastWrite = ((Get-Date).ToUniversalTime() - $item.LastWriteTimeUtc).TotalMilliseconds
                if ($lines.Count -ge 2 -and $sinceLastWrite -ge $settleMs) {
                    break
                }
            }
        }
    }

    # Collect all queued file paths and clean up queue file
    try {
        $hasQueueLock = $queueMutex.WaitOne(5000)
    } catch [System.Threading.AbandonedMutexException] {
        $hasQueueLock = $true
    }

    $files = @()
    if (Test-Path -LiteralPath $queueFile) {
        $files = [System.IO.File]::ReadAllLines($queueFile, [System.Text.UTF8Encoding]::new($false)) |
            Where-Object { $_.Trim() -ne '' } |
            Select-Object -Unique
        Remove-Item -LiteralPath $queueFile -Force -ErrorAction SilentlyContinue
    }

    if ($hasQueueLock) {
        $queueMutex.ReleaseMutex()
        $hasQueueLock = $false
    }

    $leaderMutex.ReleaseMutex()
    $isLeader = $false

    if ($files.Count -eq 0) {
        exit 0
    }

    # Write job file so paths with special/Unicode characters pass safely
    $jobFile = Join-Path $env:TEMP ("mkv_merge_job_{0}.txt" -f [guid]::NewGuid().ToString('N'))
    [System.IO.File]::WriteAllLines($jobFile, $files, [System.Text.UTF8Encoding]::new($false))

    $mergeScript = Join-Path $PSScriptRoot 'merge.ps1'
    Start-Process -FilePath 'powershell.exe' -ArgumentList @(
        '-NoProfile',
        '-ExecutionPolicy', 'Bypass',
        '-File', "`"$mergeScript`"",
        '-JobFile', "`"$jobFile`""
    )
}
finally {
    if ($hasQueueLock) {
        try { $queueMutex.ReleaseMutex() } catch { }
    }
    if ($isLeader) {
        try { $leaderMutex.ReleaseMutex() } catch { }
    }
    $queueMutex.Dispose()
    $leaderMutex.Dispose()
}
