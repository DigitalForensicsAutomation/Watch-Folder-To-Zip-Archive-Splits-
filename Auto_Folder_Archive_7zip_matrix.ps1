# === CONFIGURE PATHS AND OPTIONS ===

$watchFolder       = "D:\Watchfolder\inbound"
$tempFolder        = "D:\Watchfolder\Temp"
$archiveFolder     = "D:\Watchfolder\Archive"
$completedFolder   = "D:\Watchfolder\completed"
$logFolder         = "D:\Watchfolder\log"
$sevenZip          = "C:\Program Files\7-Zip\7z.exe"
$intervalMinutes   = 1  # Check every minute

# === CONFIGURABLE 7-ZIP OPTIONS ===

$splitVolume       = "4092M"  # e.g., "4092M", "4G", "1024M"
$compressionLevel  = 5        # 0=Store, 1=Fastest, 9=Ultra
$cpuThreads        = 4        # Number of CPU threads

# === UI OPTIONS ===

$popupAlert        = $true
$matrixMode        = $true
$matrixFadingTail  = $true

# Ensure necessary folders exist

foreach ($folder in @($watchFolder, $tempFolder, $archiveFolder, $completedFolder, $logFolder)) {
if (-not (Test-Path $folder)) { New-Item -ItemType Directory -Path $folder | Out-Null }
}

# === LOGGING FUNCTION ===

function Log-Message($message, $type="INFO") {
$timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
$logLine = "[$timestamp] [$type] $message"

    
switch ($type) {
    "DEBUG"   { Write-Host $logLine -ForegroundColor Cyan -BackgroundColor Black }
    "INFO"    { Write-Host $logLine -ForegroundColor Yellow -BackgroundColor Black }
    "SUCCESS" { Write-Host $logLine -ForegroundColor Green -BackgroundColor Black }
    "ERROR"   { Write-Host $logLine -ForegroundColor White -BackgroundColor Red }
    "PROCESS" { Write-Host $logLine -ForegroundColor Black -BackgroundColor DarkYellow }
    default   { Write-Host $logLine -ForegroundColor White -BackgroundColor Black }
}

Add-Content -Path (Join-Path $logFolder ("log_" + (Get-Date -Format "yyyyMMdd") + ".txt")) -Value $logLine
    

}

# === UNIQUE NAME FUNCTION ===

function Get-UniqueName($folderPath, $baseName, $extension=".txt") {
$uniqueName = "$baseName$extension"
$counter = 1
while (Test-Path (Join-Path $folderPath $uniqueName)) {
$uniqueName = "$baseName" + "_$counter$extension"
$counter++
}
return $uniqueName
}

# === WAIT FOR FILE COMPLETE ===

function Wait-ForFileComplete($filePath) {
$prevSize = -1
$stableCount = 0
while ($stableCount -lt 3) {
if (-not (Test-Path $filePath)) { return $false }
$size = (Get-Item $filePath).Length
if ($size -eq $prevSize) { $stableCount++ } else { $stableCount=0; $prevSize=$size }
Start-Sleep -Seconds 2
}
return $true
}

# === MATRIX BACKGROUND EFFECT ===

function Show-RealMatrix($seconds, $statusMessage) {
$width = [Console]::WindowWidth
$height = [Console]::WindowHeight
$cols = $width
$rows = $height
$chars = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ@#$%&*"
$dropSpeed = 1..$cols | ForEach-Object { Get-Random -Minimum 1 -Maximum 5 }
$drops = 0..($cols-1) | ForEach-Object { Get-Random -Minimum 0 -Maximum $rows }
$trailLength = if ($matrixFadingTail) { 5 } else { 1 }

    
$endTime = (Get-Date).AddSeconds($seconds)
while ((Get-Date) -lt $endTime) {
    for ($x=0; $x -lt $cols; $x++) {
        $y = $drops[$x]
        $char = $chars[(Get-Random -Minimum 0 -Maximum $chars.Length)]
        try { [Console]::SetCursorPosition($x, $y); Write-Host $char -ForegroundColor Green -NoNewline } catch {}
        for ($t=1; $t -lt $trailLength; $t++) {
            $trailY = ($y - $t) % $rows
            if ($trailY -lt 0) { $trailY += $rows }
            try { [Console]::SetCursorPosition($x, $trailY); Write-Host " " -NoNewline } catch {}
        }
        $drops[$x] = ($y + $dropSpeed[$x]) % $rows
    }
    # Overlay status
    try {
        [Console]::SetCursorPosition(2,1)
        Write-Host (" " * ($width-2)) -ForegroundColor Black -BackgroundColor Black -NoNewline
        [Console]::SetCursorPosition(2,1)
        Write-Host $statusMessage -ForegroundColor Yellow -BackgroundColor DarkGreen
    } catch {}
    Start-Sleep -Milliseconds 80
}
    

}

# === ARCHIVE FUNCTION ===

function ArchiveAllFiles($fileList) {
if ($fileList.Count -eq 0) { return }

    
# Move to temp folder
$tempFiles = @()
foreach ($file in $fileList) {
    $tempFilePath = Join-Path $tempFolder $file.Name
    Move-Item -Path $file.FullName -Destination $tempFilePath -Force
    Log-Message "Moved $($file.Name) to temp folder: $tempFolder" "DEBUG"
    $tempFiles += Get-Item $tempFilePath
}

# Archive name based on first file + timestamp
$firstFileName = [System.IO.Path]::GetFileNameWithoutExtension($tempFiles[0].FullName)
$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
$desiredArchiveName = "$firstFileName" + "_" + $timestamp
$uniqueArchiveName = Get-UniqueName $archiveFolder $desiredArchiveName ".7z"
$archivePath = Join-Path $archiveFolder $uniqueArchiveName

if (Test-Path "$archivePath.7z") {
    Remove-Item "$archivePath.7z*" -Force -Recurse
    Log-Message "Existing archive removed: $archivePath" "DEBUG"
}

Log-Message "Archiving files into $archivePath ..." "PROCESS"

# Build 7z arguments
$arguments = @("a", "$archivePath", "-aoa") + ($tempFiles | ForEach-Object { $_.FullName }) + @(
    "-v$splitVolume",
    "-mx=$compressionLevel",
    "-mmt=$cpuThreads",
    "-y"
)

# Run 7-Zip and capture output
$processInfo = New-Object System.Diagnostics.ProcessStartInfo
$processInfo.FileName = $sevenZip
$processInfo.Arguments = $arguments -join " "
$processInfo.RedirectStandardOutput = $true
$processInfo.RedirectStandardError = $true
$processInfo.UseShellExecute = $false
$processInfo.CreateNoWindow = $true

$process = New-Object System.Diagnostics.Process
$process.StartInfo = $processInfo
$process.Start() | Out-Null

while (-not $process.StandardOutput.EndOfStream) {
    $line = $process.StandardOutput.ReadLine()
    Log-Message $line "DEBUG"
}
while (-not $process.StandardError.EndOfStream) {
    $errLine = $process.StandardError.ReadLine()
    Log-Message $errLine "ERROR"
}

$process.WaitForExit()

if ($process.ExitCode -eq 0) {
    Log-Message "Archive created successfully: $archivePath" "SUCCESS"
    [System.Media.SystemSounds]::Exclamation.Play()
    if ($popupAlert) {
        Add-Type -AssemblyName PresentationFramework
        [System.Windows.MessageBox]::Show("Archive completed: $archivePath","Archiving Complete","OK","Information")
    }

    # Move temp files to completed folder
    $completedSubfolderName = Get-UniqueName $completedFolder $desiredArchiveName
    $completedSubfolder = Join-Path $completedFolder $completedSubfolderName
    New-Item -ItemType Directory -Path $completedSubfolder | Out-Null
    foreach ($file in $tempFiles) {
        Move-Item -Path $file.FullName -Destination (Join-Path $completedSubfolder $file.Name) -Force
        Log-Message "Moved $($file.Name) to completed folder: $completedSubfolder" "DEBUG"
    }
} else {
    Log-Message "ERROR creating archive $archivePath, exit code $($process.ExitCode)" "ERROR"
    [System.Media.SystemSounds]::Beep.Play()
    foreach ($file in $tempFiles) {
        Move-Item -Path $file.FullName -Destination $watchFolder -Force
        Log-Message "Moved $($file.Name) back to watch folder due to error" "DEBUG"
    }
}
    

}

# === MAIN WATCHER LOOP ===

while ($true) {
$allFiles = Get-ChildItem -Path $watchFolder -File | Where-Object { $_.Extension -ne ".tmp" }
if ($allFiles.Count -eq 0) {
$status = "No files found. Idle..."
Log-Message $status "INFO"
if ($matrixMode) { Show-RealMatrix ($intervalMinutes*60) $status } else { Start-Sleep -Seconds ($intervalMinutes*60) }
} else {
$status = "Files detected. Processing..."
Log-Message $status "PROCESS"
ArchiveAllFiles $allFiles
}
}
