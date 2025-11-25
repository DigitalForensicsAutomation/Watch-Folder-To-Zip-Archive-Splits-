# === CONFIGURE PATHS AND OPTIONS ===

$watchFolder      = "D:\Watchfolder\Inbound"
$tempFolder       = "D:\Watchfolder\Temp"
$archiveFolder    = "D:\Watchfolder\Archive"
$completedFolder  = "D:\Watchfolder\Completed"
$logFolder        = "D:\Watchfolder\Log"
$sevenZip         = "C:\Program Files\7-Zip\7z.exe"
$intervalMinutes  = 1       # Check every N minutes
$matrixMode       = $true    # Matrix-style background when idle
$matrixFadingTail = $true    # Fading tail effect in Matrix mode
$popupAlert       = $true    # Show popup when archive completes

# === CONFIGURABLE 7-ZIP OPTIONS ===

$splitVolume      = "4092M"   # e.g., "4092M"
$compressionLevel = 5         # 0=Store, 1=Fastest, 9=Ultra
$cpuThreads       = 4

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

# === GET UNIQUE NAME FUNCTION ===

function Get-UniqueName($basePath, $name, $extension="") {
$uniqueName = $name + $extension
$counter = 1
while (Test-Path (Join-Path $basePath $uniqueName)) {
$uniqueName = "$name" + "_$counter" + $extension
$counter++
}
return $uniqueName
}

# === ARCHIVE FILES FUNCTION ===

function ArchiveAllFiles($fileList) {
if ($fileList.Count -eq 0) { return }

```
# Move files to temp folder first
$tempFiles = @()
foreach ($file in $fileList) {
    $tempFilePath = Join-Path $tempFolder $file.Name
    Move-Item -Path $file.FullName -Destination $tempFilePath -Force
    Log-Message "Moved $($file.Name) to temp folder: $tempFolder" "DEBUG"
    $tempFiles += Get-Item $tempFilePath
}

# Archive name = first file + timestamp
$firstFileName = [System.IO.Path]::GetFileNameWithoutExtension($tempFiles[0].FullName)
$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
$desiredArchiveName = "$firstFileName" + "_" + $timestamp
$uniqueArchiveName = Get-UniqueName $archiveFolder $desiredArchiveName ".7z"
$archivePath = Join-Path $archiveFolder $uniqueArchiveName

# Delete any existing split archives before archiving
$existingArchives = Get-ChildItem -Path $archiveFolder -Filter "$desiredArchiveName*.7z*" -ErrorAction SilentlyContinue
foreach ($existing in $existingArchives) {
    Remove-Item $existing.FullName -Force -Recurse
    Log-Message "Removed existing split archive: $($existing.FullName)" "DEBUG"
}

Log-Message "Archiving all files into $archivePath ..." "PROCESS"

# Build 7-Zip arguments
$arguments = @("a", "$archivePath") + ($tempFiles | ForEach-Object { $_.FullName }) + @(
    "-v$splitVolume",
    "-mx=$compressionLevel",
    "-mmt=$cpuThreads",
    "-y"
)

# Start 7-Zip process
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

# Log real-time 7-Zip output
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
    # Move temp files back to watch folder if failed
    foreach ($file in $tempFiles) {
        Move-Item -Path $file.FullName -Destination $watchFolder -Force
        Log-Message "Moved $($file.Name) back to watch folder due to error" "DEBUG"
    }
}
```

}

# === MATRIX BACKGROUND FUNCTION ===

function Show-Matrix($seconds, $statusMessage) {
$width = [Console]::WindowWidth
$height = [Console]::WindowHeight
$chars = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ@#$%&*"
$dropSpeed = 1..$width | ForEach-Object { Get-Random -Minimum 1 -Maximum 5 }
$drops = 0..($width-1) | ForEach-Object { Get-Random -Minimum 0 -Maximum $height }
$trailLength = if ($matrixFadingTail) { 5 } else { 1 }
$endTime = (Get-Date).AddSeconds($seconds)

```
while ((Get-Date) -lt $endTime) {
    for ($x = 0; $x -lt $width; $x++) {
        $y = $drops[$x]
        $char = $chars[(Get-Random -Minimum 0 -Maximum $chars.Length)]
        try { [Console]::SetCursorPosition($x, $y); Write-Host $char -ForegroundColor Green -NoNewline } catch {}
        for ($t=1; $t -lt $trailLength; $t++) {
            $trailY = ($y - $t) % $height
            if ($trailY -lt 0) { $trailY += $height }
            try { [Console]::SetCursorPosition($x, $trailY); Write-Host " " -NoNewline } catch {}
        }
        $drops[$x] = ($y + $dropSpeed[$x]) % $height
    }
    # Overlay status message
    $statusX = 2; $statusY = 1
    try {
        [Console]::SetCursorPosition($statusX, $statusY)
        Write-Host (" " * ($width-2)) -ForegroundColor Black -BackgroundColor Black -NoNewline
        [Console]::SetCursorPosition($statusX, $statusY)
        Write-Host $statusMessage -ForegroundColor Yellow -BackgroundColor DarkGreen
    } catch {}
    Start-Sleep -Milliseconds 80
}
```

}

# === MAIN WATCH LOOP ===

while ($true) {
$files = Get-ChildItem -Path $watchFolder -File
if ($files.Count -eq 0) {
$status = "No files detected. Idle..."
Log-Message $status "INFO"
if ($matrixMode) { Show-Matrix ($intervalMinutes*60) $status }
else { Start-Sleep -Seconds ($intervalMinutes*60) }
} else {
Log-Message "Files detected. Processing..." "PROCESS"
ArchiveAllFiles $files
}
}
